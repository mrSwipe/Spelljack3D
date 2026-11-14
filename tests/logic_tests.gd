## Юнит-тесты чистой логики Spelljack.
## Запуск из корня проекта:
##   godot --headless --path . -s res://tests/logic_tests.gd
## Код выхода 0 — все тесты прошли, 1 — есть падения.
extends SceneTree

const CardsDB := preload("res://scripts/logic/cards_db.gd")
const Deck := preload("res://scripts/logic/deck.gd")
const CombatMath := preload("res://scripts/logic/combat_math.gd")
const Spells := preload("res://scripts/logic/spells.gd")
const RoundFSM := preload("res://scripts/logic/round_fsm.gd")
const BotAI := preload("res://scripts/logic/bot_ai.gd")
const Heroes := preload("res://scripts/logic/heroes.gd")
const Enemies := preload("res://scripts/logic/enemies.gd")
const Campaign := preload("res://scripts/logic/campaign.gd")

var passed := 0
var failed := 0
var _current_errors: Array = []

func _initialize() -> void:
	_run_all()
	print("\n%d passed, %d failed" % [passed, failed])
	quit(1 if failed > 0 else 0)

# ------------------------------------------------------------------
# Мини-фреймворк: проверки копят ошибки, тест падает, если они есть
# ------------------------------------------------------------------
func test(name: String, fn: Callable) -> void:
	_current_errors = []
	fn.call()
	if _current_errors.is_empty():
		passed += 1
	else:
		failed += 1
		print("FAIL  %s\n      %s" % [name, "\n      ".join(_current_errors)])

func eq(a, b, msg := "eq") -> void:
	if a != b:
		_current_errors.append("%s: ожидалось %s, получено %s" % [msg, str(b), str(a)])

func ok(cond: bool, msg: String) -> void:
	if not cond:
		_current_errors.append(msg)

## Детерминированный rng(min, max): Park–Miller (16807, mod 2^31−1).
static func make_rng(seed: int) -> Callable:
	var state := [seed % 2147483646 + 1]
	return func(lo: int, hi: int) -> int:
		state[0] = (state[0] * 16807) % 2147483647
		return lo + state[0] % (hi - lo + 1)

static func by_id(id: String) -> Dictionary:
	var c := CardsDB.get_by_id(id)
	assert(not c.is_empty(), "нет карты " + id)
	return c

## Колода с заданным порядком взятия: ids[0] возьмут первой.
## rng(1, i) = i — тасовка ничего не меняет.
static func stacked_deck(ids: Array):
	var list := []
	for k in range(ids.size() - 1, -1, -1):
		list.append(by_id(ids[k]))
	return Deck.new(list, func(_lo: int, hi: int) -> int: return hi)

## Автомат с личными колодами и особенностями. Раздача: A, B, A, B — каждый из своей.
func fsm_traits(ids_a: Array, ids_b: Array, traits_a: Dictionary, traits_b: Dictionary, events = null):
	return RoundFSM.new({
		"decks": [stacked_deck(ids_a), stacked_deck(ids_b)],
		"player_a": {"name": "A", "hp": 30, "traits": traits_a},
		"player_b": {"name": "B", "hp": 30, "traits": traits_b},
		"rng": make_rng(1),
		"on_event": func(e): if events != null: events.append(e),
	})

## Автомат на заданной колоде. Раздача берёт 4 карты: А, Б, А, Б.
func fsm_with(ids: Array, events = null):
	return RoundFSM.new({
		"deck": stacked_deck(ids),
		"player_a": {"name": "A", "hp": 30}, "player_b": {"name": "B", "hp": 30},
		"rng": make_rng(1),
		"on_event": func(e): if events != null: events.append(e),
	})

func new_fsm(seed: int, events = null):
	return RoundFSM.new({
		"deck": Deck.new(CardsDB.all_cards(), make_rng(seed)),
		"player_a": {"name": "A", "hp": 30}, "player_b": {"name": "B", "hp": 30},
		"rng": make_rng(seed + 100),
		"on_event": func(e): if events != null: events.append(e),
	})

static func saw(events: Array, type: String):
	for e in events:
		if e.type == type:
			return e
	return null

func _run_all() -> void:
	# ---------------- База карт и колода ----------------
	test("база: 42 карты — по 7 на стихию (3 атаки, 2 щита, 2 заклинания)", func():
		var all := CardsDB.all_cards()
		eq(all.size(), 42, "всего")
		var n := {}
		for c in all:
			ok(CardsDB.ELEMENTS.has(c.element), c.id + ": неизвестная стихия")
			var k: String = c.element + ":" + c.kind
			n[k] = n.get(k, 0) + 1
			if c.kind == "attack": ok(c.atk > 0 and c.def == 0, c.id)
			if c.kind == "defense": ok(c.def > 0 and c.atk == 0, c.id)
			if c.kind == "spell": ok(CardsDB.EFFECTS.has(c.effect), c.id + ": нет эффекта")
		for el in CardsDB.ELEMENT_ORDER:
			eq(n.get(el + ":attack", 0), 3, el + " атака")
			eq(n.get(el + ":defense", 0), 2, el + " защита")
			eq(n.get(el + ":spell", 0), 2, el + " заклинания"))

	test("колода: одинаковый seed — одинаковый порядок", func():
		var a = Deck.new(CardsDB.all_cards(), make_rng(5))
		var b = Deck.new(CardsDB.all_cards(), make_rng(5))
		for _k in 42:
			eq(a.draw().id, b.draw().id, "порядок"))

	test("колода: копии карт; сброс возвращает исходные MT и прочность", func():
		var deck = Deck.new(CardsDB.all_cards(), make_rng(2))
		var card: Dictionary = deck.draw()
		card.mt = 99
		card.def = -5
		deck.discard(card)
		eq(card.mt, by_id(card.id).mt, "MT")
		eq(card.def, by_id(card.id).def, "DEF"))

	test("колода: reshuffle_discard возвращает сброс", func():
		var deck = Deck.new(CardsDB.all_cards(), make_rng(4))
		var all := []
		while not deck.is_empty():
			all.append(deck.draw())
		deck.discard(all)
		eq(deck.reshuffle_discard(), 42)
		eq(deck.size(), 42)
		eq(deck.discard_size(), 0))

	# ---------------- Бой ----------------
	test("урон: мимо щитов → броня → щиты по порядку → HP", func():
		var plan := CombatMath.distribute_damage(20, 3, 5, [{"def": 4}, {"def": 10}])
		eq(plan.armor_absorbed, 5, "броня")
		eq(plan.shield_total, 12, "щиты")
		eq(plan.to_hp, 3, "HP")
		eq(plan.hits.size(), 2)
		eq(plan.hits[0].destroyed, true)
		eq(plan.hits[1].destroyed, false)
		eq(CombatMath.distribute_damage(30, 0, 0, [{"def": 5}]).to_hp, 25, "перелив в HP"))

	test("бой: перебравший не бьёт и теряет броню, но щиты защищают", func():
		var r := CombatMath.resolve_combat(
			{"name": "A", "mt": 23, "atk": 15, "pierce": 0, "armor": 5, "shields": [{"def": 6}]},
			{"name": "B", "mt": 18, "atk": 10, "pierce": 0, "armor": 0, "shields": []})
		eq(r.reason, "bust")
		eq(r.plans.b.to_hp, 0, "А не наносит урона")
		eq(r.plans.a.armor_absorbed, 0, "броня перебравшего")
		eq(r.plans.a.shield_total, 6)
		eq(r.plans.a.to_hp, 4)
		eq(r.winner, "B"))

	# ---------------- Автомат: виды карт, щиты, стихии ----------------
	test("раздача: атака и заклинание — на стол, защита — в ряд щитов", func():
		var f = fsm_with(["f01", "w11", "f11", "w01", "a01", "a01"])
		eq(f.players[0].table.size(), 1, "стол А")
		eq(f.players[0].shields.size(), 1, "щиты А")
		eq(f.players[0].shields[0].id, "f11")
		eq(f.players[1].shields[0].id, "w11"))

	test("щит: MT только в раунде взятия; щит переживает раунд", func():
		var f = fsm_with(["e12", "f01", "l01", "w01", "a01", "a02", "d01", "e01"])
		eq(f.table_stats(0).mt, 11, "MT в раунде взятия")
		f.current = 0
		f.stand()
		f.stand()
		f.update()   # бой
		f.update()   # уборка и новая раздача
		eq(f.players[0].shields[0].id, "e12", "щит остался")
		ok(not f.players[0].shields[0].get("fresh", false), "щит больше не fresh")
		var mt := 0
		for c in f.players[0].table:
			mt += c.mt
		eq(f.table_stats(0).mt, mt - f.resonance(0).bonus.get("water", 0) + f.resonance(1).bonus.get("dark", 0), "MT щита не считается"))

	test("щиты: лимит 4, пятый уходит в сброс", func():
		var events := []
		var f = fsm_with(["a01", "a01", "a01", "a01"], events)
		for _k in 4:
			f.players[0].shields.append(Deck.instance(by_id("e11")))
		f.current = 0
		f.stood = [false, true]
		f.deck = stacked_deck(["a11"])
		f.hit()
		eq(f.players[0].shields.size(), 4, "щитов")
		ok(saw(events, "shield_full") != null, "нет shield_full"))

	test("резонанс: 2 огня +2 ATK, 3 огня +4 ATK", func():
		var f = fsm_with(["f01", "w01", "f02", "w11", "f03", "a01"])
		eq(f.table_stats(0).atk, 3 + 7 + 2, "2 огня")
		f.current = 0
		f.stood[1] = true
		f.hit()   # Дух огня
		eq(f.table_stats(0).atk, 3 + 7 + 11 + 4, "3 огня"))

	test("резонанс: вода −2 MT себе, тьма +2 MT сопернику, земля броня, воздух пробой", func():
		var f = fsm_with(["w01", "d01", "w11", "d11", "a01", "a01"])
		eq(f.table_stats(0).mt, 6, "MT А: 3 + 3, вода −2, тьма Б +2")
		var g = fsm_with(["e01", "a01", "e11", "a11", "f01", "f01"])
		eq(g.table_stats(0).armor, 3, "броня земли")
		eq(g.table_stats(1).pierce, 2, "пробой воздуха"))

	test("резонанс Света: +2 HP после боя", func():
		var f = fsm_with(["l01", "f01", "l11", "f02", "a01", "a01"])
		f.players[0].hp = 20
		f.current = 0
		f.stand()
		f.stand()
		f.update()
		var e: Dictionary = f.event_log[f.event_log.size() - 1]
		eq(e.type, "combat")
		eq(e.healed[0], 2, "лечение А"))

	test("круг: вода бьёт огненный щит, +2 ATK за каждую атаку воды", func():
		var f = fsm_with(["w01", "f11", "w02", "a01", "a01", "a01"])
		var adv: Array = f.advantage(0)
		eq(adv[1], 2)
		eq(adv[0], 4)
		eq(f.table_stats(0).atk, 3 + 7 + 4, "3 + 7 и круг +4"))

	# ---------------- Заклинания (при взятии) ----------------
	test("Огненная стрела — 3 урона мимо щитов", func():
		var f = fsm_with(["f21", "l11", "a01", "a01", "a01"])
		eq(f.players[1].hp, 27)
		eq(f.players[1].shields[0].def, 6, "щит не тронут"))

	test("Перегрузка — +5 ATK и +2 MT", func():
		var f = fsm_with(["f22", "a01", "f01", "a01", "a01"])
		eq(f.table_stats(0).atk, 3 + 5 + 2, "Искорка 3 + 5 + резонанс огня 2")
		eq(f.table_stats(0).mt, 6, "MT"))

	test("Лёгкость — −4 MT себе", func():
		var f = fsm_with(["w21", "a01", "e03", "a01"])
		eq(f.table_stats(0).mt, 2 + 10 - 4))

	test("Очищение — убирает самую тяжёлую свою карту", func():
		var f = fsm_with(["e03", "a01", "w22", "a01"])
		eq(f.players[0].table.size(), 1, "Титан ушёл")
		eq(f.players[0].table[0].id, "w22"))

	test("Железная кожа — +4 брони", func():
		var f = fsm_with(["e21", "a01", "a01", "a01"])
		eq(f.table_stats(0).armor, 4))

	test("Укрепление — +3 прочности каждому щиту, можно сверх исходной", func():
		var f = fsm_with(["e11", "a01", "a01", "a01"])
		f.players[0].shields[0].def = 2
		f.current = 0
		f.stood[1] = true
		f.deck = stacked_deck(["e22"])
		f.hit()
		eq(f.players[0].shields[0].def, 5, "2 + 3")
		f.deck = stacked_deck(["e22"])
		f.phase = "duel"
		f.hit()
		eq(f.players[0].shields[0].def, 8, "5 + 3"))

	test("Вихрь — разрушает передний щит соперника", func():
		var events := []
		var f = fsm_with(["a01", "a11", "a21", "a01"], events)
		eq(f.players[1].shields.size(), 0, "Ветряной барьер (3) разрушен")
		var e = saw(events, "spell")
		ok(e != null and e.broken != null, "нет broken"))

	test("Давление — +3 MT сопернику, может вызвать перебор", func():
		var f = fsm_with(["e03", "e02", "a01", "e01"])
		eq(f.phase, "duel")
		f.current = 1
		f.stood[0] = true
		f.deck = stacked_deck(["a12"])
		f.hit()   # Б: 7 + 4 + 6 (щит) = 17
		f.current = 0
		f.stood = [false, true]
		f.players[1].mods.mt = 2   # до 19
		f.deck = stacked_deck(["a22"])
		f.hit()   # +3 → 22
		eq(f.phase, "combat", "перебор соперника завершает дуэль"))

	test("Целебный свет — лечит, при полном HP не срабатывает", func():
		var events := []
		var f = fsm_with(["l21", "a01", "a01", "a01"], events)
		var e = saw(events, "spell")
		ok(e != null and e.fizzle, "при полном HP должно не сработать")
		f.players[0].hp = 20
		f.current = 0
		f.stood[1] = true
		f.deck = stacked_deck(["l21"])
		f.hit()
		eq(f.players[0].hp, 24))

	test("Ровно 21 — MT становится 21, ATK ×2", func():
		var f = fsm_with(["e03", "a01", "a02", "a01"])
		f.current = 0
		f.stood[1] = true
		var atk: int = f.table_stats(0).atk
		f.deck = stacked_deck(["l22"])
		f.hit()
		eq(f.table_stats(0).mt, 21, "MT")
		eq(f.table_stats(0).atk, atk * 2, "ATK"))

	test("Ожог маны — карта соперника +2 MT, база не портится", func():
		var f = fsm_with(["a01", "e03", "d21", "a01"])
		eq(f.table_stats(1).mt, 10 + 3 + 2)
		eq(by_id("e03").mt, 10, "база"))

	test("Похищение жизни — 2 урона и +2 HP себе", func():
		var f = fsm_with(["d22", "a01", "a01", "a01"])
		eq(f.players[1].hp, 28))

	# ---------------- Ход и полные матчи ----------------
	test("смена хода всегда сопровождается событием turn", func():
		for seed in range(1, 51):
			var events := []
			var f = new_fsm(seed, events)
			for _k in 3:
				if f.phase != "duel":
					break
				var before: int = f.current
				var n := events.size()
				f.hit()
				if f.phase == "duel" and f.current != before:
					var found := false
					for k in range(n, events.size()):
						if events[k].type == "turn" and events[k].player == f.current:
							found = true
					ok(found, "ход перешёл без turn (seed %d)" % seed))

	test("матчи: 300 партий ИИ×ИИ заканчиваются, все эффекты и резонансы встречаются", func():
		var effects := {}
		var res := {}
		var wins := {"A": 0, "B": 0, "draw": 0}
		var rounds := 0
		for seed in range(1, 301):
			var f = RoundFSM.new({
				"deck": Deck.new(CardsDB.all_cards(), make_rng(seed)),
				"player_a": {"name": "A", "hp": 30}, "player_b": {"name": "B", "hp": 30},
				"rng": make_rng(seed + 100),
				"on_event": func(e): if e.type == "spell" and not e.fizzle: effects[e.effect] = true,
			})
			var rng := make_rng(seed + 7)
			var steps := 0
			while f.phase != "game_over":
				steps += 1
				if steps > 20000:
					ok(false, "матч не закончился (seed %d)" % seed)
					break
				if f.phase == "duel":
					var ctx := BotAI.context(f, f.whose_turn(), rng)
					for el in ctx.my.resonance.bonus:
						res[el] = true
					if BotAI.decide(ctx).action == "hit":
						f.hit()
					else:
						f.stand()
				else:
					f.update()
			rounds += f.round_number
			var w: String = f.winner if f.winner != null else "draw"
			wins[w] += 1
		print("      300 матчей: A=%d B=%d ничья=%d, раундов в среднем %.1f" % [wins.A, wins.B, wins.draw, rounds / 300.0])
		for e in CardsDB.EFFECTS:
			ok(effects.has(e), "ни разу не сработал эффект " + e)
		for el in CardsDB.ELEMENT_ORDER:
			ok(res.has(el), "ни разу не было резонанса " + el))

	test("у каждого заклинания есть текст", func():
		for c in CardsDB.spell_cards():
			var d := Spells.describe(c)
			ok(d != "Нет эффекта" and d.length() > 0, c.id))

	# ------------------------------------------------------------------
	# Кампания: личные колоды, особенности героев и врагов
	# ------------------------------------------------------------------
	test("личные колоды: каждый берёт из своей, сброс — владельцу", func():
		var f = fsm_traits(["f01", "f02", "f03"], ["w01", "w02", "w03"], {}, {})
		eq(f.players[0].table.map(func(c): return c.id), ["f01", "f02"], "стол A")
		eq(f.players[1].table.map(func(c): return c.id), ["w01", "w02"], "стол B")
		f.stand(); f.stand(); f.update(); f.update()
		eq(f.decks[0].discard_size() + f.decks[0].size() + f.players[0].table.size(), 3, "карты A остались у A")
		eq(f.decks[1].discard_size() + f.decks[1].size() + f.players[1].table.size(), 3, "карты B остались у B"))

	test("лимит MT: свой (ведьма 22) и навязанный (Повелитель 19)", func():
		var f = fsm_traits(["f01", "f02"], ["w01", "w02"], {"mt_limit": 22}, {})
		eq(f.mt_limit(0), 22, "свой лимит")
		var g = fsm_traits(["f01", "f02"], ["w01", "w02"], {"mt_limit": 22}, {"enemy_mt_limit": 19})
		eq(g.mt_limit(0), 19, "навязанный ниже своего")
		eq(g.table_stats(0).limit, 19, "лимит в статах"))

	test("Шулер: карта с перебором возвращается в колоду", func():
		# A: f03(8) + e03(10) = 18; следующая e02(7) дала бы 25 > 21
		var f = fsm_traits(["f03", "e03", "e02"], ["w01", "a01", "w01", "a01"], {"cheat": 1}, {})
		f.current = 0
		f.hit()
		eq(f.players[0].table.size(), 2, "карта не легла на стол")
		eq(f.decks[0].size(), 1, "карта вернулась в колоду")
		ok(f.phase == "duel", "перебора нет"))

	test("Пиромант: при переборе бьёт половиной ATK", func():
		var plan := CombatMath.resolve_combat(
			{"name": "a", "mt": 24, "atk": 10, "pierce": 0, "armor": 0, "shields": [], "bust_half": true},
			{"name": "b", "mt": 15, "atk": 0, "pierce": 0, "armor": 0, "shields": []})
		eq(plan.plans.b.to_hp, 5, "половина ATK"))

	test("особенности в статах: стихия, мимо щитов, броня, ровно 21", func():
		var f = fsm_traits(["f01", "a01"], ["w01", "w01"],
			{"element_atk": {"fire": 2}, "pierce_per_attack": 1, "round_armor": 4}, {})
		var s: Dictionary = f.table_stats(0)
		eq(s.atk, 3 + 4 + 2, "ATK: 3 + 4 + огонь 2")
		eq(s.pierce, 2, "по 1 мимо щитов на атаку")
		eq(s.armor, 4, "броня каждый раунд")
		var g = fsm_traits(["f03", "e03", "a01"], ["w01", "w01"], {"blackjack_atk": 8}, {})
		g.players[0].mods.mt += 3   # 8 + 10 + 3 = 21
		eq(g.table_stats(0).atk, 11 + 12 + 8, "ровно 21 даёт +8 ATK"))

	test("Слизень: жетон-щит, не даёт резонанс, исчезает при разрушении", func():
		var f = fsm_traits(["f03", "f03"], ["w01", "e01"], {}, {"round_shield": {"name": "Слизь", "element": "water", "def": 4, "max": 1}})
		eq(f.players[1].shields.size(), 1, "жетон есть")
		ok(not f.resonance(1).counts.has("water") or f.resonance(1).counts.water == 1, "жетон не в счёте резонанса")
		f.stand(); f.stand(); f.update()
		eq(f.players[1].shields.size(), 0, "жетон разрушен (22 ATK)")
		eq(f.decks[1].discard_size(), 0, "жетон не попал в сброс"))

	test("Стужа и Морок: налог MT, первая карта скрыта до боя", func():
		var f = fsm_traits(["f01", "f02"], ["w01", "w02"], {}, {"enemy_mt_tax": 2, "hide_card": true})
		eq(f.table_stats(0).mt, 2 + 5 + 2, "MT +2")
		ok(f.players[0].table[0].get("hidden", false), "первая карта скрыта")
		ok(not f.players[0].table[1].get("hidden", false), "вторая открыта")
		f.stand(); f.stand(); f.update()
		ok(not f.players[0].table[0].get("hidden", false), "к бою раскрыта"))

	test("вампиризм, регенерация, ярость и усталость", func():
		var f = fsm_traits(["f03", "f03"], ["w01", "w01"], {"lifesteal": 0.5, "regen": 2}, {"phase2": {"atk": 4, "text": "x"}})
		f.players[0].hp = 20
		f.stand(); f.stand(); f.update()
		# A бьёт 22 + резонанс Огня 2 = 24 в B (30 HP): B = 6 <= 15 — ярость; A лечится 12 + 2
		eq(f.players[1].hp, 6, "B получил 24")
		eq(f.players[0].hp, 20 - 6 + 12 + 2, "A: −6, +12 вампиризм, +2 регенерация")
		ok(f.players[1].enraged, "B в ярости")
		var g = RoundFSM.new({"decks": [stacked_deck(["a11", "a11", "a11", "a11"]), stacked_deck(["w11", "w11", "w11", "w11"])],
			"player_a": {"name": "A", "hp": 30}, "player_b": {"name": "B", "hp": 30}, "rng": make_rng(1), "fatigue_from": 1})
		g.stand(); g.stand(); g.update()
		eq(g.players[0].hp, 29, "усталость 1 в первом раунде"))

	test("данные: 6 героев, 10 врагов, все карты существуют, ключи особенностей известны", func():
		eq(Heroes.all().size(), 6, "героев")
		eq(Enemies.all().size(), 10, "врагов")
		for x in Heroes.all() + Enemies.all():
			for id in x.deck:
				ok(not CardsDB.get_by_id(id).is_empty(), "%s: нет карты %s" % [x.id, id])
			for k in x.traits:
				ok(RoundFSM.TRAIT_KEYS.has(k), "%s: неизвестная особенность %s" % [x.id, k]))

	test("кампания: победа ведёт к награде, поражение выбивает героя", func():
		var c = Campaign.new(make_rng(3))
		c.start_run("knight")
		c.finish_battle(true, 10)
		eq(c.state, "reward", "после победы — награда")
		eq(c.run.stage, 1, "следующий враг")
		eq(c.run.rewards.size(), 3, "3 карты на выбор")
		eq(c.run.hp, 10 + 20, "лечение половиной максимума (40)")
		var n: int = c.run.deck.size()
		c.choose_reward(0)
		eq(c.run.deck.size(), n + 1, "карта добавлена")
		c.finish_battle(false, 0)
		eq(c.state, "select", "снова выбор героя")
		ok(not c.hero_alive("knight"), "рыцарь выбыл")
		for h in ["pyro", "witch", "cheat", "assassin", "druid"]:
			c.start_run(h)
			c.finish_battle(false, 0)
		eq(c.state, "lost", "пали все — кампания проиграна")
		c.new_campaign()
		eq(c.alive_heroes().size(), 6, "новая кампания со всеми")
		var d = Campaign.new()
		d.from_dict(c.to_dict())
		eq(d.state, c.state, "сохранение/загрузка"))

	test("кампания ИИ×ИИ доходит до конца без ошибок", func():
		var rng := make_rng(11)
		var c = Campaign.new(rng)
		var battles := 0
		while c.state != "lost" and c.state != "won" and battles < 200:
			if c.state == "select":
				c.start_run(c.alive_heroes()[0].id)
			elif c.state == "reward":
				c.choose_reward(1)
			else:
				var f = RoundFSM.new(c.battle_opts())
				var steps := 0
				while f.phase != "game_over" and steps < 5000:
					steps += 1
					if f.phase == "duel":
						if BotAI.decide(BotAI.context(f, f.whose_turn(), rng)).action == "hit":
							f.hit()
						else:
							f.stand()
					else:
						f.update()
				ok(f.phase == "game_over", "бой закончился")
				battles += 1
				c.finish_battle(f.winner == f.players[0].name, f.players[0].hp)
		ok(c.state == "lost" or c.state == "won", "кампания завершилась (%s, боёв %d)" % [c.state, battles]))
