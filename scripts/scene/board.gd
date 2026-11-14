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
const TABLE_Z := [0.93, -0.93]        ## ряд стола игрока / бота
const TABLE_STEP := 1.3
const SHIELD_Z := [2.7, -2.7]         ## ряд щитов игрока / бота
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
var _restart_pending := false
var _deck_label: Label3D
var _queued: Array = []
var _combat_stats: Array = []   ## статы на момент боя (до следующей раздачи)

@onready var hud = get_node(hud_path)
@onready var camera = get_node(camera_path)
@onready var avatars: Array = [get_node(hero_path), get_node(enemy_path)]

func _ready() -> void:
	hud.hit_pressed.connect(func(): _player_action("hit"))
	hud.stand_pressed.connect(func(): _player_action("stand"))
	hud.restart_pressed.connect(func(): if fsm and fsm.phase == "game_over": start_match())
	_build_deck_pile()

# ------------------------------------------------------------------
# Матч
# ------------------------------------------------------------------
func start_match() -> void:
	for uid in _objects:
		_objects[uid].node.queue_free()
	_objects.clear()
	_cleanup_running = false
	_ai_thinking = false
	_result_text = ""
	_result_left = 0.0
	for a in avatars:
		a.reset()
	# события первой раздачи приходят до присвоения fsm — копим их
	_queued.clear()
	fsm = null
	# общий rng на глобальном генераторе: main.gd задаёт seed (или randomize)
	var rng := func(lo: int, hi: int) -> int: return randi_range(lo, hi)
	var new_fsm = RoundFSM.new({
		"deck": Deck.new(CardsDB.all_cards(), rng),
		"rng": rng,
		"player_a": {"name": "Игрок", "hp": START_HP},
		"player_b": {"name": "Бот", "hp": START_HP},
		"on_event": _on_fsm_event,
	})
	fsm = new_fsm
	for e in _queued:
		_on_event(e)
	_queued.clear()
	_dirty = true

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
		"phase": "gallery", "status": "", "my_turn": false})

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
	await get_tree().create_timer(delay).timeout
	if not is_instance_valid(node):
		return
	node.set_face(false, 0.2)
	node.scale_to(1.0)
	node.move_to(DISCARD_POS + Vector3(0, CARD_Y + 0.02, 0), 0.32)
	await get_tree().create_timer(0.4).timeout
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
				obj.node.set_face(true)
				obj.zone = zone
				obj.player = player
	var delay := 0.0
	for uid in _objects.keys():
		if not seen.has(uid):
			_send_to_discard(_objects[uid], delay)
			delay += 0.05
	_deck_label.text = "Колода: %d" % fsm.deck.size()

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
		return "НИЧЬЯ"
	if _result_text != "":
		return _result_text
	if fsm.phase == "duel":
		if fsm.whose_turn() == PLAYER and not autoplay:
			return "Бот стоит. Ваш ход: HIT или STAND" if fsm.stood[BOT] else "Ваш ход: HIT или STAND"
		return "Ход бота…" if fsm.whose_turn() == BOT else "Ход ИИ за вас…"
	return ""

func _my_turn() -> bool:
	return not autoplay and fsm.phase == "duel" and fsm.whose_turn() == PLAYER \
		and not fsm.stood[PLAYER] and not _cleanup_running

func _push_hud() -> void:
	var frozen: bool = fsm.phase == "cleanup" and not _combat_stats.is_empty()
	var s1: Dictionary = _combat_stats[PLAYER] if frozen else fsm.table_stats(PLAYER)
	var s2: Dictionary = _combat_stats[BOT] if frozen else fsm.table_stats(BOT)
	hud.update_state({
		"hp": [fsm.players[PLAYER].hp, fsm.players[BOT].hp],
		"mt": [s1.mt, s2.mt], "atk": [s1.atk, s2.atk], "armor": [s1.armor, s2.armor],
		"shields": [s1.shields, s2.shields],
		"resonance": [_resonance_text(s1), _resonance_text(s2)],
		"turn": fsm.whose_turn() if fsm.phase == "duel" else -1,
		"stood": fsm.stood, "phase": fsm.phase, "status": _status_text(), "my_turn": _my_turn(),
	})

## Всплывающая надпись в 3D: поднимается и тает.
func float_text(text: String, pos: Vector3, color: Color, size := 56) -> void:
	var l := Label3D.new()
	l.text = text
	l.font = FONT_BOLD
	l.font_size = size
	l.pixel_size = 0.005
	l.modulate = color
	l.outline_size = 14
	l.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	l.no_depth_test = true
	l.render_priority = 10
	l.position = pos
	add_child(l)
	var t := create_tween()
	t.tween_property(l, "position", pos + Vector3(0, 0.9, 0), 1.2).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	t.parallel().tween_property(l, "modulate:a", 0.0, 0.7).set_delay(0.6)
	t.tween_callback(l.queue_free)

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
		head = "Бот перебрал — он не бьёт"
	return "%s:\n%s, %s" % [head, part.call("вы", PLAYER), part.call("бот", BOT)]

func _on_event(e: Dictionary) -> void:
	var p: int = e.get("player", -1)
	match e.type:
		"bust":
			camera.shake(0.12, 0.4)
			float_text("ПЕРЕБОР!", avatars[p].head_position(), DAMAGE_COLOR, 72)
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
					float_text("−%d" % e.damage[i], avatars[i].head_position(), DAMAGE_COLOR, 80)
				if e.healed[i] > 0:
					avatars[i].heal()
					float_text("Свет +%d HP" % e.healed[i], avatars[i].head_position() + Vector3(0, 0.5, 0), HEAL_COLOR, 44)
				if not e.destroyed[i].is_empty():
					float_text("Щит разрушен: " + ", ".join(e.destroyed[i]), Vector3(0, 0.5, SHIELD_Z[i]), SHIELD_COLOR, 40)
		"spell":
			print("[spell] ", e.text)
			float_text(e.text, _row_center(p), FIZZLE_COLOR if e.fizzle else SPELL_COLOR, 40)
			var o: int = 1 - p
			if e.damage > 0:
				camera.shake(0.05, 0.25)
				avatars[o].hurt()
				float_text("−%d" % e.damage, avatars[o].head_position(), DAMAGE_COLOR, 72)
			if e.heal > 0:
				avatars[p].heal()
				float_text("+%d HP" % e.heal, avatars[p].head_position(), HEAL_COLOR, 60)
		"shield_full":
			float_text("Щитов уже 4: %s в сброс" % e.card.name, DECK_POS + Vector3(0, 0.6, 0.6), SHIELD_COLOR, 36)
		"reshuffle":
			float_text("Сброс замешан в колоду", DECK_POS + Vector3(0, 0.6, 0.6), SPELL_COLOR, 36)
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
		await get_tree().create_timer(BotAI.DECISION_DELAY).timeout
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
		if autoplay and not _restart_pending:
			_restart_pending = true
			await get_tree().create_timer(3.0).timeout
			_restart_pending = false
			start_match()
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
		await get_tree().create_timer(delay + 0.4).timeout
		_cleanup_running = false
		fsm.update()   # уборка и следующая раздача
		_dirty = true
	else:
		# снимок статов до боя: после боя щиты разрушены и пересчёт MT/ATK
		# показывал бы не те числа, по которым считался размен
		_combat_stats = [fsm.table_stats(PLAYER), fsm.table_stats(BOT)]
		fsm.update()   # бой
