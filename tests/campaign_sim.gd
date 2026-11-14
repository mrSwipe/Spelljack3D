## Симуляция забегов ИИ за каждого героя — проверка баланса кампании.
## godot --headless --path . -s res://tests/campaign_sim.gd -- [забегов=200] [seed=1]
## Печатает: для каждого героя — долю пройденных кампаний, средний этап гибели
## и на каком враге герои гибнут чаще всего.
extends SceneTree

const RoundFSM := preload("res://scripts/logic/round_fsm.gd")
const BotAI := preload("res://scripts/logic/bot_ai.gd")
const Campaign := preload("res://scripts/logic/campaign.gd")
const Heroes := preload("res://scripts/logic/heroes.gd")
const Enemies := preload("res://scripts/logic/enemies.gd")

static func make_rng(seed_value: int) -> Callable:
	var s := [seed_value]
	return func(lo: int, hi: int) -> int:
		s[0] = (s[0] * 16807) % 2147483647
		return lo + s[0] % (hi - lo + 1)

## Один бой ИИ×ИИ. Возвращает [герой победил?, HP героя, раундов].
static func play_battle(opts: Dictionary, rng: Callable) -> Array:
	var fsm = RoundFSM.new(opts)
	var guard := 0
	while fsm.phase != "game_over" and guard < 2000:
		guard += 1
		if fsm.phase == "duel":
			var d := BotAI.decide(BotAI.context(fsm, fsm.whose_turn(), rng))
			if d.action == "hit":
				fsm.hit()
			else:
				fsm.stand()
		else:
			fsm.update()
	var won: bool = fsm.winner == fsm.players[0].name
	return [won, fsm.players[0].hp, fsm.round_number]

## Таблица: доля побед героя (полное HP, стартовая колода) над каждым врагом.
func _matrix(n: int, rng: Callable) -> void:
	var header := "%-16s" % ""
	for e in Enemies.all():
		header += "%6s" % e.id.substr(0, 5)
	print(header + "   ср. раундов")
	for h in Heroes.all():
		var line := "%-16s" % h.name
		var rounds := 0
		for stage in Enemies.count():
			var w := 0
			for k in n:
				var c = Campaign.new(rng)
				c.start_run(h.id)
				c.run.stage = stage
				var res := play_battle(c.battle_opts(), rng)
				rounds += res[2]
				if res[0]:
					w += 1
			line += "%6d" % (100 * w / n)
		print(line + "   %.1f" % (float(rounds) / (n * Enemies.count())))

func _init() -> void:
	var args := OS.get_cmdline_user_args()
	var nums := Array(args).filter(func(a): return a.is_valid_int())
	var runs := int(nums[0]) if nums.size() > 0 else 200
	var seed_value := int(nums[1]) if nums.size() > 1 else 1
	var rng := make_rng(seed_value)
	if args.has("matrix"):
		_matrix(runs, rng)
		quit()
		return
	var n_enemies := Enemies.count()
	var total_deaths := []
	total_deaths.resize(n_enemies)
	total_deaths.fill(0)
	print("Забегов на героя: %d" % runs)
	for h in Heroes.all():
		var wins := 0
		var deaths := []
		deaths.resize(n_enemies)
		deaths.fill(0)
		var stage_sum := 0
		for r in runs:
			var c = Campaign.new(rng)
			c.start_run(h.id)
			while c.state == "battle" or c.state == "reward":
				if c.state == "reward":
					c.choose_reward(0)
					continue
				var stage: int = c.run.stage
				var res := play_battle(c.battle_opts(), rng)
				if not res[0]:
					deaths[stage] += 1
					total_deaths[stage] += 1
					stage_sum += stage
				c.finish_battle(res[0], res[1])
			if c.state == "won":
				wins += 1
				stage_sum += n_enemies
		print("%-16s победы %5.1f%%  средний этап %4.1f  гибель по врагам: %s" % [h.name, 100.0 * wins / runs, float(stage_sum) / runs, str(deaths)])
	var names := Enemies.all().map(func(e): return e.name)
	print("Всего гибелей по врагам:")
	for i in n_enemies:
		print("  %2d. %-20s %d" % [i + 1, names[i], total_deaths[i]])
	quit()
