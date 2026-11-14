## Пошаговый конечный автомат раунда Spelljack (правила v3).
## Чистая логика без узлов сцены. Колода и rng внедряются извне (детерминизм).
##
## Фазы: deal -> duel -> combat -> cleanup -> (deal следующего раунда | game_over)
## В фазе duel текущий игрок (current) вызывает hit() или stand().
##
## Карты (cards_db.gd):
##   attack  — ложится на стол, бьёт в бою, после раунда уходит в сброс;
##   defense — встаёт в ряд щитов игрока (до SHIELD_LIMIT) и остаётся между
##             раундами, пока прочность (def) > 0; MT щита считается только
##             в раунде, когда его взяли (fresh);
##   spell   — ложится на стол (MT в сумме) и сразу срабатывает (spells.gd).
## Стихии: резонанс (2+ карт одной стихии на столе и в щитах) и круг
## преимуществ (атака по переднему щиту слабой стихии сильнее).
##
## Игроки — индексы 0 (A, человек) и 1 (B, бот). События приходят в
## on_event (Callable) и копятся в event_log; каждое — Dictionary с полем type.
##
## Колоды: общая (opts.deck — классический матч) или своя у каждого
## (opts.decks = [колода A, колода B] — кампания). В личном режиме взятая карта
## помнит владельца (card.owner) и в сброс уходит в его колоду.
##
## Особенности героев и врагов — словарь players[i].traits (heroes.gd,
## enemies.gd). Пустой словарь = классические правила; ключи описаны в
## TRAIT_KEYS ниже, каждый читается в одном месте автомата.
extends RefCounted

const CardsDB := preload("res://scripts/logic/cards_db.gd")
const CombatMath := preload("res://scripts/logic/combat_math.gd")
const Spells := preload("res://scripts/logic/spells.gd")
const Deck := preload("res://scripts/logic/deck.gd")

const A := 0
const B := 1
const MT_LIMIT := CombatMath.MT_LIMIT
const SHIELD_LIMIT := 4

## Ключи traits и где они действуют:
##   mt_limit           — свой лимит MT вместо 21
##   enemy_mt_limit     — лимит MT соперника (не выше этого числа)
##   enemy_mt_tax       — сопернику +N MT каждый раунд
##   shield_bonus_def   — свои щиты входят в игру с +N прочности
##   stand_armor        — {min_mt, armor}: STAND с MT >= min_mt даёт броню
##   spell_discount     — заклинания стоят на N MT меньше
##   cheat              — N раз за раунд карта, ведущая к перебору, уходит обратно в колоду
##   bust_half_attack   — при переборе бьёт половиной ATK (без «мимо щитов»)
##   element_atk        — {стихия: N}: атаки этой стихии +N ATK
##   pierce_per_attack  — каждая своя атака +N урона мимо щитов
##   atk_bonus, pierce_bonus — постоянная прибавка к ATK / урону мимо щитов
##   round_armor        — броня каждый раунд
##   round_shield       — {name, element, def, max}: каждый раунд бесплатный щит,
##                        если щитов меньше max
##   resonance_always   — {стихия: 1}: резонанс стихии включён всегда
##   resonance_min      — {стихия: N}: резонанс стихии уже с N карт
##   regen              — +N HP после каждого боя
##   lifesteal          — лечение долей урона, нанесённого в HP соперника
##   hide_card          — первая карта соперника в раунде лежит рубашкой до боя
##   phase2             — {atk, text}: при HP <= половины — ярость, +atk навсегда
##   blackjack_atk      — MT ровно на лимите (21) к бою даёт +N ATK
##   stand_at           — (для ИИ) всегда STAND с этого MT
const TRAIT_KEYS := ["mt_limit", "enemy_mt_limit", "enemy_mt_tax", "shield_bonus_def",
	"stand_armor", "spell_discount", "cheat", "bust_half_attack", "element_atk",
	"pierce_per_attack", "atk_bonus", "pierce_bonus", "round_armor", "round_shield",
	"resonance_always", "resonance_min", "regen", "lifesteal", "hide_card", "phase2",
	"blackjack_atk", "stand_at"]

var deck            ## общая колода (классика) или колода игрока A
var decks: Array = []   ## личные колоды [A, B]; пусто — общая колода
var players: Array = []
var rng: Callable
var on_event: Callable
var phase := "deal"
var round_number := 0
var current := A
var stood := [false, false]
var winner = null   ## имя победителя или null (ничья / матч идёт)
var fatigue_from := 0   ## с этого раунда «усталость»: обоим (раунд − fatigue_from + 1) урона; 0 — нет
var event_log: Array = []

## opts: { deck, player_a: {name, hp}, player_b: {name, hp}, rng?: Callable, on_event?: Callable }
func _init(opts: Dictionary) -> void:
	assert(opts.has("deck") or opts.has("decks"), "RoundFSM: требуется deck или decks")
	if opts.has("decks"):
		decks = opts.decks
		deck = decks[A]
	else:
		deck = opts.deck
	players = [opts.player_a, opts.player_b]
	if opts.has("rng") and opts.rng.is_valid():
		rng = opts.rng
	else:
		var gen := RandomNumberGenerator.new()
		gen.randomize()
		rng = func(lo: int, hi: int) -> int: return gen.randi_range(lo, hi)
	on_event = opts.get("on_event", Callable())
	fatigue_from = opts.get("fatigue_from", 0)
	for p in players:
		p.table = []
		if not p.has("shields"):
			p.shields = []
		p.mods = {"mt": 0, "atk": 0, "armor": 0}
		if not p.has("max_hp"):
			p.max_hp = p.hp
		if not p.has("traits"):
			p.traits = {}
		p.enraged = false
		p.cheat_used = 0
	_start_deal()

static func other(i: int) -> int:
	return B if i == A else A

func _emit(event: Dictionary) -> void:
	event.round = round_number
	event_log.append(event)
	if on_event.is_valid():
		on_event.call(event)

func whose_turn() -> int:
	return current

## Колода, из которой берёт игрок i.
func deck_of(i: int):
	return decks[i] if not decks.is_empty() else deck

## Сбросить карту в колоду владельца. Жетоны (щит «Слизь») просто исчезают.
func discard_card(card) -> void:
	if card == null:
		return
	if card is Array:
		for c in card:
			discard_card(c)
		return
	if card.get("token", false):
		return
	card.erase("hidden")
	deck_of(card.get("owner", A)).discard(card)

## Значение особенности игрока i (или def).
func trait_of(i: int, key: String, def = null):
	return players[i].traits.get(key, def)

## Лимит MT игрока i с учётом своих особенностей и особенностей соперника.
func mt_limit(i: int) -> int:
	var lim: int = trait_of(i, "mt_limit", MT_LIMIT)
	var cap: int = trait_of(other(i), "enemy_mt_limit", 0)
	if cap > 0:
		lim = mini(lim, cap)
	return lim

func _trait_event(i: int, text: String) -> void:
	_emit({"type": "trait", "player": i, "text": text})

# ------------------------------------------------------------------
# Стихии
# ------------------------------------------------------------------

## Резонанс игрока i: { counts: {стихия: n}, bonus: {стихия: величина} }.
func resonance(i: int) -> Dictionary:
	var counts := {}
	for c in players[i].table + players[i].shields:
		if not c.get("token", false):   # жетоны (Слизь) резонанс не дают
			counts[c.element] = counts.get(c.element, 0) + 1
	var bonus := {}
	var mins: Dictionary = trait_of(i, "resonance_min", {})
	for element in counts:
		var n: int = counts[element]
		if CardsDB.RESONANCE.has(element) and n >= mins.get(element, CardsDB.RESONANCE_MIN):
			bonus[element] = CardsDB.RESONANCE[element].value * (2 if n >= CardsDB.RESONANCE_DOUBLE else 1)
	var always: Dictionary = trait_of(i, "resonance_always", {})
	for element in always:
		bonus[element] = maxi(bonus.get(element, 0), CardsDB.RESONANCE[element].value * always[element])
	return {"counts": counts, "bonus": bonus}

## Бонус ATK за круг: атаки игрока i, чья стихия бьёт стихию переднего щита
## соперника. Возвращает [бонус, число карт].
func advantage(i: int) -> Array:
	var shields: Array = players[other(i)].shields
	if shields.is_empty():
		return [0, 0]
	var front: Dictionary = shields[0]
	var n := 0
	for c in players[i].table:
		if c.kind == "attack" and CardsDB.ELEMENTS[c.element].beats == front.element:
			n += 1
	return [n * CardsDB.ADVANTAGE_BONUS, n]

## Эффективные характеристики игрока i в этом раунде:
## { mt, atk, armor, pierce, shields (сумма прочности), heal, resonance }
func table_stats(i: int) -> Dictionary:
	var me: Dictionary = players[i]
	var res := resonance(i)
	var enemy_res := resonance(other(i))
	var s := {"mt": 0, "atk": 0, "armor": 0, "shields": 0}
	for c in me.table:
		s.mt += c.mt
		if c.kind == "attack":
			s.atk += c.atk
	for sh in me.shields:
		if sh.get("fresh", false):
			s.mt += sh.mt
		s.shields += sh.def
	var b: Dictionary = res.bonus
	s.mt += me.mods.mt - b.get("water", 0) + enemy_res.bonus.get("dark", 0)
	s.atk += me.mods.atk + b.get("fire", 0) + advantage(i)[0]
	s.armor = me.mods.armor + b.get("earth", 0)
	s.pierce = b.get("air", 0)
	s.heal = b.get("light", 0)
	s.resonance = res
	# особенности героя / врага
	if not me.traits.is_empty():
		var element_atk: Dictionary = trait_of(i, "element_atk", {})
		var attacks := 0
		for c in me.table:
			if c.kind == "attack":
				attacks += 1
				s.atk += element_atk.get(c.element, 0)
		s.atk += trait_of(i, "atk_bonus", 0)
		s.pierce += trait_of(i, "pierce_bonus", 0) + trait_of(i, "pierce_per_attack", 0) * attacks
		s.armor += trait_of(i, "round_armor", 0)
		if me.enraged:
			s.atk += trait_of(i, "phase2", {}).get("atk", 0)
	s.limit = mt_limit(i)
	if s.mt == s.limit:
		s.atk += trait_of(i, "blackjack_atk", 0)
	return s

func _table_mt(i: int) -> int:
	return table_stats(i).mt

# ------------------------------------------------------------------
# Колода
# ------------------------------------------------------------------

## Взять карту игроку i. Пустая колода сначала замешивает сброс. null — карт нет.
func draw_card(i: int = A):
	var d = deck_of(i)
	if d.is_empty() and d.discard_size() > 0:
		var count: int = d.reshuffle_discard()
		_emit({"type": "reshuffle", "count": count, "player": i})
	var card = d.draw()
	if card != null:
		card.owner = i
	return card

## Положить взятую карту игрока i на место по её виду.
func _place(i: int, card: Dictionary) -> void:
	var p: Dictionary = players[i]
	match card.kind:
		"defense":
			if p.shields.size() < SHIELD_LIMIT:
				card.fresh = true
				card.def += trait_of(i, "shield_bonus_def", 0)
				p.shields.append(card)
				_emit({"type": "shield_up", "player": i, "card": card})
			else:
				discard_card(card)
				_emit({"type": "shield_full", "player": i, "card": card})
		"spell":
			var discount: int = trait_of(i, "spell_discount", 0)
			if discount > 0:
				card.mt = maxi(0, card.mt - discount)   # base_mt вернётся в сбросе
			p.table.append(card)
			var ctx := {"fsm": self, "player": i, "enemy": other(i), "card": card, "rng": rng}
			Spells.apply(ctx)
			var r: Dictionary = ctx.get("result", {})
			_emit({
				"type": "spell", "player": i, "card": card, "effect": card.effect,
				"text": r.get("text", ""), "damage": r.get("damage", 0), "heal": r.get("heal", 0),
				"fizzle": r.get("fizzle", false), "broken": r.get("broken", null),
				"hp": [players[A].hp, players[B].hp],
			})
			_check_phase2()
		_:
			p.table.append(card)

## Ярость (phase2): при HP <= половины — постоянная прибавка к ATK.
func _check_phase2() -> void:
	for i in [A, B]:
		var p: Dictionary = players[i]
		var p2 = trait_of(i, "phase2")
		if p2 != null and not p.enraged and p.hp > 0 and p.hp * 2 <= p.max_hp:
			p.enraged = true
			_emit({"type": "phase2", "player": i, "text": p2.get("text", "Ярость")})

## Карт нет совсем: побеждает тот, у кого больше HP.
func _out_of_cards() -> void:
	_emit({"type": "deck_empty"})
	var hp_a: int = players[A].hp
	var hp_b: int = players[B].hp
	winner = players[A].name if hp_a > hp_b else (players[B].name if hp_b > hp_a else null)
	phase = "game_over"
	_emit({"type": "game_over", "winner": winner, "reason": "deck_empty"})

## После карты: перебор или смерть от заклинания — дуэль сразу идёт в бой.
func _round_must_end() -> bool:
	var ended := false
	for i in [A, B]:
		var mt := _table_mt(i)
		if mt > mt_limit(i):
			_emit({"type": "bust", "player": i, "mt": mt})
			ended = true
	if players[A].hp <= 0 or players[B].hp <= 0:
		ended = true
	if ended:
		phase = "combat"
		_emit({"type": "phase", "phase": "combat"})
	return ended

# ------------------------------------------------------------------
# Фаза 1: раздача и инициатива
# ------------------------------------------------------------------
func _start_deal() -> void:
	round_number += 1
	phase = "deal"
	for p in players:
		p.table = []
		p.mods = {"mt": 0, "atk": 0, "armor": 0}
		p.cheat_used = 0
	stood = [false, false]
	for i in [A, B]:
		var tax: int = trait_of(other(i), "enemy_mt_tax", 0)
		if tax > 0:
			players[i].mods.mt += tax
		var rs = trait_of(i, "round_shield")
		if rs != null and players[i].shields.size() < mini(SHIELD_LIMIT, rs.get("max", SHIELD_LIMIT)):
			var token := Deck.instance({"id": "token", "name": rs.name, "element": rs.element,
				"kind": "defense", "type": "unit", "mt": 0, "atk": 0, "def": rs.def})
			token.token = true
			token.owner = i
			players[i].shields.append(token)
			_emit({"type": "shield_up", "player": i, "card": token, "token": true})
	for k in 2:
		for i in [A, B]:
			var card = draw_card(i)
			if card == null:
				_out_of_cards()
				return
			if k == 0 and trait_of(other(i), "hide_card", false):
				card.hidden = true   # Иллюзионист: карта лежит рубашкой до боя
			_emit({"type": "dealt", "player": i, "card": card})
			_place(i, card)
	# Инициатива: у кого сумма MT строго меньше — ходит первым
	var mt_a := _table_mt(A)
	var mt_b := _table_mt(B)
	if mt_a < mt_b:
		current = A
	elif mt_b < mt_a:
		current = B
	else:
		current = rng.call(1, 2) - 1
	_emit({"type": "initiative", "first": current, "mt": [mt_a, mt_b], "random": mt_a == mt_b})
	phase = "duel"
	_round_must_end()   # заклинания раздачи могли перегрузить или добить

# ------------------------------------------------------------------
# Фаза 2: дуэль
# ------------------------------------------------------------------

## Переход хода с правилом добивания: если соперник STAND, текущий игрок
## продолжает действовать подряд.
func _pass_turn() -> void:
	if stood[A] and stood[B]:
		phase = "combat"
		_emit({"type": "phase", "phase": "combat"})
		return
	var o := other(current)
	if stood[o]:
		_emit({"type": "finishing", "player": current})
		return
	current = o
	_emit({"type": "turn", "player": o})   # UI узнаёт о смене хода только из событий

func hit() -> void:
	assert(phase == "duel", "hit доступен только в фазе duel")
	assert(not stood[current], "игрок уже STAND")
	var i := current
	var card = draw_card(i)
	if card == null:
		_out_of_cards()
		return
	if _try_cheat(i, card):
		_pass_turn()
		return
	_emit({"type": "hit", "player": i, "card": card})
	_place(i, card)
	if _round_must_end():
		return
	_pass_turn()

## Шулер: раз за раунд карта, после которой был бы перебор, незаметно
## возвращается в колоду (заклинания не возвращаются — они уже сработали бы).
func _try_cheat(i: int, card: Dictionary) -> bool:
	var p: Dictionary = players[i]
	if p.cheat_used >= trait_of(i, "cheat", 0) or card.kind == "spell":
		return false
	var add: int = card.mt
	if card.kind == "defense" and p.shields.size() >= SHIELD_LIMIT:
		add = 0
	if _table_mt(i) + add <= mt_limit(i):
		return false
	p.cheat_used += 1
	card.erase("owner")
	deck_of(i).put_back(card)
	_emit({"type": "cheat", "player": i, "card": card})
	_trait_event(i, "Шулер: «%s» вернулась в колоду" % card.name)
	return true

func stand() -> void:
	assert(phase == "duel", "stand доступен только в фазе duel")
	var sa = trait_of(current, "stand_armor")
	if sa != null and _table_mt(current) >= sa.min_mt:
		players[current].mods.armor += sa.armor
		_trait_event(current, "Стойкость: +%d брони" % sa.armor)
	stood[current] = true
	_emit({"type": "stand", "player": current, "mt": _table_mt(current)})
	_pass_turn()

# ------------------------------------------------------------------
# Фаза 3: бой
# ------------------------------------------------------------------
func _side(i: int) -> Dictionary:
	var s := table_stats(i)
	return {"name": players[i].name, "mt": s.mt, "atk": s.atk, "pierce": s.pierce,
		"armor": s.armor, "shields": players[i].shields, "heal": s.heal,
		"limit": s.limit, "bust_half": trait_of(i, "bust_half_attack", false)}

func _apply_plan(i: int, plan: Dictionary) -> Array:
	var me: Dictionary = players[i]
	var destroyed := []
	# урон по щитам с конца, чтобы индексы не сбивались при удалении
	for k in range(plan.hits.size() - 1, -1, -1):
		var h: Dictionary = plan.hits[k]
		var sh: Dictionary = me.shields[h.index]
		sh.def -= h.amount
		if sh.def <= 0:
			me.shields.remove_at(h.index)
			discard_card(sh)
			destroyed.append(sh.name)
	me.hp -= plan.to_hp
	return destroyed

func _start_combat() -> void:
	for p in players:   # Иллюзия рассеивается к бою
		for c in p.table + p.shields:
			c.erase("hidden")
	var sa := _side(A)
	var sb := _side(B)
	var result := CombatMath.resolve_combat(sa, sb)
	var destroyed_a := _apply_plan(A, result.plans.a)
	var destroyed_b := _apply_plan(B, result.plans.b)
	# Резонанс Света: лечение после боя (если игрок жив)
	var healed := [0, 0]
	for i in [A, B]:
		var s: Dictionary = sa if i == A else sb
		var p: Dictionary = players[i]
		if s.heal > 0 and p.hp > 0:
			var before: int = p.hp
			p.hp = mini(p.max_hp, p.hp + s.heal)
			healed[i] = p.hp - before
	# Усталость: затяжной бой (щиты против щитов) не длится вечно
	var fatigue := 0
	if fatigue_from > 0 and round_number >= fatigue_from:
		fatigue = round_number - fatigue_from + 1
		for p in players:
			p.hp -= fatigue
	# Особенности: вампиризм и регенерация (тоже только живым)
	var dealt := [result.plans.b.to_hp, result.plans.a.to_hp]   # урон, нанесённый i в HP соперника
	for i in [A, B]:
		var p: Dictionary = players[i]
		if p.hp <= 0 or p.traits.is_empty():
			continue
		var extra: int = int(dealt[i] * trait_of(i, "lifesteal", 0.0)) + trait_of(i, "regen", 0)
		if extra > 0:
			var before: int = p.hp
			p.hp = mini(p.max_hp, p.hp + extra)
			healed[i] += p.hp - before
	_emit({
		"type": "combat", "reason": result.reason, "winner": result.winner,
		"busted": [result.busted.a, result.busted.b],
		"damage": [result.plans.a.to_hp, result.plans.b.to_hp],
		"shield_damage": [result.plans.a.shield_total, result.plans.b.shield_total],
		"armor_absorbed": [result.plans.a.armor_absorbed, result.plans.b.armor_absorbed],
		"destroyed": [destroyed_a, destroyed_b],
		"healed": healed,
		"fatigue": fatigue,
		"hp": [players[A].hp, players[B].hp],
	})
	_check_phase2()
	phase = "cleanup"

# ------------------------------------------------------------------
# Фаза 4: уборка
# ------------------------------------------------------------------
func _start_cleanup() -> void:
	var dead := []
	for i in [A, B]:
		if players[i].hp <= 0:
			dead.append(i)
	if not dead.is_empty():
		_emit({"type": "death", "players": dead})
		winner = null if dead.size() == 2 else players[other(dead[0])].name
		phase = "game_over"
		_emit({"type": "game_over", "winner": winner})
		return
	var n: int = players[A].table.size() + players[B].table.size()
	for p in players:
		discard_card(p.table)
		p.table = []
		for sh in p.shields:
			sh.fresh = false
	_emit({"type": "cleanup", "discard": n})
	_start_deal()

## Продвигает фазы combat и cleanup (deal запускается сам).
func update() -> void:
	match phase:
		"deal": _start_deal()
		"combat": _start_combat()
		"cleanup": _start_cleanup()
