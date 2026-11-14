## Корень сцены Spelljack 3D: настройки запуска и отладочные режимы.
##
## Настройки (Project Settings → spelljack/debug/*, или аргументы после «--»
## в командной строке):
##   autoplay  (--autoplay)   — за игрока тоже играет ИИ, матчи перезапускаются сами
##   seed      (--seed=N)     — фиксированный seed случайных чисел (0 — от времени)
##   gallery   (--gallery)    — вместо матча все карты на столе
## Только командная строка (для автотестов): --shots=2,6,10 --shot-dir=/путь
## сохраняет скриншоты в указанные секунды и закрывает игру после последнего.
extends Node3D

@onready var board = $Board

func _ready() -> void:
	var args := _parse_args()
	var rng_seed: int = int(args.get("seed", ProjectSettings.get_setting("spelljack/debug/seed", 0)))
	if rng_seed != 0:
		seed(rng_seed)
	else:
		randomize()
	board.autoplay = args.has("autoplay") or ProjectSettings.get_setting("spelljack/debug/autoplay", false)
	if args.has("gallery") or ProjectSettings.get_setting("spelljack/debug/gallery", false):
		board.show_gallery()
	else:
		board.start_match()
	if args.has("shots"):
		_take_shots(args.shots.split(","), args.get("shot-dir", "user://"))

## Аргументы после «--»: --key=value или --flag.
static func _parse_args() -> Dictionary:
	var out := {}
	for a in OS.get_cmdline_user_args():
		if not a.begins_with("--"):
			continue
		var kv := a.substr(2).split("=", true, 1)
		out[kv[0]] = kv[1] if kv.size() > 1 else true
	return out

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
