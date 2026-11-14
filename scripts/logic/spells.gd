## Эффекты заклинаний Spelljack. Чистая логика, без узлов сцены.
##
## Заклинание срабатывает сразу, когда его взяли из колоды (раздача или HIT):
## карта уже лежит на столе взявшего (её MT входит в сумму), затем
## применяется эффект. Если условие не выполнено — эффект не срабатывает
## (result.fizzle = true).
##
## ctx = { fsm, player, enemy, card, rng }; результат — ctx.result =
## { text, damage?, heal?, fizzle?, broken? }
extends RefCounted

const MT_LIMIT := 21

static func describe(card: Dictionary) -> String:
	var v: int = card.get("value", 0)
	match card.get("effect", ""):
		"pierce_damage": return "%d урона\nмимо щитов" % v
		"overcharge": return "+%d ATK,\nно себе +2 MT" % v
		"mt_down": return "Своему столу\n−%d MT" % v
		"purge": return "Убрать свою\nсамую тяжёлую"
		"armor": return "+%d брони\nна раунд" % v
		"repair": return "Своим щитам\n+%d прочности" % v
		"break_shields": return "Щиту соперника\n−%d прочности" % v
		"mt_up": return "Сопернику\n+%d MT" % v
		"heal": return "Лечение\n+%d HP" % v
		"true_21": return "MT стола = 21,\nATK ×2"
		"mana_burn": return "Карте соперника\n+%d MT" % v
		"drain": return "%d урона, себе\n+%d HP" % [v, v]
	return "Нет эффекта"

## Индекс именно этого объекта в массиве (== у словарей сравнивает содержимое).
static func index_of_same(arr: Array, item) -> int:
	for i in arr.size():
		if is_same(arr[i], item):
			return i
	return -1

static func _result(ctx: Dictionary, text: String, extra: Dictionary = {}) -> void:
	extra.text = "%s: %s" % [ctx.card.name, text]
	ctx.result = extra

## Применить эффект (карта уже на столе кастера).
static func apply(ctx: Dictionary) -> void:
	var fsm = ctx.fsm
	var card: Dictionary = ctx.card
	var me: Dictionary = fsm.players[ctx.player]
	var enemy: Dictionary = fsm.players[ctx.enemy]
	var v: int = card.get("value", 0)
	match card.get("effect", ""):
		"pierce_damage":
			enemy.hp -= v
			_result(ctx, "%d урона сопернику" % v, {"damage": v})
		"overcharge":
			me.mods.atk += v
			me.mods.mt += 2
			_result(ctx, "+%d ATK, +2 MT" % v)
		"mt_down":
			me.mods.mt -= v
			_result(ctx, "−%d MT" % v)
		"purge":
			var best = null
			for c in me.table:
				if not is_same(c, card) and (best == null or c.mt > best.mt):
					best = c
			if best == null:
				_result(ctx, "убирать нечего", {"fizzle": true})
				return
			me.table.remove_at(index_of_same(me.table, best))
			fsm.discard_card(best)
			_result(ctx, "«%s» в сброс, −%d MT" % [best.name, best.get("base_mt", best.mt)])
		"armor":
			me.mods.armor += v
			_result(ctx, "+%d брони" % v)
		"repair":
			if me.shields.is_empty():
				_result(ctx, "нет щитов", {"fizzle": true})
				return
			for s in me.shields:
				s.def += v   # можно и сверх исходной
			_result(ctx, "щитам +%d прочности" % (v * me.shields.size()))
		"break_shields":
			if enemy.shields.is_empty():
				_result(ctx, "у соперника нет щитов", {"fizzle": true})
				return
			var front: Dictionary = enemy.shields[0]
			front.def -= v
			if front.def <= 0:
				enemy.shields.remove_at(0)
				fsm.discard_card(front)
				_result(ctx, "«%s» разрушен" % front.name, {"broken": front})
			else:
				_result(ctx, "«%s» −%d прочности" % [front.name, v])
		"mt_up":
			enemy.mods.mt += v
			_result(ctx, "соперник +%d MT" % v)
		"heal":
			var before: int = me.hp
			me.hp = mini(me.max_hp, me.hp + v)
			var healed: int = me.hp - before
			if healed == 0:
				_result(ctx, "HP уже полное", {"fizzle": true})
			else:
				_result(ctx, "+%d HP" % healed, {"heal": healed})
		"true_21":
			var st: Dictionary = fsm.table_stats(ctx.player)
			var limit: int = fsm.mt_limit(ctx.player)
			if st.mt > limit:
				_result(ctx, "не сработало: уже перебор (%d MT)" % st.mt, {"fizzle": true})
				return
			me.mods.mt += limit - st.mt
			me.mods.atk += st.atk
			_result(ctx, "ровно %d, ATK ×2 (+%d)" % [limit, st.atk])
		"mana_burn":
			if enemy.table.is_empty():
				_result(ctx, "у соперника нет карт на столе", {"fizzle": true})
				return
			var victim: Dictionary = enemy.table[ctx.rng.call(1, enemy.table.size()) - 1]
			victim.mt += v   # исходный MT вернётся в сбросе
			_result(ctx, "«%s» +%d MT" % [victim.name, v])
		"drain":
			enemy.hp -= v
			var before2: int = me.hp
			me.hp = mini(me.max_hp, me.hp + v)
			_result(ctx, "%d урона, +%d HP" % [v, me.hp - before2], {"damage": v, "heal": me.hp - before2})
		_:
			ctx.result = {"text": "%s: нет эффекта" % card.name, "fizzle": true}
