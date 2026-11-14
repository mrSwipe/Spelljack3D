## База карт Spelljack (правила v3: стихии, атака / щиты / заклинания).
##
## Карта — Dictionary: { id, name, element, kind, type, mt, atk, def, effect?, value? }
##   element — fire / water / earth / air / light / dark
##   kind    — "attack"  (бьёт в бою, уходит в сброс после раунда),
##             "defense" (щит: def — прочность, остаётся между раундами),
##             "spell"   (эффект срабатывает сразу при взятии)
##   mt      — вес в сумме стола (лимит 21); у щита MT считается только
##             в раунде, когда его взяли
##   type    — "unit" | "spell"
##
## Чистые данные, без узлов сцены. Карты из all_cards() — шаблоны:
## в колоду попадают их копии (Deck.instance).
extends RefCounted

## Круг преимуществ: стихия бьёт стихию щита соперника.
## Вода > Огонь > Воздух > Земля > Вода; Свет и Тьма сильны друг против друга.
const ELEMENTS := {
	"fire":  {"name": "Огонь",  "beats": "air"},
	"water": {"name": "Вода",   "beats": "fire"},
	"earth": {"name": "Земля",  "beats": "water"},
	"air":   {"name": "Воздух", "beats": "earth"},
	"light": {"name": "Свет",   "beats": "dark"},
	"dark":  {"name": "Тьма",   "beats": "light"},
}
const ELEMENT_ORDER := ["fire", "water", "earth", "air", "light", "dark"]

## Резонанс: 2+ карты одной стихии у игрока в игре (стол + щиты) дают бонус;
## при 3+ — удвоенный. Реализация — RoundFSM.resonance().
const RESONANCE := {
	"fire":  {"value": 2, "text": "+%d ATK"},
	"water": {"value": 2, "text": "−%d MT себе"},
	"earth": {"value": 3, "text": "+%d брони"},
	"air":   {"value": 2, "text": "%d урона мимо щитов"},
	"light": {"value": 2, "text": "+%d HP после боя"},
	"dark":  {"value": 2, "text": "сопернику +%d MT"},
}
const RESONANCE_MIN := 2     ## карт стихии для резонанса
const RESONANCE_DOUBLE := 3  ## карт стихии для двойного бонуса
const ADVANTAGE_BONUS := 2   ## +ATK атаке, чья стихия бьёт стихию переднего щита соперника

## Эффекты заклинаний (реализация — spells.gd)
const EFFECTS := [
	"pierce_damage", "overcharge", "mt_down", "purge", "armor", "repair",
	"break_shields", "mt_up", "heal", "true_21", "mana_burn", "drain",
]

static func _attack(id: String, name: String, element: String, mt: int, atk: int) -> Dictionary:
	return {"id": id, "name": name, "element": element, "kind": "attack", "type": "unit",
		"mt": mt, "atk": atk, "def": 0}

static func _defense(id: String, name: String, element: String, mt: int, def: int) -> Dictionary:
	return {"id": id, "name": name, "element": element, "kind": "defense", "type": "unit",
		"mt": mt, "atk": 0, "def": def}

static func _spell(id: String, name: String, element: String, mt: int, effect: String, value: int = 0) -> Dictionary:
	return {"id": id, "name": name, "element": element, "kind": "spell", "type": "spell",
		"mt": mt, "atk": 0, "def": 0, "effect": effect, "value": value}

## Атака (18): 3 на стихию. Бьют в бою, после раунда — в сброс.
static func attack_cards() -> Array:
	return [
		_attack("f01", "Искорка",       "fire",  2, 3),
		_attack("f02", "Поджигатель",   "fire",  5, 7),
		_attack("f03", "Дух огня",      "fire",  8, 11),
		_attack("w01", "Пловец",        "water", 3, 3),
		_attack("w02", "Наяда",         "water", 6, 7),
		_attack("w03", "Левиафан",      "water", 9, 11),
		_attack("e01", "Камнемёт",      "earth", 4, 4),
		_attack("e02", "Голем-воин",    "earth", 7, 8),
		_attack("e03", "Титан",         "earth", 10, 12),
		_attack("a01", "Сокол",         "air",   3, 4),
		_attack("a02", "Гарпия",        "air",   5, 6),
		_attack("a03", "Грифон",        "air",   8, 10),
		_attack("l01", "Послушник",     "light", 2, 2),
		_attack("l02", "Паладин",       "light", 6, 7),
		_attack("l03", "Архангел",      "light", 9, 11),
		_attack("d01", "Тень",          "dark",  3, 4),
		_attack("d02", "Вампир",        "dark",  6, 8),
		_attack("d03", "Рыцарь смерти", "dark",  10, 13),
	]

## Щиты (12): 2 на стихию. def — прочность, щит держится между раундами.
static func defense_cards() -> Array:
	return [
		_defense("f11", "Огненная стена",  "fire",  4, 6),
		_defense("f12", "Лавовый страж",   "fire",  7, 10),
		_defense("w11", "Ледяной щит",     "water", 3, 5),
		_defense("w12", "Коралловый риф",  "water", 6, 9),
		_defense("e11", "Щитоносец",       "earth", 5, 8),
		_defense("e12", "Каменный голем",  "earth", 9, 14),
		_defense("a11", "Ветряной барьер", "air",   2, 3),
		_defense("a12", "Облачный страж",  "air",   6, 8),
		_defense("l11", "Хранитель",       "light", 4, 6),
		_defense("l12", "Страж света",     "light", 8, 12),
		_defense("d11", "Костяной вал",    "dark",  3, 4),
		_defense("d12", "Склеп",           "dark",  7, 10),
	]

## Заклинания (12): 2 на стихию. Срабатывают сразу при взятии.
static func spell_cards() -> Array:
	return [
		_spell("f21", "Огненная стрела", "fire",  3, "pierce_damage", 3),
		_spell("f22", "Перегрузка",      "fire",  2, "overcharge", 5),
		_spell("w21", "Лёгкость",        "water", 2, "mt_down", 4),
		_spell("w22", "Очищение",        "water", 1, "purge"),
		_spell("e21", "Железная кожа",   "earth", 2, "armor", 4),
		_spell("e22", "Укрепление",      "earth", 2, "repair", 3),
		_spell("a21", "Вихрь",           "air",   2, "break_shields", 5),
		_spell("a22", "Давление",        "air",   2, "mt_up", 3),
		_spell("l21", "Целебный свет",   "light", 3, "heal", 4),
		_spell("l22", "Ровно 21",        "light", 1, "true_21"),
		_spell("d21", "Ожог маны",       "dark",  1, "mana_burn", 2),
		_spell("d22", "Похищение жизни", "dark",  4, "drain", 2),
	]

## Весь набор (42 карты) — из него собирается колода.
static func all_cards() -> Array:
	return attack_cards() + defense_cards() + spell_cards()

## Шаблон карты по id (новая копия) или пустой словарь.
static func get_by_id(id: String) -> Dictionary:
	for card in all_cards():
		if card.id == id:
			return card
	return {}

static func element_name(element: String) -> String:
	return ELEMENTS[element].name
