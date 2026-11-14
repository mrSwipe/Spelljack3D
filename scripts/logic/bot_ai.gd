## Решения виртуального противника Spelljack. Чистая логика.
## Правила для ИИ те же, что для игрока: только HIT или STAND
## (заклинания срабатывают сами при взятии). Паузу хода вносит сцена.
extends RefCounted

const MT_LIMIT := 21
const DECISION_DELAY := 0.6   ## рекомендованная пауза хода, сек

## Вероятность перебора при следующем HIT: доля карт колоды, после которых
## MT стола превысит 21. Щит при полном ряде MT не добавляет.
static func bust_probability(current_mt: int, remaining: Array, shields_full: bool, limit: int = MT_LIMIT) -> float:
	if remaining.is_empty():
		return 0.5
	var bust := 0
	for card in remaining:
		var add: int = card.mt
		if card.kind == "defense" and shields_full:
			add = 0
		if current_mt + add > limit:
			bust += 1
	return float(bust) / remaining.size()

## Сколько урона дойдёт до HP защитника, если бой будет сейчас.
static func damage_to_hp(attacker: Dictionary, defender: Dictionary) -> int:
	var dmg: int = attacker.atk
	var pierce := mini(attacker.get("pierce", 0), dmg)
	var rest := maxi(0, dmg - pierce - defender.get("armor", 0) - defender.get("shields", 0))
	return pierce + rest

## Решение: { action: "hit" | "stand", reason }.
## ctx: { my, enemy (RoundFSM.table_stats), remaining, shields_full, rng? }
static func decide(ctx: Dictionary) -> Dictionary:
	var my: Dictionary = ctx.my
	var enemy: Dictionary = ctx.enemy
	var rng: Callable = ctx.get("rng", Callable())
	var limit: int = my.get("limit", MT_LIMIT)
	var pbust := bust_probability(my.mt, ctx.remaining, ctx.shields_full, limit)
	var to_enemy := damage_to_hp(my, enemy)
	var to_me := damage_to_hp(enemy, my)
	var stand_at: int = ctx.get("stand_at", 0)
	if stand_at > 0 and my.mt >= stand_at:
		return {"action": "stand", "reason": "MT %d: всегда стоит с %d" % [my.mt, stand_at]}
	if my.mt >= limit - 2:
		return {"action": "stand", "reason": "MT %d в зоне %d–%d" % [my.mt, limit - 2, limit]}
	if my.mt <= limit - 8:
		return {"action": "hit", "reason": "MT %d <= %d, P(bust)=%.2f" % [my.mt, limit - 8, pbust]}
	# 14–18: проигрываем размен (или нечем бить) — рискуем при умеренном риске
	if to_me > to_enemy or my.atk == 0:
		if pbust < 0.5:
			return {"action": "hit", "reason": "проигрываем размен %d:%d, P(bust)=%.2f" % [to_enemy, to_me, pbust]}
		return {"action": "stand", "reason": "P(bust)=%.2f слишком высока" % pbust}
	# выигрываем размен — добираем только при низком риске
	# бросок делается только при заметном риске (как в Lua-версии: rng вызывается
	# лишь тогда, иначе последовательность rng расходится)
	if pbust < 0.3 or _roll(rng) > my.mt * 5:
		return {"action": "hit", "reason": "выигрываем %d:%d, P(bust)=%.2f" % [to_enemy, to_me, pbust]}
	return {"action": "stand", "reason": "MT %d достаточно, P(bust)=%.2f" % [my.mt, pbust]}

static func _roll(rng: Callable) -> int:
	return rng.call(1, 100) if rng.is_valid() else randi_range(1, 100)

## Снимок состояния автомата для ИИ игрока index.
static func context(fsm, index: int, rng: Callable = Callable()) -> Dictionary:
	var enemy: int = 1 - index
	return {
		"my": fsm.table_stats(index),
		"enemy": fsm.table_stats(enemy),
		"remaining": fsm.deck_of(index).remaining(),
		"shields_full": fsm.players[index].shields.size() >= fsm.SHIELD_LIMIT,
		"stand_at": fsm.trait_of(index, "stand_at", 0),
		"rng": rng,
	}
