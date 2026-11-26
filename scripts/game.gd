## Game: кампания, сохранение, переходы между экранами, флаги запуска.
## Один узел /root/Game на всю игру. Не автозагрузка: экраны получают его через
## Game.get_game(get_tree()) — первый вызов создаёт узел. Так скрипты компилируются
## и в редакторе, и при любом состоянии настроек проекта.
##
## Экраны: scenes/hero_select.tscn (выбор героя) и scenes/battle.tscn (бой и
## награда). Состояние кампании (campaign.gd) хранится здесь и сохраняется в
## user://campaign.json после каждого изменения; прерванный бой начинается заново.
## Главный экран — выбор героя; идущий забег продолжается оттуда кнопкой
## «Продолжить». Из боя можно выйти на главный экран (кнопка «Меню» / Esc).
##
## Флаги (Project Settings → spelljack/debug/* или аргументы после «--»):
##   --autoplay       ИИ играет за игрока: сам выбирает героя и награду
##   --seed=N         фиксированный seed (0 — от времени)
##   --gallery        бой не начинается: на столе все 42 карты
##   --hero=ID        сразу забег этим героем (кнопка выбора пропускается)
##   --stage=N        начать забег с врага N (1–10), для отладки
##   --fresh          не загружать сохранение (новая кампания)
##   --shots=2,6 --shot-dir=/путь   скриншоты в эти секунды, затем выход
extends Node

const Campaign := preload("res://scripts/logic/campaign.gd")

const SAVE_PATH := "user://campaign.json"
const SELECT_SCENE := "res://scenes/hero_select.tscn"
const BATTLE_SCENE := "res://scenes/battle.tscn"

var campaign
var args := {}
var autoplay := false
var gallery := false

const SELF_PATH := "res://scripts/game.gd"

var _ready_done := false
var _launch_skip := true   ## --hero / --autoplay: при запуске сразу в бой (один раз)

## Узел Game (создаётся при первом обращении и живёт между сценами).
static func get_game(tree: SceneTree) -> Node:
	var g := tree.root.get_node_or_null("Game")
	if g == null:
		g = load(SELF_PATH).new()
		g.name = "Game"
		g.setup()
		tree.root.add_child.call_deferred(g)
	return g

func _ready() -> void:
	setup()
	if args.has("shots"):
		_take_shots(str(args.shots).split(","), str(args.get("shot-dir", "user://")))

## Флаги, seed, загрузка сохранения. Повторный вызов ничего не делает.
func setup() -> void:
	if _ready_done:
		return
	_ready_done = true
	args = parse_args()
	var rng_seed: int = int(args.get("seed", ProjectSettings.get_setting("spelljack/debug/seed", 0)))
	if rng_seed != 0:
		seed(rng_seed)
	else:
		randomize()
	autoplay = args.has("autoplay") or ProjectSettings.get_setting("spelljack/debug/autoplay", false)
	gallery = args.has("gallery") or ProjectSettings.get_setting("spelljack/debug/gallery", false)
	# rng кампании — глобальный генератор (seed выше): партия повторяема
	campaign = Campaign.new(func(lo: int, hi: int) -> int: return randi_range(lo, hi))
	if not args.has("fresh") and not args.has("hero"):
		load_game()
	if args.has("hero"):
		campaign.new_campaign()
		campaign.start_run(str(args.hero))
		campaign.run.stage = clampi(int(args.get("stage", 1)) - 1, 0, 9)

## Идёт ли забег (бой или выбор награды).
func run_active() -> bool:
	return campaign.state == "battle" or campaign.state == "reward"

## Пропустить главный экран и сразу открыть бой: галерея, а при запуске —
## отладочные --hero или --autoplay с идущим забегом. Обычный игрок всегда
## попадает на главный экран и продолжает забег кнопкой.
func should_skip_select() -> bool:
	if gallery:
		return true
	var skip := _launch_skip and run_active() and (args.has("hero") or autoplay)
	_launch_skip = false
	return skip or (autoplay and run_active())

## Сброс всего прогресса: все герои в строю, забега нет, счётчик кампаний — 0.
func reset_progress() -> void:
	campaign = Campaign.new(func(lo: int, hi: int) -> int: return randi_range(lo, hi))
	save_game()

## Аргументы после «--»: --key=value или --flag.
static func parse_args() -> Dictionary:
	var out := {}
	for a in OS.get_cmdline_user_args():
		if not a.begins_with("--"):
			continue
		var kv := a.substr(2).split("=", true, 1)
		out[kv[0]] = kv[1] if kv.size() > 1 else true
	return out

func save_game() -> void:
	var f := FileAccess.open(SAVE_PATH, FileAccess.WRITE)
	if f:
		f.store_string(JSON.stringify(campaign.to_dict(), "\t"))

func load_game() -> void:
	if not FileAccess.file_exists(SAVE_PATH):
		return
	var data = JSON.parse_string(FileAccess.get_file_as_string(SAVE_PATH))
	if data is Dictionary:
		campaign.from_dict(data)

func goto_select() -> void:
	get_tree().paused = false
	get_tree().change_scene_to_file(SELECT_SCENE)

func goto_battle() -> void:
	get_tree().change_scene_to_file(BATTLE_SCENE)

func _take_shots(times: PackedStringArray, dir: String) -> void:
	var elapsed := 0.0
	for k in times.size():
		var t := float(times[k])
		await get_tree().create_timer(t - elapsed).timeout
		elapsed = t
		await RenderingServer.frame_post_draw
		var path := "%s/shot_%d.png" % [dir, k + 1]
		get_viewport().get_texture().get_image().save_png(path)
		print("[shot] ", path)
	get_tree().quit()
