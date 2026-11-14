## Генератор CAMPAIGN.md — герои, враги, правила кампании и баланс по симуляции ИИ.
## Запуск из корня проекта (≈1 мин):
##   godot --headless --path . -s res://tools/gen_campaign_md.gd
## Данные берутся из heroes.gd / enemies.gd / campaign.gd — правьте их, а не .md.
extends SceneTree

const CardsDB := preload("res://scripts/logic/cards_db.gd")
const Heroes := preload("res://scripts/logic/heroes.gd")
const Enemies := preload("res://scripts/logic/enemies.gd")
const Campaign := preload("res://scripts/logic/campaign.gd")
const RoundFSM := preload("res://scripts/logic/round_fsm.gd")
const Sim := preload("res://tests/campaign_sim.gd")

const MATRIX_N := 200
const RUNS := 500
const SEED := 7

static func card_list(ids: Array) -> String:
	var parts := []
	for id in ids:
		var c := CardsDB.get_by_id(id)
		parts.append("%s (%s, %d MT)" % [c.name, id, c.mt])
	return ", ".join(parts)

static func kinds(ids: Array) -> String:
	var k := {"attack": 0, "defense": 0, "spell": 0}
	for id in ids:
		k[CardsDB.get_by_id(id).kind] += 1
	return "%d / %d / %d" % [k.attack, k.defense, k.spell]

func _initialize() -> void:
	var rng := Sim.make_rng(SEED)
	var md := []
	md.append("# Spelljack 3D — кампания: герои и враги\n")
	md.append("> **Файл генерируется** скриптом `tools/gen_campaign_md.gd` из `heroes.gd`, `enemies.gd`, `campaign.gd` — не правьте руками.")
	md.append("> Карты и базовые правила боя — в [CARDS.md](CARDS.md).\n")
	md.append("## Правила кампании\n")
	md.append("1. **Кампания** — 6 героев. Игрок выбирает живого героя и начинает **забег**: %d боёв подряд с врагами растущей сложности." % Enemies.count())
	md.append("2. **Колоды личные**: герой тянет только из своей колоды, враг — из своей. Сброс уходит в колоду владельца.")
	md.append("3. **HP героя переносится** между боями. После победы — лечение на %d%% максимума и выбор **1 карты из 3** в колоду (2 карты стихий героя + 1 чужой стихии; можно пропустить)." % int(Campaign.HEAL_PART * 100))
	md.append("4. **Поражение** (и ничья) — герой **выбывает до конца кампании**, забег начинается заново другим героем с первого врага.")
	md.append("5. Пали все — кампания проиграна; победа над %d-м врагом — кампания пройдена. В обоих случаях новая кампания — со всеми героями." % Enemies.count())
	md.append("6. **Усталость**: с %d-го раунда боя оба получают урон (1, 2, 3… за раунд), чтобы бой «щиты против щитов» не длился вечно." % Campaign.FATIGUE_FROM)
	md.append("7. Прогресс сохраняется после каждого боя (`user://campaign.json`); прерванный бой начинается заново.\n")

	md.append("## Герои (%d)\n" % Heroes.all().size())
	md.append("| Герой | Стихии | HP | Особенность | Колода: атаки / щиты / закл. |")
	md.append("|---|---|---|---|---|")
	for h in Heroes.all():
		var els: Array = h.elements.map(func(e): return CardsDB.element_name(e))
		md.append("| **%s** | %s | %d | **%s.** %s | %d карт: %s |" % [h.name, ", ".join(els), h.hp, h.trait_name, h.trait_text, h.deck.size(), kinds(h.deck)])
	md.append("")
	for h in Heroes.all():
		md.append("- **%s** — %s Колода: %s." % [h.name, h.style, card_list(h.deck)])
	md.append("")

	md.append("## Враги (%d)\n" % Enemies.count())
	md.append("| № | Враг | HP | Особенность | Колода: атаки / щиты / закл. |")
	md.append("|---|---|---|---|---|")
	var i := 0
	for e in Enemies.all():
		i += 1
		md.append("| %d | **%s** | %d | %s | %d карт: %s |" % [i, e.name, e.hp, e.trait_text, e.deck.size(), kinds(e.deck)])
	md.append("")
	for e in Enemies.all():
		md.append("- **%s**: %s." % [e.name, card_list(e.deck)])
	md.append("")

	md.append("## Особенности: ключи `traits`\n")
	md.append("Особенности героев и врагов — словарь `traits` (ключи читает `round_fsm.gd`). Можно комбинировать и переносить между героями и врагами:\n")
	md.append("`" + "`, `".join(RoundFSM.TRAIT_KEYS) + "` — описание каждого в шапке `round_fsm.gd`.\n")

	md.append("## Баланс: симуляция ИИ против ИИ\n")
	md.append("За героя играет тот же ИИ, что за врагов (он заметно слабее внимательного человека и не видит особенностей вроде «Морока»), поэтому цифры — относительный ориентир, а не прогноз для игрока. Seed %d.\n" % SEED)
	md.append("**Один бой с полным HP и стартовой колодой** — %% побед героя (%d боёв на пару):\n" % MATRIX_N)
	var head := "| Герой |"
	var sep := "|---|"
	for k in Enemies.count():
		head += " %d |" % (k + 1)
		sep += "---|"
	md.append(head + " Раундов в бою |")
	md.append(sep + "---|")
	for h in Heroes.all():
		var line := "| %s |" % h.name
		var rounds := 0
		for stage in Enemies.count():
			var w := 0
			for k in MATRIX_N:
				var c = Campaign.new(rng)
				c.start_run(h.id)
				c.run.stage = stage
				var res: Array = Sim.play_battle(c.battle_opts(), rng)
				rounds += res[2]
				if res[0]:
					w += 1
			line += " %d |" % (100 * w / MATRIX_N)
		md.append(line + " %.1f |" % (float(rounds) / (MATRIX_N * Enemies.count())))
	md.append("")
	md.append("**Полный забег** (HP переносится, награда — первая из трёх карт), %d забегов на героя:\n" % RUNS)
	md.append("| Герой | Прошёл кампанию | Средний этап | Чаще всего гибнет на |")
	md.append("|---|---|---|---|")
	var names: Array = Enemies.all().map(func(e): return e.name)
	for h in Heroes.all():
		var wins := 0
		var stage_sum := 0
		var deaths := []
		deaths.resize(Enemies.count())
		deaths.fill(0)
		for r in RUNS:
			var c = Campaign.new(rng)
			c.start_run(h.id)
			while c.state == "battle" or c.state == "reward":
				if c.state == "reward":
					c.choose_reward(0)
					continue
				var stage: int = c.run.stage
				var res: Array = Sim.play_battle(c.battle_opts(), rng)
				if not res[0]:
					deaths[stage] += 1
					stage_sum += stage
				c.finish_battle(res[0], res[1])
			if c.state == "won":
				wins += 1
				stage_sum += Enemies.count()
		var worst := deaths.find(deaths.max())
		md.append("| %s | %.1f%% | %.1f | %s (%d%% гибелей) |" % [h.name, 100.0 * wins / RUNS, float(stage_sum) / RUNS, names[worst], 100 * deaths[worst] / maxi(1, RUNS - wins)])
	md.append("")
	md.append("Как читать: «средний этап» — сколько врагов в среднем побеждено (10 — вся кампания). Первые бои должны выигрываться почти всегда, последние — примерно в половине случаев; сильно выпадающие герои и враги — кандидаты на правку.\n")
	md.append("Повторить: `godot --headless --path . -s res://tests/campaign_sim.gd -- 200 7 matrix` (таблица боёв) и `-- 500 7` (забеги).")

	var f := FileAccess.open("res://CAMPAIGN.md", FileAccess.WRITE)
	f.store_string("\n".join(md) + "\n")
	f.close()
	print("written CAMPAIGN.md")
	quit()
