## Враги кампании Spelljack: 10 боёв с растущей сложностью. Чистые данные.
## У врага своя колода (id карт из cards_db.gd, повторы можно), HP и
## особенность (traits — ключи в round_fsm.gd, TRAIT_KEYS).
extends RefCounted

static func all() -> Array:
	return [
		{"id": "goblin", "name": "Гоблин-картёжник", "model": "goblin", "color": Color(0.45, 0.7, 0.25), "hp": 16,
			"deck": ["f01", "w01", "e01", "a01", "l01", "d01", "a11", "d11", "w11", "f11"],
			"traits": {"stand_at": 15},
			"trait_text": "Осторожный: всегда останавливается на 15 MT."},
		{"id": "slime", "name": "Слизень", "model": "slime", "color": Color(0.3, 0.8, 0.6), "hp": 12,
			"deck": ["w01", "w01", "e01", "a01", "d01", "f01", "w11", "e11", "w22", "l11"],
			"traits": {"round_shield": {"name": "Слизь", "element": "water", "def": 4, "max": 1}},
			"trait_text": "Если щитов нет — обрастает щитом «Слизь» (прочность 4)."},
		{"id": "skeleton", "name": "Скелет-лучник", "model": "skeleton", "color": Color(0.85, 0.83, 0.75), "hp": 12,
			"deck": ["d01", "a01", "l11", "f01", "l01", "w01", "d11", "a11", "d21", "w11"],
			"traits": {"pierce_bonus": 2},
			"trait_text": "Меткость: 2 урона его атаки всегда идут мимо щитов и брони."},
		{"id": "fire_elemental", "name": "Огненный элементаль", "model": "fire_elemental", "color": Color(1.0, 0.45, 0.1), "hp": 20,
			"deck": ["f01", "f02", "f02", "f03", "w01", "a01", "f11", "e11", "f21", "f22", "l11"],
			"traits": {"resonance_always": {"fire": 1}},
			"trait_text": "Пламя: резонанс Огня (+2 ATK) включён всегда."},
		{"id": "ice_witch", "name": "Ледяная ведьма", "model": "ice_witch", "color": Color(0.6, 0.85, 1.0), "hp": 15,
			"deck": ["w01", "w02", "w03", "a01", "a02", "d01", "w11", "w12", "a11", "w21", "w22", "d21"],
			"traits": {"enemy_mt_tax": 2},
			"trait_text": "Стужа: каждый раунд ваш MT +2."},
		{"id": "golem", "name": "Каменный голем", "model": "golem", "color": Color(0.55, 0.5, 0.45), "hp": 32,
			"deck": ["e01", "e02", "e03", "l01", "w01", "f01", "e11", "e12", "l11", "e21", "e22", "w11"],
			"traits": {"round_armor": 4, "stand_at": 16},
			"trait_text": "Каменная кожа: 4 брони каждый раунд. Медлителен — стоит с 16 MT."},
		{"id": "vampire", "name": "Вампир", "model": "vampire", "color": Color(0.7, 0.1, 0.2), "hp": 28,
			"deck": ["d01", "d02", "d03", "l02", "f02", "a02", "d11", "d12", "l11", "d21", "d22", "w21"],
			"traits": {"lifesteal": 0.5},
			"trait_text": "Жажда: лечится на половину урона, нанесённого в ваше HP."},
		{"id": "illusionist", "name": "Иллюзионист", "model": "illusionist", "color": Color(0.75, 0.4, 0.95), "hp": 34,
			"deck": ["a02", "a03", "l02", "l03", "d02", "w02", "a12", "l12", "w11", "a21", "a22", "l22", "d21"],
			"traits": {"hide_card": true},
			"trait_text": "Морок: ваша первая карта раунда лежит рубашкой — её MT не видно до боя."},
		{"id": "dragon", "name": "Дракон", "model": "dragon", "color": Color(0.85, 0.25, 0.1), "hp": 30,
			"deck": ["f02", "f03", "f03", "e02", "e03", "a03", "f12", "e12", "f11", "f21", "f22", "e21", "w21"],
			"traits": {"mt_limit": 24},
			"trait_text": "Древняя мощь: его лимит MT — 24."},
		{"id": "dark_lord", "name": "Повелитель Тьмы", "model": "dark_lord", "color": Color(0.4, 0.15, 0.55), "hp": 42,
			"deck": ["d02", "d03", "d03", "l03", "f03", "w03", "e03", "d12", "l12", "w12", "d21", "d22", "l22", "a21"],
			"traits": {"enemy_mt_limit": 19, "phase2": {"atk": 4, "text": "Ярость Повелителя: +4 ATK"}},
			"trait_text": "Гнёт: ваш лимит MT — 19. При HP ≤ 50% впадает в ярость: +4 ATK."},
	]

static func count() -> int:
	return all().size()
