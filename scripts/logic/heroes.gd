## Герои кампании Spelljack. Чистые данные.
##
## Герой = стартовая колода (обычно 2 стихии по 7 карт) + особенность
## (traits — ключи описаны в round_fsm.gd, TRAIT_KEYS) + модель-заглушка.
## Колода растёт по ходу забега: после каждой победы — 1 карта из 3 на выбор.
extends RefCounted

const CardsDB := preload("res://scripts/logic/cards_db.gd")

## Все 7 карт стихии: 3 атаки, 2 щита, 2 заклинания.
static func element_set(element: String) -> Array:
	var p: String = element.substr(0, 1)
	var out := []
	for n in ["01", "02", "03", "11", "12", "21", "22"]:
		out.append(p + n)
	return out

static func all() -> Array:
	return [
		{
			"id": "knight", "name": "Рыцарь Света", "model": "knight",
			"color": Color(0.95, 0.82, 0.35), "hp": 40, "elements": ["light", "earth"],
			"deck": element_set("light") + element_set("earth"),
			"traits": {"shield_bonus_def": 2, "stand_armor": {"min_mt": 18, "armor": 3}},
			"trait_name": "Несокрушимый",
			"trait_text": "Щиты входят в игру с +2 прочности. STAND с MT 18+ даёт +3 брони.",
			"style": "Оборона: копит щиты и переживает любой размен.",
		},
		{
			"id": "pyro", "name": "Пиромант", "model": "pyro",
			"color": Color(0.95, 0.4, 0.15), "hp": 40, "elements": ["fire", "air"],
			"deck": element_set("fire") + element_set("air"),
			"traits": {"element_atk": {"fire": 2, "air": 1}, "bust_half_attack": true},
			"trait_name": "Неудержимое пламя",
			"trait_text": "Атаки Огня +2 ATK, Воздуха +1 ATK. При переборе всё равно бьёт половиной ATK.",
			"style": "Нападение: рискует и давит уроном.",
		},
		{
			"id": "witch", "name": "Морская ведьма", "model": "witch",
			"color": Color(0.2, 0.65, 0.75), "hp": 40, "elements": ["water", "dark"],
			"deck": element_set("water") + element_set("dark"),
			"traits": {"mt_limit": 22},
			"trait_name": "Глубина",
			"trait_text": "Лимит MT 22 вместо 21.",
			"style": "Игра у самого лимита: чаще добирает и реже перебирает.",
		},
		{
			"id": "cheat", "name": "Шулер", "model": "cheat",
			"color": Color(0.6, 0.35, 0.8), "hp": 40, "elements": ["fire", "air", "dark"],
			"deck": ["f01", "f02", "f03", "f11", "f22", "a01", "a02", "a03", "a11", "a22", "d01", "d02", "d03", "d11", "d21"],
			"traits": {"cheat": 2, "blackjack_atk": 8},
			"trait_name": "Карта в рукаве",
			"trait_text": "Дважды за раунд карта, после которой был бы перебор, незаметно возвращается в колоду. Ровно 21 — +8 ATK.",
			"style": "Риск без наказания: смело берёт карты до ровно 21. Три стихии — грязные приёмы.",
		},
		{
			"id": "assassin", "name": "Ассасин", "model": "assassin",
			"color": Color(0.35, 0.35, 0.45), "hp": 36, "elements": ["dark", "air"],
			"deck": element_set("dark") + element_set("air"),
			"traits": {"pierce_per_attack": 1, "element_atk": {"dark": 1, "air": 1}},
			"trait_name": "Удар в спину",
			"trait_text": "Каждая атака +1 ATK и +1 урона мимо щитов. Всего 36 HP (у остальных 40).",
			"style": "Хрупкий убийца: щиты врага ему почти не помеха.",
		},
		{
			"id": "druid", "name": "Друид", "model": "druid",
			"color": Color(0.35, 0.75, 0.3), "hp": 40, "elements": ["earth", "water"],
			"deck": element_set("earth") + element_set("water"),
			"traits": {"regen": 2, "resonance_min": {"earth": 1}},
			"trait_name": "Сила природы",
			"trait_text": "После каждого раунда боя +2 HP. Резонанс Земли — уже с 1 карты.",
			"style": "Выносливость: лечится каждый раунд, броня Земли с первой карты.",
		},
	]

static func get_by_id(id: String) -> Dictionary:
	for h in all():
		if h.id == id:
			return h
	return {}
