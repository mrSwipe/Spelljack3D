## Математика боя Spelljack. Чистые статические функции, без состояния.
extends RefCounted

const MT_LIMIT := 21

## Распределение входящего урона по защите игрока. Ничего не меняет —
## возвращает план, который применяет автомат раунда.
## pierce — часть урона мимо брони и щитов; armor — броня на раунд;
## shields — массив щитов { def }, первым принимает удар передний.
## Результат: { to_hp, armor_absorbed, shield_total, hits: [{index, amount, destroyed}] }
static func distribute_damage(damage: int, pierce: int, armor: int, shields: Array) -> Dictionary:
	var plan := {"to_hp": 0, "armor_absorbed": 0, "hits": [], "shield_total": 0}
	if damage <= 0:
		return plan
	pierce = mini(pierce, damage)
	var rest := damage - pierce
	plan.armor_absorbed = mini(rest, armor)
	rest -= plan.armor_absorbed
	for index in shields.size():
		if rest <= 0:
			break
		var shield: Dictionary = shields[index]
		var hit := mini(rest, int(shield.def))
		rest -= hit
		plan.shield_total += hit
		plan.hits.append({"index": index, "amount": hit, "destroyed": hit >= int(shield.def)})
	plan.to_hp = pierce + rest
	return plan

## Исход боя. side = { name, mt, atk, pierce, armor, shields, limit?, bust_half? }.
## Перебравший (mt > limit, по умолчанию 21) не наносит урона и теряет броню;
## щиты защищают всегда. bust_half — перебравший всё же бьёт половиной ATK.
## Результат: { reason: clash|bust|double_bust, winner, plans: {a, b}, busted: {a, b} },
## plans.a — урон, полученный стороной a.
static func resolve_combat(a: Dictionary, b: Dictionary) -> Dictionary:
	var a_bust: bool = a.mt > a.get("limit", MT_LIMIT)
	var b_bust: bool = b.mt > b.get("limit", MT_LIMIT)
	var plan_a := distribute_damage(_out_atk(b, b_bust), 0 if b_bust else b.pierce, 0 if a_bust else a.armor, a.shields)
	var plan_b := distribute_damage(_out_atk(a, a_bust), 0 if a_bust else a.pierce, 0 if b_bust else b.armor, b.shields)
	var reason := "clash"
	if a_bust and b_bust:
		reason = "double_bust"
	elif a_bust or b_bust:
		reason = "bust"
	var winner = null
	if plan_a.to_hp < plan_b.to_hp:
		winner = a.name
	elif plan_b.to_hp < plan_a.to_hp:
		winner = b.name
	return {"reason": reason, "winner": winner, "plans": {"a": plan_a, "b": plan_b},
		"busted": {"a": a_bust, "b": b_bust}}

## Сколько ATK сторона вносит в бой (перебравший — 0 или половину).
static func _out_atk(side: Dictionary, busted: bool) -> int:
	if not busted:
		return side.atk
	return side.atk / 2 if side.get("bust_half", false) else 0
