## 3D-аватар-заглушка над столом (герой игрока или противник).
## В будущем (рогалик) здесь будет модель героя / врага: заменить _build_hero()
## / _build_enemy() на инстанс .glb-модели, методы реакций оставить. Сейчас — фигура из
## примитивов, собранная в коде, с простыми реакциями:
##   idle — парит и слегка покачивается; attack(dir) — выпад к сопернику;
##   hurt() — вспышка и отдача; heal() — зелёная вспышка; defeat() — падение.
@tool   # чтобы заглушка была видна и в редакторе Godot
extends Node3D

enum Variant { HERO, ENEMY }

@export var variant: Variant = Variant.HERO
@export var title := "ГЕРОЙ"
@export var color := Color(0.25, 0.5, 0.95)
@export var hover_height := 1.15     ## высота парения над столом, м

var _figure: Node3D
var _materials: Array[StandardMaterial3D] = []
var _time := 0.0
var _anim_tween: Tween
var _base_y := 0.0

func _ready() -> void:
	_figure = Node3D.new()
	_figure.name = "Figure"
	add_child(_figure)
	_base_y = hover_height
	_figure.position.y = _base_y
	_build_pedestal()
	if variant == Variant.HERO:
		_build_hero()
	else:
		_build_enemy()
	var label := Label3D.new()
	label.name = "Title"
	label.text = title
	label.font = preload("res://assets/fonts/NotoSans-Bold.ttf")
	label.font_size = 64
	label.pixel_size = 0.004
	label.outline_size = 12
	label.modulate = color.lightened(0.5)
	label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	label.position = Vector3(0, 0.28, 0)
	label.no_depth_test = true
	add_child(label)

func _mat(c: Color, emission := 0.0) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = c
	m.roughness = 0.45
	m.metallic = 0.15
	if emission > 0.0:
		m.emission_enabled = true
		m.emission = c
		m.emission_energy_multiplier = emission
	_materials.append(m)
	return m

func _mesh(mesh: Mesh, mat: Material, pos: Vector3, parent: Node3D = null) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = mat
	mi.position = pos
	(parent if parent else _figure).add_child(mi)
	return mi

## Светящийся диск-пьедестал на столе под фигурой.
func _build_pedestal() -> void:
	var disc := CylinderMesh.new()
	disc.top_radius = 0.55
	disc.bottom_radius = 0.6
	disc.height = 0.06
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(0.1, 0.1, 0.12)
	m.roughness = 0.3
	m.metallic = 0.6
	_mesh(disc, m, Vector3(0, 0.03, 0), self)
	var ring := TorusMesh.new()
	ring.inner_radius = 0.5
	ring.outer_radius = 0.56
	var rm := StandardMaterial3D.new()
	rm.albedo_color = color
	rm.emission_enabled = true
	rm.emission = color
	rm.emission_energy_multiplier = 1.6
	rm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_mesh(ring, rm, Vector3(0, 0.07, 0), self)

## Герой: тело-капсула, голова, плащ-конус, меч.
func _build_hero() -> void:
	var body := CapsuleMesh.new()
	body.radius = 0.24
	body.height = 0.85
	_mesh(body, _mat(color), Vector3(0, 0.0, 0))
	var head := SphereMesh.new()
	head.radius = 0.17
	head.height = 0.34
	_mesh(head, _mat(Color(0.93, 0.82, 0.7)), Vector3(0, 0.58, 0))
	var cape := CylinderMesh.new()
	cape.top_radius = 0.12
	cape.bottom_radius = 0.4
	cape.height = 0.75
	_mesh(cape, _mat(color.darkened(0.45)), Vector3(0, -0.05, -0.06))
	var blade := BoxMesh.new()
	blade.size = Vector3(0.06, 0.75, 0.02)
	var sword := _mesh(blade, _mat(Color(0.85, 0.88, 0.95), 0.4), Vector3(0.36, 0.15, 0.12))
	sword.rotation_degrees = Vector3(0, 0, -20)

## Противник: массивное тело, рога-конусы, светящиеся глаза.
func _build_enemy() -> void:
	var body := CylinderMesh.new()
	body.top_radius = 0.36
	body.bottom_radius = 0.22
	body.height = 0.95
	_mesh(body, _mat(color), Vector3(0, 0.0, 0))
	var head := SphereMesh.new()
	head.radius = 0.22
	head.height = 0.4
	_mesh(head, _mat(color.darkened(0.35)), Vector3(0, 0.62, 0))
	for side in [-1, 1]:
		var horn := CylinderMesh.new()
		horn.top_radius = 0.0
		horn.bottom_radius = 0.07
		horn.height = 0.32
		var h := _mesh(horn, _mat(Color(0.92, 0.88, 0.75)), Vector3(0.15 * side, 0.85, 0))
		h.rotation_degrees = Vector3(0, 0, -25 * side)
		var eye := SphereMesh.new()
		eye.radius = 0.04
		eye.height = 0.08
		_mesh(eye, _mat(Color(1.0, 0.85, 0.2), 3.0), Vector3(0.08 * side, 0.66, 0.19))
	var spikes := TorusMesh.new()
	spikes.inner_radius = 0.3
	spikes.outer_radius = 0.42
	_mesh(spikes, _mat(color.darkened(0.5)), Vector3(0, 0.38, 0))

func _process(delta: float) -> void:
	_time += delta
	if _anim_tween == null or not _anim_tween.is_running():
		_figure.position.y = _base_y + sin(_time * 1.6) * 0.06
		_figure.rotation.y = sin(_time * 0.7) * 0.18

## Выпад в сторону соперника (dir — направление в мировых координатах).
func attack(dir: Vector3) -> void:
	_restart_tween()
	var flat := Vector3(dir.x, 0, dir.z).normalized() * 0.7
	_anim_tween.tween_property(_figure, "position", Vector3(flat.x, _base_y + 0.15, flat.z), 0.15) \
		.set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	_anim_tween.tween_property(_figure, "position", Vector3(0, _base_y, 0), 0.3)

## Получен урон: красная вспышка и отдача.
func hurt() -> void:
	_flash(Color(1, 0.2, 0.15))
	_restart_tween()
	_anim_tween.tween_property(_figure, "rotation:z", 0.35, 0.08)
	_anim_tween.tween_property(_figure, "rotation:z", -0.2, 0.1)
	_anim_tween.tween_property(_figure, "rotation:z", 0.0, 0.15)

func heal() -> void:
	_flash(Color(0.3, 1, 0.45))

## Поражение: фигура опускается и гаснет. reset() возвращает её.
func defeat() -> void:
	_restart_tween()
	_anim_tween.tween_property(_figure, "position:y", 0.25, 0.6).set_trans(Tween.TRANS_BOUNCE).set_ease(Tween.EASE_OUT)
	_anim_tween.parallel().tween_property(_figure, "rotation:z", 1.2, 0.6)

func reset() -> void:
	if _anim_tween:
		_anim_tween.kill()
	_figure.position = Vector3(0, _base_y, 0)
	_figure.rotation = Vector3.ZERO

func _restart_tween() -> void:
	if _anim_tween:
		_anim_tween.kill()
	_anim_tween = create_tween()

func _flash(c: Color) -> void:
	for m in _materials:
		m.emission_enabled = true
		var base_emission := m.emission
		var base_energy := m.emission_energy_multiplier
		m.emission = c
		m.emission_energy_multiplier = 2.5
		var t := create_tween()
		t.tween_property(m, "emission_energy_multiplier", base_energy, 0.45)
		t.tween_callback(func(): m.emission = base_emission)

## Мировая точка над головой — для всплывающих надписей.
func head_position() -> Vector3:
	return to_global(Vector3(0, _base_y + 1.15, 0))
