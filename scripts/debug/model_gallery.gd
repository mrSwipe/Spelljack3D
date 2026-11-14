## Отладка: все 16 моделей-заглушек (6 героев + 10 врагов) сеткой 4 × 4.
## Запуск: godot --path . res://scenes/debug/model_gallery.tscn
extends Node3D

const Avatar := preload("res://scripts/scene/avatar.gd")
const Models := preload("res://scripts/scene/models.gd")
const Heroes := preload("res://scripts/logic/heroes.gd")
const Enemies := preload("res://scripts/logic/enemies.gd")

func _ready() -> void:
	var env := WorldEnvironment.new()
	env.environment = Environment.new()
	env.environment.background_mode = Environment.BG_COLOR
	env.environment.background_color = Color(0.08, 0.08, 0.1)
	env.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.environment.ambient_light_color = Color(0.5, 0.5, 0.55)
	add_child(env)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-50, -30, 0)
	add_child(sun)
	var cam := Camera3D.new()
	cam.position = Vector3(0, 5.5, 9.5)
	cam.rotation_degrees = Vector3(-22, 0, 0)
	cam.fov = 55
	add_child(cam)
	var list := []
	for h in Heroes.all():
		list.append(h)
	for e in Enemies.all():
		list.append(e)
	for i in list.size():
		var a := Node3D.new()
		a.set_script(Avatar)
		a.model = list[i].model
		a.title = list[i].name
		a.color = list[i].color
		a.position = Vector3(-4.5 + (i % 4) * 3.0, 0, -4.0 + (i / 4) * 2.4)
		add_child(a)
	var shots := Array(OS.get_cmdline_user_args()).filter(func(x): return x.begins_with("--shot="))
	if not shots.is_empty():
		await get_tree().create_timer(1.0).timeout
		await RenderingServer.frame_post_draw
		get_viewport().get_texture().get_image().save_png(shots[0].substr(7))
		get_tree().quit()
