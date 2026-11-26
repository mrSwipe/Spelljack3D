## Контроллер доски Spelljack 3D: связывает логику (RoundFSM) со сценой.
##
## Принцип (как в Defold-версии): визуал — отражение логики. После событий
## автомата раз в кадр вызывается _sync(): каждая карта-узел ставится в свою
## зону по спискам players[i].table / .shields. Новой карты на сцене нет —
## она вылетает из колоды; карты больше нет в логике (разрушенный щит,
## уборка стола) — улетает в сброс рубашкой и удаляется.
##
## Зоны на столе (мировые X/Z, стол 11 x 7 м, верх стола — y = 0):
##   стол игрока z = +0.95, стол бота z = −0.95, щиты игрока z = +2.6
##   (у ближнего края), щиты бота z = −2.6; колода и сброс — справа.
## Над дальним краем стола парят аватары-заглушки: герой слева, противник справа.
extends Node3D

## Бой окончен (после паузы на «ПОБЕДА / ПОРАЖЕНИЕ»): won — победил игрок.
signal battle_over(won: bool, hero_hp: int)
## Игрок выбрал награду: индекс карты или -1 (пропустить).
signal reward_chosen(index: int)

const CardsDB := preload("res://scripts/logic/cards_db.gd")
const Deck := preload("res://scripts/logic/deck.gd")
const RoundFSM := preload("res://scripts/logic/round_fsm.gd")
const BotAI := preload("res://scripts/logic/bot_ai.gd")
const Spells := preload("res://scripts/logic/spells.gd")
const CardScene := preload("res://scenes/card.tscn")
const FONT_BOLD := preload("res://assets/fonts/NotoSans-Bold.ttf")

const PLAYER := 0
const BOT := 1
const START_HP := 30

const CARD_Y := 0.015                 ## высота карты над сукном
const CARD_SCALE := 1.3               ## масштаб карт на столе (1 = 0.9 x 1.25 м)
const TABLE_Z := [2.58, -2.58]        ## ряд атак и заклинаний игрока / бота (позади щитов)
const TABLE_STEP := 1.3
const SHIELD_Z := [0.78, -0.78]       ## ряд щитов игрока / бота — впереди, к центру стола
const SHIELD_STEP := 1.05
const SHIELD_SCALE := 1.05
const DECK_POS := Vector3(4.97, 0.0, -1.0)
const DISCARD_POS := Vector3(4.97, 0.0, 1.0)
const RESULT_PAUSE := 2.2             ## сек: итог боя виден до уборки карт

const DAMAGE_COLOR := Color(1, 0.35, 0.3)
const HEAL_COLOR := Color(0.45, 1, 0.55)
const SPELL_COLOR := Color(0.6, 0.82, 1)
const FIZZLE_COLOR := Color(0.8, 0.8, 0.8)
const SHIELD_COLOR := Color(0.6, 0.8, 1)

@export var hud_path: NodePath
@export var camera_path: NodePath
@export var hero_path: NodePath
@export var enemy_path: NodePath

var autoplay := false
var fsm
var _objects := {}        ## uid карты -> { node, zone, player, card }
var _dirty := false
var _ai_thinking := false
var _cleanup_running := false
var _result_text := ""
var _result_left := 0.0
var _over_sent := false
var _info := {}                 ## подписи боя: { stage, traits: [герой, враг] }
var _rewards: Array = []        ## узлы карт-наград
var _deck_label: Label3D
var _queued: Array = []
var _combat_stats: Array = []   ## статы на момент боя (до следующей раздачи)

@onready var hud = get_node(hud_path)
@onready var camera = get_node(camera_path)
@onready var avatars: Array = [get_node(hero_path), get_node(enemy_path)]

func _ready() -> void:
	hud.hit_pressed.connect(func(): _player_action("hit"))
	hud.stand_pressed.connect(func(): _player_action("stand"))
	hud.reward_pressed.connect(_on_reward_pressed)
	_build_deck_pile()

# ------------------------------------------------------------------
# Матч
# ------------------------------------------------------------------
## Начать бой. opts — параметры RoundFSM (Campaign.battle_opts()),
## info — подписи для HUD: { stage: "Бой 3/10", traits: [текст героя, текст врага] }.
func start_battle(opts: Dictionary, info: Dictionary = {}) -> void:
	_clear_table()
	_cleanup_running = false
	_ai_thinking = false
	_result_text = ""
	_result_left = 0.0
	_over_sent = false
	_info = info
	for a in avatars:
		a.reset()
	# события первой раздачи приходят до присвоения fsm — копим их
	_queued.clear()
	fsm = null
	opts = opts.duplicate()
	opts.on_event = _on_fsm_event
	var new_fsm = RoundFSM.new(opts)
	fsm = new_fsm
	for e in _queued:
		_on_event(e)
	_queued.clear()
	_dirty = true

## Классический матч из Defold-версии: общая колода, без особенностей.
func start_match() -> void:
	var rng := func(lo: int, hi: int) -> int: return randi_range(lo, hi)
	start_battle({
		"deck": Deck.new(CardsDB.all_cards(), rng),
		"rng": rng,
		"player_a": {"name": "Игрок", "hp": START_HP},
		"player_b": {"name": "Бот", "hp": START_HP},
	})

func _clear_table() -> void:
	for uid in _objects:
		_objects[uid].node.queue_free()
	_objects.clear()
	for n in _rewards:
		if is_instance_valid(n):
			n.queue_free()
	_rewards.clear()

## Награда: 3 карты крупно на столе, под ними кнопки HUD. ids — id карт.
func show_rewards(ids: Array, text: String) -> void:
	_clear_table()
	fsm = null
	_deck_label.text = "Награда"
	var positions := []
	for k in ids.size():
		var card := Deck.instance(CardsDB.get_by_id(ids[k]))
		var node = CardScene.instantiate()
		add_child(node)
		node.position = DECK_POS + Vector3(0, 0.1, 0)
		node.set_card(card, _visual(card))
		var pos := Vector3((k - (ids.size() - 1) * 0.5) * 2.1, CARD_Y, 0.2)
		node.move_to(pos, 0.45 + 0.1 * k)
		node.scale_to(1.75)
		node.set_face(true, 0.3)
		_rewards.append(node)
		# точка под картой на экране — для кнопки «Взять»
		positions.append(camera.unproject_position(pos + Vector3(0, 0, 1.25)))
	hud.show_rewards(positions, text)

func _on_reward_pressed(index: int) -> void:
	for k in _rewards.size():
		var n = _rewards[k]
		if k == index:
			n.pulse()
			n.move_to(DISCARD_POS + Vector3(0, 0.4, 0), 0.5)
			n.scale_to(1.0)
		else:
			n.set_face(false, 0.2)
			n.move_to(DECK_POS + Vector3(0, 0.1, 0), 0.4)
	hud.hide_rewards()
	await get_tree().create_timer(0.7, false).timeout
	reward_chosen.emit(index)

func _on_fsm_event(e: Dictionary) -> void:
	if fsm == null:
		_queued.append(e)
	else:
		_on_event(e)

## Галерея: все 42 карты лицом на столе (проверка арта и текстов).
func show_gallery() -> void:
	var cards := CardsDB.all_cards()
	for i in cards.size():
		var col := i % 11
		var row := i / 11
		var node = _spawn(Deck.instance(cards[i]))
		node.node.scale = Vector3.ONE * 0.9
		node.node.move_to(Vector3(-4.9 + col * 0.98, CARD_Y, -2.45 + row * 1.6), 0.6)
		node.node.set_face(true, 0.4)
	hud.update_state({"hp": [START_HP, START_HP], "mt": [0, 0], "atk": [0, 0], "armor": [0, 0],
		"shields": [0, 0], "resonance": ["", ""], "turn": -1, "stood": [false, false],
		"phase": "gallery", "status": "Все 42 карты", "my_turn": false, "names": ["", ""]})

# ------------------------------------------------------------------
# Сцена: колода, карты, синхронизация
# ------------------------------------------------------------------
func _build_deck_pile() -> void:
	for k in 4:
		var c = CardScene.instantiate()
		add_child(c)
		c.position = DECK_POS + Vector3(0.01 * k, CARD_Y + 0.012 * k, -0.008 * k)
	_deck_label = _label3d("Колода: 0", DECK_POS + Vector3(0, 0.15, 0.85), 40, Color(0.85, 0.88, 0.92))
	_label3d("Сброс", DISCARD_POS + Vector3(0, 0.02, 0.8), 40, Color(0.85, 0.88, 0.92, 0.7))

func _label3d(text: String, pos: Vector3, size: int, color: Color) -> Label3D:
	var l := Label3D.new()
	l.text = text
	l.font = FONT_BOLD
	l.font_size = size
	l.pixel_size = 0.004
	l.modulate = color
	l.outline_size = 8
	l.rotation_degrees = Vector3(-90, 0, 0)
	l.position = pos
	add_child(l)
	return l

func _visual(card: Dictionary) -> String:
	return Spells.describe(card) if card.kind == "spell" else ""

func _spawn(card: Dictionary) -> Dictionary:
	var node = CardScene.instantiate()
	add_child(node)
	node.position = DECK_POS + Vector3(0, 0.08, 0)
	node.set_card(card, _visual(card))
	var obj := {"node": node, "zone": "", "player": -1, "card": card}
	_objects[card.uid] = obj
	return obj

func _send_to_discard(obj: Dictionary, delay: float) -> void:
	_objects.erase(obj.card.uid)
	var node = obj.node
	await get_tree().create_timer(delay, false).timeout
	if not is_instance_valid(node):
		return
	node.set_face(false, 0.2)
	node.scale_to(1.0)
	node.move_to(DISCARD_POS + Vector3(0, CARD_Y + 0.02, 0), 0.32)
	await get_tree().create_timer(0.4, false).timeout
	if is_instance_valid(node):
		node.queue_free()

const ROW_MAX_W := 7.2                ## ряд шире — карты сдвигаются внахлёст

static func _row_x(index: int, count: int, step: float) -> float:
	if count > 1:
		step = minf(step, ROW_MAX_W / (count - 1))
	return -(count - 1) * step * 0.5 + index * step

func _sync() -> void:
	var seen := {}
	for player in [PLAYER, BOT]:
		var p: Dictionary = fsm.players[player]
		for zone in ["table", "shields"]:
			var list: Array = p[zone]
			for index in list.size():
				var card: Dictionary = list[index]
				seen[card.uid] = true
				var obj: Dictionary = _objects[card.uid] if _objects.has(card.uid) else _spawn(card)
				var pos: Vector3
				var s := CARD_SCALE
				if zone == "table":
					pos = Vector3(_row_x(index, list.size(), TABLE_STEP), CARD_Y, TABLE_Z[player])
				else:
					pos = Vector3(_row_x(index, list.size(), SHIELD_STEP), CARD_Y, SHIELD_Z[player])
					s = SHIELD_SCALE
				obj.node.set_card(card, _visual(card))   # MT и прочность меняются
				if obj.zone != zone or obj.node.position.distance_to(pos) > 0.01:
					obj.node.move_to(pos)
				obj.node.scale_to(s)
				obj.node.set_face(not card.get("hidden", false))   # Морок Иллюзиониста
				obj.zone = zone
				obj.player = player
	var delay := 0.0
	for uid in _objects.keys():
		if not seen.has(uid):
			_send_to_discard(_objects[uid], delay)
			delay += 0.05
	if fsm.decks.is_empty():
		_deck_label.text = "Колода: %d" % fsm.deck.size()
	else:
		_deck_label.text = "Колоды: %d / %d" % [fsm.deck_of(PLAYER).size(), fsm.deck_of(BOT).size()]

# ------------------------------------------------------------------
# HUD и эффекты
# ------------------------------------------------------------------
func _resonance_text(stats: Dictionary) -> String:
	var parts := []
	for el in CardsDB.ELEMENT_ORDER:
		if stats.resonance.bonus.has(el):
			parts.append(CardsDB.element_name(el) + " " + CardsDB.RESONANCE[el].text % stats.resonance.bonus[el])
	return " · ".join(parts)

func _status_text() -> String:
	if fsm.phase == "game_over":
		if fsm.winner == fsm.players[PLAYER].name:
			return "ПОБЕДА!"
		if fsm.winner == fsm.players[BOT].name:
			return "ПОРАЖЕНИЕ"
		return "НИЧЬЯ — оба пали"
	if _result_text != "":
		return _result_text
	if fsm.phase == "duel":
		if fsm.whose_turn() == PLAYER and not autoplay:
			return "Противник стоит. Ваш ход: HIT или STAND" if fsm.stood[BOT] else "Ваш ход: HIT или STAND"
		return "Ход противника…" if fsm.whose_turn() == BOT else "Ход ИИ за вас…"
	return ""

func _my_turn() -> bool:
	return not autoplay and fsm.phase == "duel" and fsm.whose_turn() == PLAYER \
		and not fsm.stood[PLAYER] and not _cleanup_running

func _push_hud() -> void:
	var frozen: bool = fsm.phase == "cleanup" and not _combat_stats.is_empty()
	var s1: Dictionary = _combat_stats[PLAYER] if frozen else fsm.table_stats(PLAYER)
	var s2: Dictionary = _combat_stats[BOT] if frozen else fsm.table_stats(BOT)
	# Морок: MT скрытой карты игрок не видит (бот видит свою — она не скрыта)
	var hidden := [0, 0]
	var hidden_atk := [0, 0]
	for i in [PLAYER, BOT]:
		for c in fsm.players[i].table + fsm.players[i].shields:
			if c.get("hidden", false):
				hidden[i] += c.mt
				hidden_atk[i] += c.atk
	hud.update_state({
		"hp": [fsm.players[PLAYER].hp, fsm.players[BOT].hp],
		"max_hp": [fsm.players[PLAYER].max_hp, fsm.players[BOT].max_hp],
		"names": [fsm.players[PLAYER].name, fsm.players[BOT].name],
		"limit": [s1.limit, s2.limit],
		"mt_hidden": [hidden[0] > 0, hidden[1] > 0],
		"traits": _info.get("traits", ["", ""]),
		"stage": _info.get("stage", ""),
		"mt": [s1.mt - hidden[0], s2.mt - hidden[1]], "atk": [s1.atk - hidden_atk[0], s2.atk - hidden_atk[1]], "armor": [s1.armor, s2.armor],
		"shields": [s1.shields, s2.shields],
		"resonance": [_resonance_text(s1), _resonance_text(s2)],
		"turn": fsm.whose_turn() if fsm.phase == "duel" else -1,
		"stood": fsm.stood, "phase": fsm.phase, "status": _status_text(), "my_turn": _my_turn(),
	})

## Всплывающие сообщения — лентой поверх экрана (2D, на тёмной плашке, чтобы
## читались поверх карт). У каждой «дорожки» (lane: аватар, стол игрока, ряд
## щитов, колода) своя стопка у точки стола на экране. Новое сообщение
## появляется у основания, все сообщения дорожки вместе плавно поднимаются,
## следующее встаёт под предыдущим и не налезает на него. Живёт FLOAT_LIFE с.
const FLOAT_LIFE := 4.5         ## сек на экране
const FLOAT_FADE := 0.8         ## сек на исчезновение
const FLOAT_SPEED := 22.0       ## px/с — скорость подъёма
const FLOAT_GAP := 6.0          ## px между сообщениями
const FLOAT_MAX := 5            ## больше в дорожке — старейшее тает раньше
const AVATAR_LANE_DROP := 175.0 ## px: дорожка аватара начинается под ним, над дальним краем стола
var _lanes := {}                ## lane -> { pos: Vector3, items: [ { box, offset, age } ] }, новые в конце
var _float_layer: CanvasLayer

## pos — точка в 3D, к которой привязана дорожка; size — размер шрифта (как у Label3D, ×0.45 для экрана).
func float_text(text: String, pos: Vector3, color: Color, size := 56, lane := "") -> void:
	if lane == "":
		lane = "%.1f,%.1f" % [pos.x, pos.z]
	if _float_layer == null:
		_float_layer = CanvasLayer.new()
		_float_layer.layer = 5
		add_child(_float_layer)
	var box := PanelContainer.new()
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.03, 0.03, 0.05, 0.78)
	sb.set_corner_radius_all(8)
	sb.content_margin_left = 12
	sb.content_margin_right = 12
	sb.content_margin_top = 3
	sb.content_margin_bottom = 5
	sb.border_color = Color(color, 0.55)
	sb.border_width_left = 3
	box.add_theme_stylebox_override("panel", sb)
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var l := Label.new()
	l.text = text
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.add_theme_font_override("font", FONT_BOLD)
	l.add_theme_font_size_override("font_size", maxi(16, int(size * 0.45)))
	l.add_theme_color_override("font_color", color)
	box.add_child(l)
	box.modulate.a = 0.0
	_float_layer.add_child(box)
	box.size = box.get_combined_minimum_size()
	if lane.begins_with("avatar"):
		pos = avatars[int(lane.substr(6))].global_position
	if not _lanes.has(lane):
		_lanes[lane] = {"pos": pos, "items": []}
	_lanes[lane].pos = pos
	var list: Array = _lanes[lane].items
	list.append({"box": box, "offset": 0.0, "age": 0.0})
	if list.size() > FLOAT_MAX:   # переполнение — старейшее доживает 0.5 с
		var old: Dictionary = list[list.size() - FLOAT_MAX - 1]
		old.age = maxf(old.age, FLOAT_LIFE - 0.5)
	_update_floats(0.0)

func _update_floats(delta: float) -> void:
	if camera == null:
		return
	var screen := get_viewport().get_visible_rect().size
	for lane in _lanes.keys():
		var list: Array = _lanes[lane].items
		var anchor: Vector2 = camera.unproject_position(_lanes[lane].pos)
		if lane.begins_with("avatar"):
			anchor.y += AVATAR_LANE_DROP
		# от нового к старому: каждое — не ниже верхнего края соседа снизу
		var floor_top := INF   # экранный y верхнего края соседа снизу
		for k in range(list.size() - 1, -1, -1):
			var it: Dictionary = list[k]
			var box: PanelContainer = it.box
			it.age += delta
			it.offset += FLOAT_SPEED * delta
			var y: float = anchor.y - it.offset - box.size.y
			if y + box.size.y > floor_top - FLOAT_GAP:   # налезает — поднять (плавно)
				var need: float = anchor.y - (floor_top - FLOAT_GAP)
				it.offset = need if delta == 0.0 or it.age < 0.05 else lerpf(it.offset, need, minf(1.0, delta * 14.0))
				y = anchor.y - it.offset - box.size.y
			floor_top = y
			var x := clampf(anchor.x - box.size.x * 0.5, 8.0, screen.x - box.size.x - 8.0)
			box.position = Vector2(x, y)
			var a := 1.0
			if it.age < 0.25:
				a = it.age / 0.25
			elif it.age > FLOAT_LIFE - FLOAT_FADE:
				a = clampf((FLOAT_LIFE - it.age) / FLOAT_FADE, 0.0, 1.0)
			box.modulate.a = a
		for k in range(list.size() - 1, -1, -1):
			if list[k].age >= FLOAT_LIFE:
				list[k].box.queue_free()
				list.remove_at(k)
		if list.is_empty():
			_lanes.erase(lane)

func _row_center(player: int) -> Vector3:
	return Vector3(0, 0.6, TABLE_Z[player])

func _combat_text(e: Dictionary) -> String:
	var part := func(who: String, i: int) -> String:
		var t: String = ("%s −%d HP" % [who, e.damage[i]]) if e.damage[i] > 0 else (who + " без урона")
		if e.shield_damage[i] > 0:
			t += " (щиты −%d)" % e.shield_damage[i]
		return t
	var head := "Размен"
	if e.busted[PLAYER] and e.busted[BOT]:
		head = "Оба перебрали"
	elif e.busted[PLAYER]:
		head = "Перебор у вас — вы не бьёте"
	elif e.busted[BOT]:
		head = "Враг перебрал — он не бьёт"
	var tail := ""
	if e.get("fatigue", 0) > 0:
		tail = "\nУсталость: обоим −%d HP" % e.fatigue
	return "%s:\n%s, %s%s" % [head, part.call("вы", PLAYER), part.call("враг", BOT), tail]

func _on_event(e: Dictionary) -> void:
	var p: int = e.get("player", -1)
	match e.type:
		"bust":
			camera.shake(0.12, 0.4)
			float_text("ПЕРЕБОР!", avatars[p].head_position(), DAMAGE_COLOR, 72, "avatar%d" % p)
		"combat":
			_result_text = _combat_text(e)
			_result_left = RESULT_PAUSE
			for i in [PLAYER, BOT]:
				var o: int = 1 - i
				if not e.busted[i] and fsm.table_stats(i).atk > 0:
					avatars[i].attack(avatars[o].global_position - avatars[i].global_position)
				if e.damage[i] > 0:
					camera.shake(0.04 + minf(0.12, e.damage[i] * 0.01), 0.3)
					avatars[i].hurt()
					float_text("−%d" % e.damage[i], avatars[i].head_position(), DAMAGE_COLOR, 80, "avatar%d" % i)
				if e.healed[i] > 0:
					avatars[i].heal()
					float_text("+%d HP" % e.healed[i], avatars[i].head_position(), HEAL_COLOR, 52, "avatar%d" % i)
				if not e.destroyed[i].is_empty():
					float_text("Щит разрушен: " + ", ".join(e.destroyed[i]), Vector3(0, 0.5, SHIELD_Z[i]), SHIELD_COLOR, 40, "shield%d" % i)
		"spell":
			print("[spell] ", e.text)
			float_text(e.text, _row_center(p), FIZZLE_COLOR if e.fizzle else SPELL_COLOR, 40, "table%d" % p)
			var o: int = 1 - p
			if e.damage > 0:
				camera.shake(0.05, 0.25)
				avatars[o].hurt()
				float_text("−%d" % e.damage, avatars[o].head_position(), DAMAGE_COLOR, 72, "avatar%d" % o)
			if e.heal > 0:
				avatars[p].heal()
				float_text("+%d HP" % e.heal, avatars[p].head_position(), HEAL_COLOR, 60, "avatar%d" % p)
		"shield_full":
			float_text("Щитов уже 4: %s в сброс" % e.card.name, DECK_POS + Vector3(0, 0.6, 0.6), SHIELD_COLOR, 36, "deck")
		"reshuffle":
			float_text("Сброс замешан в колоду", DECK_POS + Vector3(0, 0.6, 0.6), SPELL_COLOR, 36, "deck")
		"trait":
			float_text(e.text, _row_center(p), Color(1, 0.84, 0.4), 40, "table%d" % p)
		"phase2":
			camera.shake(0.18, 0.6)
			avatars[p].hurt()
			float_text(e.text, avatars[p].head_position(), Color(0.85, 0.4, 1), 60, "avatar%d" % p)
		"game_over":
			for i in [PLAYER, BOT]:
				if fsm.winner != fsm.players[i].name:
					avatars[i].defeat()
		"dealt":
			_combat_stats = []
			_result_text = ""   # новый раунд — убираем итог прошлого
	_dirty = true

# ------------------------------------------------------------------
# Ход ИИ и игрока
# ------------------------------------------------------------------
func _player_action(action: String) -> void:
	if not _my_turn():
		return
	if action == "hit":
		fsm.hit()
	else:
		fsm.stand()

func _schedule_ai() -> void:
	if fsm.phase != "duel" or _ai_thinking or _cleanup_running:
		return
	var who: int = fsm.whose_turn()
	if who == BOT or (autoplay and who == PLAYER):
		_ai_thinking = true
		await get_tree().create_timer(BotAI.DECISION_DELAY, false).timeout
		_ai_thinking = false
		if fsm == null or fsm.phase != "duel" or fsm.whose_turn() != who or _cleanup_running:
			return
		var d := BotAI.decide(BotAI.context(fsm, who))
		print("[ai %d] %s — %s" % [who, d.action, d.reason])
		if d.action == "hit":
			fsm.hit()
		else:
			fsm.stand()

func _process(delta: float) -> void:
	_update_floats(delta)
	if fsm == null:
		return
	if _dirty and not _cleanup_running:
		_dirty = false
		_sync()
		_push_hud()
	_schedule_ai()
	if _cleanup_running or fsm.phase == "duel":
		return
	if fsm.phase == "game_over":
		if not _over_sent:
			_over_sent = true
			var f = fsm
			await get_tree().create_timer(2.2, false).timeout
			if is_same(f, fsm):
				battle_over.emit(f.winner == f.players[PLAYER].name, f.players[PLAYER].hp)
		return
	if fsm.phase == "cleanup":
		if _result_left > 0.0:   # пауза, чтобы прочитать итог боя
			_result_left -= delta
			return
		_cleanup_running = true
		var delay := 0.0
		for uid in _objects.keys():
			var obj: Dictionary = _objects[uid]
			if obj.zone == "table":
				_send_to_discard(obj, delay)
				delay += 0.05
		await get_tree().create_timer(delay + 0.4, false).timeout
		_cleanup_running = false
		fsm.update()   # уборка и следующая раздача
		_dirty = true
	else:
		# снимок статов до боя: после боя щиты разрушены и пересчёт MT/ATK
		# показывал бы не те числа, по которым считался размен
		_combat_stats = [fsm.table_stats(PLAYER), fsm.table_stats(BOT)]
		fsm.update()   # бой
