## Колода Spelljack: копии карт, тасовка Fisher-Yates, сброс, пересдача.
## Чистая логика, без узлов сцены. rng — Callable(min: int, max: int) -> int.
extends RefCounted

var _cards: Array = []      ## верх колоды — конец массива
var _discard: Array = []
var _rng: Callable
static var _next_uid := 1

## Копия карты-шаблона: эффекты меняют MT карт на столе и прочность щитов,
## база не должна портиться. base_mt / base_def возвращаются при сбросе.
static func instance(card: Dictionary) -> Dictionary:
	var copy := card.duplicate(true)
	copy.uid = _next_uid   # уникальный номер экземпляра (ключ для сцены)
	_next_uid += 1
	copy.base_mt = card.mt
	copy.base_def = card.def
	return copy

## Fisher-Yates in-place. rng(1, i) -> индекс 1..i (как в Lua-версии).
static func shuffle(arr: Array, rng: Callable) -> Array:
	for i in range(arr.size(), 1, -1):
		var j: int = rng.call(1, i)
		var tmp = arr[i - 1]
		arr[i - 1] = arr[j - 1]
		arr[j - 1] = tmp
	return arr

static func default_rng() -> Callable:
	var gen := RandomNumberGenerator.new()
	gen.randomize()
	return func(lo: int, hi: int) -> int: return gen.randi_range(lo, hi)

func _init(card_list: Array, rng: Callable = Callable()) -> void:
	_rng = rng if rng.is_valid() else default_rng()
	for card in card_list:
		_cards.append(instance(card))
	shuffle(_cards, _rng)

func size() -> int:
	return _cards.size()

func is_empty() -> bool:
	return _cards.is_empty()

## Снимает верхнюю карту; null, если колода пуста. Сброс сам не подмешивается.
func draw():
	return _cards.pop_back() if not _cards.is_empty() else null

func _put_to_discard(card: Dictionary) -> void:
	if card.has("base_mt"):
		card.mt = card.base_mt   # снимаем временные эффекты (Ожог маны)
	if card.has("base_def"):
		card.def = card.base_def # щит возвращается в колоду целым
	card.erase("fresh")
	card.erase("hidden")
	_discard.append(card)

## Вернуть карту в колоду на случайное место (Шулер).
func put_back(card: Dictionary) -> void:
	_cards.insert(_rng.call(1, _cards.size() + 1) - 1, card)

## Кладёт в сброс одну карту (Dictionary) или массив карт.
func discard(card_or_cards) -> void:
	if card_or_cards == null:
		return
	if card_or_cards is Dictionary:
		_put_to_discard(card_or_cards)
	else:
		for card in card_or_cards:
			_put_to_discard(card)

## Замешивает сброс обратно в колоду. Возвращает число вернувшихся карт.
func reshuffle_discard() -> int:
	var count := _discard.size()
	_cards.append_array(_discard)
	_discard.clear()
	shuffle(_cards, _rng)
	return count

func discard_size() -> int:
	return _discard.size()

## Копия списка карт колоды (для оценки риска ИИ).
func remaining() -> Array:
	return _cards.duplicate()
