## Модели-заглушки героев и врагов из примитивов Godot.
## build(id, figure, color, mat) собирает фигуру id в узел figure;
## mat — Callable(color: Color, emission: float) -> Material (аватар регистрирует
## материалы для вспышек). Фигура ~1.4 м: центр тела в 0, голова около y = 0.6.
## Замена на настоящую модель: вместо build() — инстанс .glb в avatar.gd.
extends RefCounted

const SKIN := Color(0.93, 0.82, 0.7)
const STEEL := Color(0.82, 0.85, 0.92)
const WOOD := Color(0.45, 0.3, 0.16)
const BONE := Color(0.92, 0.9, 0.82)

const IDS := ["knight", "pyro", "witch", "cheat", "assassin", "druid",
	"goblin", "slime", "skeleton", "fire_elemental", "ice_witch", "golem",
	"vampire", "illusionist", "dragon", "dark_lord"]

# ------------------------------------------------------------------
# Примитивы
# ------------------------------------------------------------------
static func _add(parent: Node3D, mesh: Mesh, m: Material, pos: Vector3, rot := Vector3.ZERO, scl := Vector3.ONE) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = m
	mi.position = pos
	mi.rotation_degrees = rot
	mi.scale = scl
	parent.add_child(mi)
	return mi

static func sphere(r: float) -> SphereMesh:
	var s := SphereMesh.new()
	s.radius = r
	s.height = r * 2
	return s

static func capsule(r: float, h: float) -> CapsuleMesh:
	var c := CapsuleMesh.new()
	c.radius = r
	c.height = h
	return c

static func cyl(top: float, bottom: float, h: float) -> CylinderMesh:
	var c := CylinderMesh.new()
	c.top_radius = top
	c.bottom_radius = bottom
	c.height = h
	return c

static func box(x: float, y: float, z: float) -> BoxMesh:
	var b := BoxMesh.new()
	b.size = Vector3(x, y, z)
	return b

static func torus(inner: float, outer: float) -> TorusMesh:
	var t := TorusMesh.new()
	t.inner_radius = inner
	t.outer_radius = outer
	return t

## Глаза: пара светящихся сфер.
static func _eyes(f: Node3D, mat: Callable, y: float, z: float, dx: float, c: Color, r := 0.035) -> void:
	for side in [-1, 1]:
		_add(f, sphere(r), mat.call(c, 3.0), Vector3(dx * side, y, z))

## Мантия + голова — основа магов.
static func _robed(f: Node3D, mat: Callable, robe: Color, skin := SKIN) -> void:
	_add(f, cyl(0.16, 0.38, 0.95), mat.call(robe), Vector3(0, -0.02, 0))
	_add(f, sphere(0.16), mat.call(skin), Vector3(0, 0.6, 0))

# ------------------------------------------------------------------
# Модели
# ------------------------------------------------------------------
static func build(id: String, f: Node3D, color: Color, mat: Callable) -> void:
	match id:
		"knight":
			_add(f, capsule(0.25, 0.85), mat.call(color), Vector3.ZERO)
			_add(f, sphere(0.18), mat.call(STEEL), Vector3(0, 0.6, 0))
			_add(f, box(0.26, 0.05, 0.05), mat.call(Color(0.1, 0.1, 0.12)), Vector3(0, 0.62, 0.16))
			_add(f, cyl(0.0, 0.05, 0.16), mat.call(color.lightened(0.3)), Vector3(0, 0.82, 0))
			_add(f, cyl(0.26, 0.26, 0.05), mat.call(color.darkened(0.2)), Vector3(-0.33, 0.05, 0.12), Vector3(90, 0, 15))
			_add(f, sphere(0.06), mat.call(Color(1, 0.95, 0.6), 1.5), Vector3(-0.35, 0.05, 0.16))
			_add(f, box(0.06, 0.8, 0.02), mat.call(STEEL, 0.4), Vector3(0.36, 0.15, 0.12), Vector3(0, 0, -15))
			_add(f, box(0.22, 0.04, 0.04), mat.call(Color(0.6, 0.5, 0.2)), Vector3(0.31, -0.18, 0.12), Vector3(0, 0, -15))
		"pyro":
			_robed(f, mat, color.darkened(0.2))
			_add(f, cyl(0.0, 0.2, 0.42), mat.call(color.darkened(0.4)), Vector3(0, 0.88, 0), Vector3(-10, 0, 0))
			_add(f, cyl(0.28, 0.28, 0.03), mat.call(color.darkened(0.4)), Vector3(0, 0.7, 0))
			_add(f, cyl(0.025, 0.025, 1.2), mat.call(WOOD), Vector3(0.36, 0.05, 0.1))
			_add(f, sphere(0.11), mat.call(Color(1, 0.55, 0.1), 3.0), Vector3(0.36, 0.72, 0.1))
			_add(f, sphere(0.06), mat.call(Color(1, 0.8, 0.2), 3.0), Vector3(-0.32, 0.25, 0.18))
		"witch":
			_robed(f, mat, color)
			_add(f, sphere(0.19), mat.call(Color(0.1, 0.25, 0.35)), Vector3(0, 0.6, -0.06), Vector3.ZERO, Vector3(1, 1.2, 1))
			_add(f, cyl(0.02, 0.02, 1.25), mat.call(Color(0.75, 0.7, 0.4)), Vector3(0.36, 0.08, 0.1))
			for k in [-1, 0, 1]:
				_add(f, cyl(0.0, 0.025, 0.18), mat.call(Color(0.85, 0.8, 0.5), 0.5), Vector3(0.36 + 0.06 * k, 0.78, 0.1))
			_add(f, box(0.16, 0.025, 0.025), mat.call(Color(0.75, 0.7, 0.4)), Vector3(0.36, 0.69, 0.1))
			_add(f, sphere(0.1), mat.call(Color(0.3, 0.8, 1.0), 2.0), Vector3(-0.34, 0.3, 0.16))
		"cheat":
			_add(f, capsule(0.23, 0.85), mat.call(color), Vector3.ZERO)
			_add(f, sphere(0.16), mat.call(SKIN), Vector3(0, 0.58, 0))
			_add(f, cyl(0.28, 0.28, 0.025), mat.call(Color(0.12, 0.1, 0.12)), Vector3(0, 0.72, 0))
			_add(f, cyl(0.15, 0.15, 0.28), mat.call(Color(0.12, 0.1, 0.12)), Vector3(0, 0.86, 0))
			_add(f, cyl(0.155, 0.155, 0.05), mat.call(color.lightened(0.2)), Vector3(0, 0.76, 0))
			_add(f, box(0.06, 0.02, 0.02), mat.call(Color(0.1, 0.1, 0.1)), Vector3(0.0, 0.52, 0.15))
			for k in 3:
				_add(f, box(0.16, 0.22, 0.01), mat.call(Color(1, 0.95, 0.85), 0.8),
					Vector3(-0.42 + k * 0.08, 0.2 + k * 0.05, 0.15), Vector3(0, 0, 25 - k * 20))
		"assassin":
			_add(f, capsule(0.2, 0.85), mat.call(color), Vector3.ZERO)
			_add(f, sphere(0.2), mat.call(color.darkened(0.4)), Vector3(0, 0.6, -0.02), Vector3.ZERO, Vector3(1, 1.1, 1.05))
			_add(f, sphere(0.15), mat.call(Color(0.05, 0.05, 0.07)), Vector3(0, 0.58, 0.06))
			_eyes(f, mat, 0.6, 0.19, 0.06, Color(0.6, 1, 0.8), 0.025)
			_add(f, torus(0.14, 0.22), mat.call(Color(0.55, 0.12, 0.15)), Vector3(0, 0.38, 0))
			for side in [-1, 1]:
				_add(f, box(0.04, 0.38, 0.015), mat.call(STEEL, 0.5), Vector3(0.3 * side, 0.0, 0.14), Vector3(0, 0, -30 * side))
		"druid":
			_robed(f, mat, color.darkened(0.15))
			_add(f, sphere(0.17), mat.call(Color(0.55, 0.5, 0.45)), Vector3(0, 0.5, 0.08), Vector3.ZERO, Vector3(1, 0.7, 0.6))
			for side in [-1, 1]:
				_add(f, cyl(0.015, 0.025, 0.3), mat.call(WOOD), Vector3(0.12 * side, 0.85, 0), Vector3(0, 0, -30 * side))
				_add(f, cyl(0.01, 0.02, 0.15), mat.call(WOOD), Vector3(0.2 * side, 0.92, 0), Vector3(0, 0, -70 * side))
			_add(f, cyl(0.03, 0.03, 1.2), mat.call(WOOD), Vector3(0.36, 0.05, 0.1), Vector3(0, 0, -5))
			_add(f, sphere(0.12), mat.call(Color(0.4, 0.95, 0.4), 2.0), Vector3(0.39, 0.72, 0.1))
		"goblin":
			_add(f, sphere(0.28), mat.call(Color(0.5, 0.3, 0.15)), Vector3(0, -0.15, 0), Vector3.ZERO, Vector3(1, 1.1, 0.9))
			_add(f, sphere(0.2), mat.call(color), Vector3(0, 0.3, 0))
			for side in [-1, 1]:
				_add(f, cyl(0.0, 0.07, 0.3), mat.call(color), Vector3(0.25 * side, 0.36, 0), Vector3(0, 0, 80 * side))
			_eyes(f, mat, 0.34, 0.17, 0.07, Color(1, 0.9, 0.2))
			_add(f, cyl(0.0, 0.04, 0.12), mat.call(color.darkened(0.2)), Vector3(0, 0.27, 0.2), Vector3(90, 0, 0))
			_add(f, box(0.03, 0.26, 0.015), mat.call(STEEL, 0.4), Vector3(0.32, -0.05, 0.1), Vector3(0, 0, -25))
			_add(f, sphere(0.14), mat.call(Color(0.7, 0.6, 0.4)), Vector3(-0.3, -0.3, -0.05))
		"slime":
			var mt: StandardMaterial3D = mat.call(color)
			mt.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
			mt.albedo_color.a = 0.8
			mt.roughness = 0.1
			_add(f, sphere(0.45), mt, Vector3(0, -0.12, 0), Vector3.ZERO, Vector3(1.15, 0.8, 1.0))
			_add(f, sphere(0.2), mat.call(color.lightened(0.2)), Vector3(0, 0.25, 0), Vector3.ZERO, Vector3(1, 0.8, 1))
			_eyes(f, mat, 0.12, 0.38, 0.12, Color(0.05, 0.1, 0.05), 0.07)
			_add(f, sphere(0.08), mat.call(Color(0.9, 1, 0.9), 1.0), Vector3(-0.15, 0.1, 0.3))
		"skeleton":
			var b: Material = mat.call(BONE)
			_add(f, cyl(0.04, 0.04, 0.5), b, Vector3(0, 0.05, 0))
			for k in 4:
				_add(f, torus(0.1, 0.13), b, Vector3(0, 0.25 - k * 0.08, 0), Vector3.ZERO, Vector3(1.4 - k * 0.1, 1, 1))
			_add(f, cyl(0.12, 0.16, 0.12), b, Vector3(0, -0.25, 0))
			for side in [-1, 1]:
				_add(f, cyl(0.03, 0.03, 0.5), b, Vector3(0.08 * side, -0.55, 0))
				_add(f, cyl(0.025, 0.025, 0.45), b, Vector3(0.22 * side, 0.1, 0.05), Vector3(0, 0, 20 * side))
			_add(f, sphere(0.16), b, Vector3(0, 0.52, 0))
			_eyes(f, mat, 0.54, 0.13, 0.06, Color(0.3, 1, 0.5), 0.035)
			_add(f, torus(0.33, 0.36), mat.call(WOOD), Vector3(-0.35, 0.1, 0.1), Vector3(90, 0, 0), Vector3(0.5, 1, 1))
			_add(f, cyl(0.004, 0.004, 0.66), mat.call(Color(0.9, 0.9, 0.9)), Vector3(-0.35, 0.1, 0.1))
		"fire_elemental":
			for k in 3:
				_add(f, cyl(0.0, 0.32 - k * 0.07, 0.6 - k * 0.1), mat.call(color.lerp(Color(1, 0.9, 0.3), k * 0.4), 2.0 + k),
					Vector3(0, -0.2 + k * 0.32, 0))
			_eyes(f, mat, 0.32, 0.17, 0.08, Color(1, 1, 0.8), 0.045)
			for k in 4:
				var a := TAU * k / 4.0
				_add(f, sphere(0.06), mat.call(Color(1, 0.6, 0.1), 3.0), Vector3(cos(a) * 0.45, 0.1 + 0.15 * (k % 2), sin(a) * 0.45))
		"ice_witch":
			_robed(f, mat, Color(0.85, 0.93, 1.0), Color(0.8, 0.9, 1.0))
			_add(f, sphere(0.19), mat.call(Color(0.95, 0.97, 1.0)), Vector3(0, 0.6, -0.06), Vector3.ZERO, Vector3(1, 1.25, 1))
			for k in 5:
				var a := deg_to_rad(-60 + k * 30)
				_add(f, cyl(0.0, 0.035, 0.2 + 0.08 * (2 - abs(k - 2))), mat.call(color, 1.5),
					Vector3(sin(a) * 0.12, 0.82, cos(a) * 0.06), Vector3(0, 0, -rad_to_deg(a) * 0.5))
			_add(f, sphere(0.12), mat.call(color, 2.0), Vector3(0.34, 0.3, 0.16))
			_eyes(f, mat, 0.62, 0.15, 0.06, Color(0.3, 0.8, 1), 0.025)
		"golem":
			var stone: Material = mat.call(color)
			_add(f, box(0.62, 0.55, 0.42), stone, Vector3(0, 0.05, 0))
			_add(f, box(0.32, 0.28, 0.3), mat.call(color.darkened(0.15)), Vector3(0, 0.5, 0.02))
			_eyes(f, mat, 0.52, 0.18, 0.07, Color(1, 0.6, 0.15), 0.04)
			for side in [-1, 1]:
				_add(f, box(0.2, 0.55, 0.22), stone, Vector3(0.43 * side, -0.05, 0), Vector3(0, 0, 8 * side))
				_add(f, box(0.2, 0.35, 0.22), mat.call(color.darkened(0.25)), Vector3(0.14 * side, -0.48, 0))
			_add(f, sphere(0.08), mat.call(Color(0.4, 0.9, 0.5), 2.0), Vector3(0, 0.1, 0.22))
		"vampire":
			_add(f, capsule(0.22, 0.9), mat.call(Color(0.12, 0.1, 0.12)), Vector3.ZERO)
			_add(f, cyl(0.2, 0.48, 0.95), mat.call(color.darkened(0.3)), Vector3(0, -0.05, -0.1), Vector3.ZERO, Vector3(1, 1, 0.5))
			_add(f, sphere(0.16), mat.call(Color(0.85, 0.85, 0.9)), Vector3(0, 0.6, 0))
			_add(f, cyl(0.3, 0.2, 0.3), mat.call(color), Vector3(0, 0.5, -0.08), Vector3(-15, 0, 0), Vector3(1, 1, 0.4))
			_add(f, sphere(0.16), mat.call(Color(0.08, 0.06, 0.08)), Vector3(0, 0.68, -0.02), Vector3.ZERO, Vector3(1, 0.6, 1))
			_eyes(f, mat, 0.61, 0.14, 0.06, Color(1, 0.15, 0.15), 0.025)
		"illusionist":
			_robed(f, mat, color)
			_add(f, box(0.22, 0.24, 0.04), mat.call(Color(0.98, 0.98, 1.0), 0.5), Vector3(0, 0.6, 0.15))
			_eyes(f, mat, 0.64, 0.18, 0.05, Color(0.2, 0.1, 0.4), 0.025)
			_add(f, cyl(0.0, 0.17, 0.42), mat.call(color.darkened(0.3)), Vector3(0, 0.93, -0.03), Vector3(-12, 0, 8))
			for k in 3:
				var a := TAU * k / 3.0
				_add(f, sphere(0.07), mat.call(Color(0.8, 0.5, 1), 3.0), Vector3(cos(a) * 0.42, 0.35 + 0.1 * k, sin(a) * 0.42))
		"dragon":
			var scale_mat: Material = mat.call(color)
			_add(f, capsule(0.26, 0.9), scale_mat, Vector3(0, -0.1, -0.05), Vector3(70, 0, 0))
			_add(f, cyl(0.1, 0.16, 0.5), scale_mat, Vector3(0, 0.3, 0.25), Vector3(30, 0, 0))
			_add(f, box(0.24, 0.2, 0.36), scale_mat, Vector3(0, 0.55, 0.42))
			_eyes(f, mat, 0.62, 0.52, 0.08, Color(1, 0.85, 0.1), 0.035)
			for side in [-1, 1]:
				_add(f, cyl(0.0, 0.04, 0.22), mat.call(BONE), Vector3(0.08 * side, 0.72, 0.32), Vector3(-40, 0, 0))
				_add(f, box(0.7, 0.03, 0.4), mat.call(color.darkened(0.35)), Vector3(0.45 * side, 0.15, -0.1), Vector3(0, 0, 25 * side))
			_add(f, cyl(0.0, 0.12, 0.6), scale_mat, Vector3(0, -0.4, -0.55), Vector3(-70, 0, 0))
			_add(f, box(0.1, 0.06, 0.08), mat.call(Color(1, 0.5, 0.1), 3.0), Vector3(0, 0.5, 0.62))
		"dark_lord":
			_add(f, cyl(0.22, 0.5, 1.05), mat.call(Color(0.08, 0.06, 0.1)), Vector3(0, -0.05, 0))
			_add(f, cyl(0.3, 0.3, 0.1), mat.call(color), Vector3(0, 0.45, 0), Vector3.ZERO, Vector3(1.4, 1, 1))
			_add(f, sphere(0.19), mat.call(Color(0.05, 0.04, 0.06)), Vector3(0, 0.66, 0))
			_eyes(f, mat, 0.68, 0.17, 0.07, Color(0.8, 0.3, 1), 0.04)
			for side in [-1, 1]:
				_add(f, cyl(0.0, 0.06, 0.45), mat.call(Color(0.25, 0.2, 0.25)), Vector3(0.18 * side, 0.92, 0), Vector3(0, 0, -35 * side))
			for k in 5:
				var a := deg_to_rad(-60 + k * 30)
				_add(f, cyl(0.0, 0.03, 0.14), mat.call(Color(0.9, 0.75, 0.2), 0.8), Vector3(sin(a) * 0.14, 0.86, cos(a) * 0.1))
			for k in 2:
				_add(f, sphere(0.09), mat.call(color.lightened(0.2), 3.0), Vector3(-0.5 + k, 0.3, 0.1))
		_:
			_add(f, capsule(0.24, 0.85), mat.call(color), Vector3.ZERO)
			_add(f, sphere(0.17), mat.call(SKIN), Vector3(0, 0.58, 0))
