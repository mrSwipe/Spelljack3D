## Кампания-рогалик Spelljack. Чистая логика без узлов сцены.
##
## Кампания: 6 героев. Игрок выбирает живого героя и проходит забег —
## 10 врагов подряд. HP героя переносится между боями; после победы —
## лечение (HEAL_PART от максимума) и выбор 1 из 3 карт в колоду.
## Поражение — герой выбывает до конца кампании, забег начинается заново
## с другим героем. Пали все — кампания проиграна; победа над 10-м врагом —
## кампания выиграна. В обоих случаях следующая начинается со всеми героями.
##
## Состояние сериализуется в Dictionary (to_dict / from_dict) для сохранения.
extends RefCounted

const CardsDB := preload("res://scripts/logic/cards_db.gd")
const Heroes := preload("res://scripts/logic/heroes.gd")
const Enemies := preload("res://scripts/logic/enemies.gd")
const Deck := preload("res://scripts/logic/deck.gd")

const HEAL_PART := 0.5      ## лечение после победы, доля максимума HP
const REWARD_CHOICES := 3
const FATIGUE_FROM := 10    ## с 10-го раунда боя — усталость (см. RoundFSM)

## state: "select" (выбор героя) | "battle" | "reward" | "won" (кампания пройдена) | "lost" (пали все)
var state := "select"
var fallen: Array = []      ## id выбывших героев
var run = null              ## {hero, hp, max_hp, deck: [id], stage, rewards: [id]}
var campaigns_won := 0
var rng: Callable

func _init(rng_fn: Callable = Callable()) -> void:
	rng = rng_fn if rng_fn.is_valid() else Deck.default_rng()

func hero_alive(id: String) -> bool:
	return not fallen.has(id)

func alive_heroes() -> Array:
	return Heroes.all().filter(func(h): return hero_alive(h.id))

## Начать забег героем (только живым, только в состоянии select).
func start_run(hero_id: String) -> void:
	assert(state == "select" and hero_alive(hero_id), "нельзя начать забег")
	var h: Dictionary = Heroes.get_by_id(hero_id)
	run = {"hero": hero_id, "hp": h.hp, "max_hp": h.hp, "deck": h.deck.duplicate(), "stage": 0, "rewards": []}
	state = "battle"

func hero() -> Dictionary:
	return Heroes.get_by_id(run.hero) if run else {}

func enemy() -> Dictionary:
	return Enemies.all()[run.stage] if run else {}

## Параметры боя для RoundFSM: личные колоды и игроки с особенностями.
func battle_opts() -> Dictionary:
	var h := hero()
	var e := enemy()
	var cards_a: Array = run.deck.map(func(id): return CardsDB.get_by_id(id))
	var cards_b: Array = e.deck.map(func(id): return CardsDB.get_by_id(id))
	return {
		"decks": [Deck.new(cards_a, rng), Deck.new(cards_b, rng)],
		"player_a": {"name": h.name, "hp": run.hp, "max_hp": run.max_hp, "traits": h.traits.duplicate(true)},
		"player_b": {"name": e.name, "hp": e.hp, "max_hp": e.hp, "traits": e.traits.duplicate(true)},
		"rng": rng,
		"fatigue_from": FATIGUE_FROM,
	}

## Итог боя. won — победил герой; hero_hp — его HP после боя.
## Ничья (оба пали) считается поражением.
func finish_battle(won: bool, hero_hp: int) -> void:
	assert(state == "battle")
	if not won:
		fallen.append(run.hero)
		run = null
		state = "lost" if alive_heroes().is_empty() else "select"
		return
	run.stage += 1
	if run.stage >= Enemies.count():
		campaigns_won += 1
		state = "won"
		return
	run.hp = mini(run.max_hp, maxi(1, hero_hp) + int(ceil(run.max_hp * HEAL_PART)))
	run.rewards = roll_rewards()
	state = "reward"

## 3 разные карты: 2 из стихий героя и 1 из остальных.
func roll_rewards() -> Array:
	var h := hero()
	var own := []
	var other := []
	for c in CardsDB.all_cards():
		(own if h.elements.has(c.element) else other).append(c.id)
	if other.is_empty():   # герой всех стихий (Шулер) — любые
		other = own.duplicate()
	var out := []
	for k in REWARD_CHOICES:
		var pool: Array = own if k < REWARD_CHOICES - 1 else other
		pool = pool.filter(func(id): return not out.has(id))
		if pool.is_empty():
			pool = CardsDB.all_cards().map(func(c): return c.id).filter(func(id): return not out.has(id))
		out.append(pool[rng.call(1, pool.size()) - 1])
	return out

## Выбор награды: индекс карты или -1 (пропустить).
func choose_reward(index: int) -> void:
	assert(state == "reward")
	if index >= 0 and index < run.rewards.size():
		run.deck.append(run.rewards[index])
	run.rewards = []
	state = "battle"

## После «won» / «lost»: новая кампания со всеми героями.
func new_campaign() -> void:
	fallen.clear()
	run = null
	state = "select"

func to_dict() -> Dictionary:
	return {"version": 1, "state": state, "fallen": fallen.duplicate(), "run": run.duplicate(true) if run else null,
		"campaigns_won": campaigns_won}

func from_dict(d: Dictionary) -> void:
	if d.get("version", 0) != 1:
		return
	state = d.get("state", "select")
	fallen = Array(d.get("fallen", []))
	run = d.get("run", null)
	campaigns_won = int(d.get("campaigns_won", 0))
	if run:
		run.stage = int(run.stage)
		run.hp = int(run.hp)
		run.max_hp = int(run.max_hp)
	# бой не сохраняется: прерванный бой начинается заново
