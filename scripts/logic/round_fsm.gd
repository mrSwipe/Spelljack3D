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
extends RefCounted

const CardsDB := preload("res://scripts/logic/cards_db.gd")
const CombatMath := preload("res://scripts/logic/combat_math.gd")
const Spells := preload("res://scripts/logic/spells.gd")

const A := 0
const B := 1
const MT_LIMIT := CombatMath.MT_LIMIT
const SHIELD_LIMIT := 4

var deck
var players: Array = []
var rng: Callable
var on_event: Callable
var phase := "deal"
var round_number := 0
var current := A
var stood := [false, false]
var winner = null   ## имя победителя или null (ничья / матч идёт)
var event_log: Array = []

## opts: { deck, player_a: {name, hp}, player_b: {name, hp}, rng?: Callable, on_event?: Callable }
func _init(opts: Dictionary) -> void:
	assert(opts.has("deck"), "RoundFSM: требуется deck")
	deck = opts.deck
	players = [opts.player_a, opts.player_b]
	if opts.has("rng") and opts.rng.is_valid():
		rng = opts.rng
	else:
		var gen := RandomNumberGenerator.new()
		gen.randomize()
		rng = func(lo: int, hi: int) -> int: return gen.randi_range(lo, hi)
	on_event = opts.get("on_event", Callable())
	for p in players:
		p.table = []
		if not p.has("shields"):
			p.shields = []
		p.mods = {"mt": 0, "atk": 0, "armor": 0}
		if not p.has("max_hp"):
			p.max_hp = p.hp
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

# ------------------------------------------------------------------
# Стихии
# ------------------------------------------------------------------

## Резонанс игрока i: { counts: {стихия: n}, bonus: {стихия: величина} }.
func resonance(i: int) -> Dictionary:
	var counts := {}
	for c in players[i].table + players[i].shields:
		counts[c.element] = counts.get(c.element, 0) + 1
	var bonus := {}
	for element in counts:
		var n: int = counts[element]
		if CardsDB.RESONANCE.has(element) and n >= CardsDB.RESONANCE_MIN:
			bonus[element] = CardsDB.RESONANCE[element].value * (2 if n >= CardsDB.RESONANCE_DOUBLE else 1)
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
	return s

func _table_mt(i: int) -> int:
	return table_stats(i).mt

# ------------------------------------------------------------------
# Колода
# ------------------------------------------------------------------

## Взять карту. Пустая колода сначала замешивает сброс. null — карт нет.
func draw_card():
	if deck.is_empty() and deck.discard_size() > 0:
		var count: int = deck.reshuffle_discard()
		_emit({"type": "reshuffle", "count": count})
	return deck.draw()

## Положить взятую карту игрока i на место по её виду.
func _place(i: int, card: Dictionary) -> void:
	var p: Dictionary = players[i]
	match card.kind:
		"defense":
			if p.shields.size() < SHIELD_LIMIT:
				card.fresh = true
				p.shields.append(card)
				_emit({"type": "shield_up", "player": i, "card": card})
			else:
				deck.discard(card)
				_emit({"type": "shield_full", "player": i, "card": card})
		"spell":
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
		_:
			p.table.append(card)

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
		if mt > MT_LIMIT:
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
	stood = [false, false]
	for _k in 2:
		for i in [A, B]:
			var card = draw_card()
			if card == null:
				_out_of_cards()
				return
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
	var card = draw_card()
	if card == null:
		_out_of_cards()
		return
	_emit({"type": "hit", "player": i, "card": card})
	_place(i, card)
	if _round_must_end():
		return
	_pass_turn()

func stand() -> void:
	assert(phase == "duel", "stand доступен только в фазе duel")
	stood[current] = true
	_emit({"type": "stand", "player": current, "mt": _table_mt(current)})
	_pass_turn()

# ------------------------------------------------------------------
# Фаза 3: бой
# ------------------------------------------------------------------
func _side(i: int) -> Dictionary:
	var s := table_stats(i)
	return {"name": players[i].name, "mt": s.mt, "atk": s.atk, "pierce": s.pierce,
		"armor": s.armor, "shields": players[i].shields, "heal": s.heal}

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
			deck.discard(sh)
			destroyed.append(sh.name)
	me.hp -= plan.to_hp
	return destroyed

func _start_combat() -> void:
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
	_emit({
		"type": "combat", "reason": result.reason, "winner": result.winner,
		"busted": [result.busted.a, result.busted.b],
		"damage": [result.plans.a.to_hp, result.plans.b.to_hp],
		"shield_damage": [result.plans.a.shield_total, result.plans.b.shield_total],
		"armor_absorbed": [result.plans.a.armor_absorbed, result.plans.b.armor_absorbed],
		"destroyed": [destroyed_a, destroyed_b],
		"healed": healed,
		"hp": [players[A].hp, players[B].hp],
	})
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
		deck.discard(p.table)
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
