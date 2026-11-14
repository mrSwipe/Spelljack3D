## 3D-аватар-заглушка над столом (герой игрока или противник).
## Модель собирается из примитивов (models.gd) по id; для настоящей модели —
## заменить Models.build() на инстанс .glb, методы реакций оставить.
## Реакции: idle — парит и покачивается; attack(dir) — выпад к сопернику;
##   hurt() — вспышка и отдача; heal() — зелёная вспышка; defeat() — падение.
@tool   # чтобы заглушка была видна и в редакторе Godot
extends Node3D

const Models := preload("res://scripts/scene/models.gd")

@export var model := "knight":
	set(v):
		model = v
		if is_inside_tree():
			_rebuild()
@export var title := "ГЕРОЙ"
@export var color := Color(0.25, 0.5, 0.95)
@export var hover_height := 1.15     ## высота парения над пьедесталом, м
@export var show_pedestal := true

var _figure: Node3D
var _extras: Array[Node] = []        ## пьедестал и подпись — пересоздаются вместе с фигурой
var _materials: Array[StandardMaterial3D] = []
var _time := 0.0
var _anim_tween: Tween
var _base_y := 0.0
var _idle := true

func _ready() -> void:
	_time = randf() * 10.0   # фигуры покачиваются не в такт
	_rebuild()

## Сменить модель, подпись и цвет (бой с новым врагом, экран выбора).
func setup(model_id: String, title_text: String, c: Color) -> void:
	title = title_text
	color = c
	model = model_id   # сеттер пересоберёт фигуру

func _rebuild() -> void:
	if _anim_tween:
		_anim_tween.kill()
	for n in _extras:
		n.queue_free()
	_extras.clear()
	_materials.clear()
	if _figure:
		_figure.queue_free()
	_figure = Node3D.new()
	_figure.name = "Figure"
	add_child(_figure)
	_base_y = hover_height
	_figure.position.y = _base_y
	if show_pedestal:
		_build_pedestal()
	Models.build(model, _figure, color, _mat)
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
	_extras.append(label)
	_idle = true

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

func _mesh(mesh: Mesh, mat: Material, pos: Vector3) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = mat
	mi.position = pos
	add_child(mi)
	_extras.append(mi)
	return mi

## Светящийся диск-пьедестал под фигурой.
func _build_pedestal() -> void:
	var disc := CylinderMesh.new()
	disc.top_radius = 0.55
	disc.bottom_radius = 0.6
	disc.height = 0.06
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(0.1, 0.1, 0.12)
	m.roughness = 0.3
	m.metallic = 0.6
	_mesh(disc, m, Vector3(0, 0.03, 0))
	var ring := TorusMesh.new()
	ring.inner_radius = 0.5
	ring.outer_radius = 0.56
	var rm := StandardMaterial3D.new()
	rm.albedo_color = color
	rm.emission_enabled = true
	rm.emission = color
	rm.emission_energy_multiplier = 1.6
	rm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_mesh(ring, rm, Vector3(0, 0.07, 0))

func _process(delta: float) -> void:
	_time += delta
	if _figure == null or not _idle:
		return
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

## Поражение: фигура падает и остаётся лежать. reset() возвращает её.
func defeat() -> void:
	_idle = false
	_restart_tween()
	_anim_tween.tween_property(_figure, "position:y", 0.25, 0.6).set_trans(Tween.TRANS_BOUNCE).set_ease(Tween.EASE_OUT)
	_anim_tween.parallel().tween_property(_figure, "rotation:z", 1.2, 0.6)

func reset() -> void:
	_idle = true
	if _anim_tween:
		_anim_tween.kill()
	_figure.position = Vector3(0, _base_y, 0)
	_figure.rotation = Vector3.ZERO

func _restart_tween() -> void:
	if _anim_tween:
		_anim_tween.kill()
	_anim_tween = create_tween()

## Серая «павшая» фигура (экран выбора): без анимаций.
func set_fallen(fallen: bool) -> void:
	for m in _materials:
		m.albedo_color = m.albedo_color.lerp(Color(0.25, 0.25, 0.27), 0.8) if fallen else m.albedo_color
		if fallen:
			m.emission_enabled = false
	if fallen:
		_idle = false
		_figure.position = Vector3(0, 0.35, 0)
		_figure.rotation = Vector3(0, 0, 1.35)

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
