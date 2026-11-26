## Экран выбора героя: 6 героев на квадратных плитах (2 в ширину, 3 ряда),
## справа — карточка выбранного героя и кнопка «В бой».
## Павшие в этой кампании герои лежат серыми и недоступны. Когда пали все
## (или кампания пройдена) — итоговая панель и «Новая кампания».
## Идёт забег — выбран его герой, кнопка «Продолжить»; другие герои ждут.
## Слева внизу — «Сбросить прогресс» (с подтверждением): все герои снова в строю.
extends Node3D

const Heroes := preload("res://scripts/logic/heroes.gd")
const Enemies := preload("res://scripts/logic/enemies.gd")
const CardsDB := preload("res://scripts/logic/cards_db.gd")
const Avatar := preload("res://scripts/scene/avatar.gd")
const ShakeCamera := preload("res://scripts/scene/shake_camera.gd")
const GameScript := preload("res://scripts/game.gd")
const FONT_SEMI := preload("res://assets/fonts/NotoSans-SemiBold.ttf")
const FONT_BOLD := preload("res://assets/fonts/NotoSans-Bold.ttf")

const TILE := 2.3          ## сторона плиты, м
const GAP := 0.35
const GRID_X := -2.0       ## центр сетки по X (сетка слева, панель справа)
const COLS := 2

var _heroes: Array = []
var _tiles: Array = []     ## { hero, mesh, mat, avatar }
var _selected := -1
var _hover := -1
var _camera: Camera3D
var _ui := {}
var game   ## узел Game (game.gd)

func _ready() -> void:
	game = GameScript.get_game(get_tree())
	if game.should_skip_select():   # галерея / отладочный запуск — сразу в бой
		game.goto_battle.call_deferred()
		return
	_heroes = Heroes.all()
	_build_world()
	_build_tiles()
	_build_ui()
	var first := _first_alive()
	if game.run_active():   # идёт забег — выбран его герой
		for i in _heroes.size():
			if _heroes[i].id == game.campaign.run.hero:
				first = i
	_select(first if first >= 0 else 0)
	_refresh_campaign()
	if game.autoplay and first >= 0:
		await get_tree().create_timer(1.5, false).timeout
		_start()

func _first_alive() -> int:
	for i in _heroes.size():
		if game.campaign.hero_alive(_heroes[i].id):
			return i
	return -1

# ------------------------------------------------------------------
# 3D
# ------------------------------------------------------------------
func _build_world() -> void:
	var env := WorldEnvironment.new()
	var e := Environment.new()
	e.background_mode = Environment.BG_COLOR
	e.background_color = Color(0.05, 0.05, 0.07)
	e.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	e.ambient_light_color = Color(0.5, 0.48, 0.45)
	e.ambient_light_energy = 0.45
	e.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	e.glow_enabled = true
	e.glow_intensity = 0.3
	env.environment = e
	add_child(env)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-55, -25, 0)
	sun.light_energy = 0.6
	sun.shadow_enabled = true
	add_child(sun)
	var lamp := OmniLight3D.new()
	lamp.position = Vector3(GRID_X, 5, 1)
	lamp.light_color = Color(1, 0.88, 0.7)
	lamp.light_energy = 1.2
	lamp.omni_range = 12
	add_child(lamp)
	var floor_mi := MeshInstance3D.new()
	var plane := PlaneMesh.new()
	plane.size = Vector2(40, 40)
	floor_mi.mesh = plane
	var fm := StandardMaterial3D.new()
	fm.albedo_color = Color(0.09, 0.08, 0.08)
	fm.roughness = 0.9
	floor_mi.material_override = fm
	add_child(floor_mi)
	_camera = Camera3D.new()
	_camera.set_script(ShakeCamera)
	add_child(_camera)
	_camera.fov = 50
	_camera.look_at_from_position(Vector3(0.9, 9.4, 7.4), Vector3(0.9, 0, 0.55))
	_camera.current = true

func _tile_center(i: int) -> Vector3:
	var col := i % COLS
	var row := i / COLS
	return Vector3(GRID_X + (col - 0.5) * (TILE + GAP), 0, (row - 1) * (TILE + GAP))

func _build_tiles() -> void:
	for i in _heroes.size():
		var h: Dictionary = _heroes[i]
		var mi := MeshInstance3D.new()
		var b := BoxMesh.new()
		b.size = Vector3(TILE, 0.14, TILE)
		mi.mesh = b
		var m := StandardMaterial3D.new()
		m.albedo_color = h.color.darkened(0.7)
		m.roughness = 0.6
		m.emission_enabled = true
		m.emission = h.color
		m.emission_energy_multiplier = 0.0
		mi.material_override = m
		mi.position = _tile_center(i) + Vector3(0, 0.07, 0)
		add_child(mi)
		var a := Node3D.new()
		a.set_script(Avatar)
		a.model = h.model
		a.title = h.name
		a.color = h.color
		a.hover_height = 0.85
		a.position = _tile_center(i) + Vector3(0, 0.14, 0)
		add_child(a)
		var fallen: bool = not game.campaign.hero_alive(h.id)
		if fallen:
			a.set_fallen.call_deferred(true)
			var l := Label3D.new()
			l.text = "ПАЛ"
			l.font = FONT_BOLD
			l.font_size = 72
			l.pixel_size = 0.005
			l.modulate = Color(1, 0.3, 0.25)
			l.outline_size = 14
			l.rotation_degrees = Vector3(-90, 0, 0)
			l.position = _tile_center(i) + Vector3(0, 0.16, 0.75)
			add_child(l)
		_tiles.append({"hero": h, "mesh": mi, "mat": m, "avatar": a, "fallen": fallen})

func _tile_at(screen_pos: Vector2) -> int:
	var from := _camera.project_ray_origin(screen_pos)
	var dir := _camera.project_ray_normal(screen_pos)
	if absf(dir.y) < 0.0001:
		return -1
	var t := (0.14 - from.y) / dir.y
	if t < 0:
		return -1
	var p := from + dir * t
	for i in _tiles.size():
		var c := _tile_center(i)
		if absf(p.x - c.x) <= TILE * 0.5 and absf(p.z - c.z) <= TILE * 0.5:
			return i
	return -1

func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseMotion:
		_hover = _tile_at(event.position)
		_update_tiles()
	elif event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		var i := _tile_at(event.position)
		if i >= 0:
			_select(i)
			if event.double_click:
				_start()

func _update_tiles() -> void:
	for i in _tiles.size():
		var t: Dictionary = _tiles[i]
		var e := 0.0
		if i == _selected:
			e = 0.45
		elif i == _hover:
			e = 0.18
		if t.fallen:
			e *= 0.3
		t.mat.emission_energy_multiplier = e
	Input.set_default_cursor_shape(Input.CURSOR_POINTING_HAND if _hover >= 0 else Input.CURSOR_ARROW)

# ------------------------------------------------------------------
# UI
# ------------------------------------------------------------------
static func _box(c: Color, radius := 12, pad := 14) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = c
	sb.set_corner_radius_all(radius)
	sb.set_content_margin_all(pad)
	return sb

static func _label(parent: Node, text: String, size: int, color: Color, font: Font = FONT_SEMI) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_override("font", font)
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", color)
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	parent.add_child(l)
	return l

static func _button(parent: Node, text: String, color: Color) -> Button:
	var b := Button.new()
	b.text = text
	b.add_theme_font_override("font", FONT_BOLD)
	b.add_theme_font_size_override("font_size", 26)
	b.add_theme_stylebox_override("normal", _box(color, 10, 10))
	b.add_theme_stylebox_override("hover", _box(color.lightened(0.15), 10, 10))
	b.add_theme_stylebox_override("pressed", _box(color.darkened(0.2), 10, 10))
	b.add_theme_stylebox_override("disabled", _box(Color(0.3, 0.3, 0.32, 0.8), 10, 10))
	b.add_theme_color_override("font_disabled_color", Color(1, 1, 1, 0.45))
	b.focus_mode = Control.FOCUS_NONE
	parent.add_child(b)
	return b

func _build_ui() -> void:
	var layer := CanvasLayer.new()
	add_child(layer)
	var root := Control.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	layer.add_child(root)

	var head := VBoxContainer.new()
	head.position = Vector2(24, 14)
	root.add_child(head)
	var title := _label(head, "SPELLJACK — выбор героя", 32, Color(1, 0.84, 0.4), FONT_BOLD)
	title.autowrap_mode = TextServer.AUTOWRAP_OFF
	_ui.campaign = _label(head, "", 18, Color(0.8, 0.82, 0.86))
	_ui.campaign.autowrap_mode = TextServer.AUTOWRAP_OFF

	var panel := PanelContainer.new()
	panel.add_theme_stylebox_override("panel", _box(Color(0, 0, 0, 0.6), 14, 20))
	panel.anchor_left = 1
	panel.anchor_right = 1
	panel.anchor_bottom = 1
	panel.offset_left = -470
	panel.offset_right = -18
	panel.offset_top = 18
	panel.offset_bottom = -18
	root.add_child(panel)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 8)
	panel.add_child(v)
	_ui.name = _label(v, "", 34, Color.WHITE, FONT_BOLD)
	_ui.sub = _label(v, "", 18, Color(0.8, 0.82, 0.86))
	_ui.trait_name = _label(v, "", 21, Color(1, 0.84, 0.4), FONT_BOLD)
	_ui.trait_text = _label(v, "", 18, Color.WHITE)
	_ui.style = _label(v, "", 16, Color(0.75, 0.78, 0.82))
	_ui.deck = _label(v, "", 15, Color(0.7, 0.74, 0.8))
	var spacer := Control.new()
	spacer.size_flags_vertical = Control.SIZE_EXPAND_FILL
	v.add_child(spacer)
	_ui.enemies = _label(v, "", 14, Color(0.65, 0.65, 0.7))
	_ui.start = _button(v, "В БОЙ", Color(0.2, 0.55, 0.3))
	_ui.start.custom_minimum_size = Vector2(0, 62)
	_ui.start.pressed.connect(_start)

	# итог кампании (все пали / победа) — поверх всего
	var over := PanelContainer.new()
	over.add_theme_stylebox_override("panel", _box(Color(0, 0, 0, 0.82), 16, 30))
	over.anchor_left = 0.5
	over.anchor_right = 0.5
	over.anchor_top = 0.5
	over.anchor_bottom = 0.5
	over.offset_left = -330
	over.offset_right = 330
	over.offset_top = -150
	over.offset_bottom = 150
	root.add_child(over)
	var ov := VBoxContainer.new()
	ov.add_theme_constant_override("separation", 16)
	ov.alignment = BoxContainer.ALIGNMENT_CENTER
	over.add_child(ov)
	_ui.over_title = _label(ov, "", 40, Color(1, 0.84, 0.4), FONT_BOLD)
	_ui.over_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_ui.over_text = _label(ov, "", 20, Color.WHITE)
	_ui.over_text.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	var nb := _button(ov, "Новая кампания", Color(0.25, 0.45, 0.85))
	nb.pressed.connect(func():
		game.campaign.new_campaign()
		game.save_game()
		get_tree().reload_current_scene())
	_ui.over = over

	var reset := _button(root, "Сбросить прогресс", Color(0.45, 0.2, 0.2))
	reset.add_theme_font_size_override("font_size", 18)
	reset.anchor_top = 1
	reset.anchor_bottom = 1
	reset.offset_left = 24
	reset.offset_right = 254
	reset.offset_top = -66
	reset.offset_bottom = -18
	reset.pressed.connect(func(): _ui.confirm.visible = true)
	_build_confirm(root)

## Подтверждение сброса прогресса.
func _build_confirm(root: Control) -> void:
	var holder := Control.new()
	holder.set_anchors_preset(Control.PRESET_FULL_RECT)
	holder.visible = false
	root.add_child(holder)
	var shade := ColorRect.new()
	shade.color = Color(0, 0, 0, 0.55)
	shade.set_anchors_preset(Control.PRESET_FULL_RECT)
	holder.add_child(shade)
	var p := PanelContainer.new()
	p.add_theme_stylebox_override("panel", _box(Color(0.06, 0.06, 0.08, 0.96), 16, 28))
	p.anchor_left = 0.5
	p.anchor_right = 0.5
	p.anchor_top = 0.5
	p.anchor_bottom = 0.5
	p.offset_left = -310
	p.offset_right = 310
	p.offset_top = -140
	p.offset_bottom = 140
	holder.add_child(p)
	var v := VBoxContainer.new()
	v.alignment = BoxContainer.ALIGNMENT_CENTER
	v.add_theme_constant_override("separation", 16)
	p.add_child(v)
	var t := _label(v, "Сбросить прогресс?", 32, Color(1, 0.84, 0.4), FONT_BOLD)
	t.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	var tx := _label(v, "Все герои вернутся в строй, текущий забег и счётчик пройденных кампаний обнулятся. Отменить нельзя.", 19, Color.WHITE)
	tx.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	tx.custom_minimum_size = Vector2(560, 0)
	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", 16)
	v.add_child(row)
	var no := _button(row, "Отмена", Color(0.3, 0.32, 0.38))
	no.custom_minimum_size = Vector2(220, 56)
	no.add_theme_font_size_override("font_size", 22)
	no.pressed.connect(func(): holder.visible = false)
	var yes := _button(row, "Сбросить", Color(0.7, 0.22, 0.2))
	yes.custom_minimum_size = Vector2(220, 56)
	yes.add_theme_font_size_override("font_size", 22)
	yes.pressed.connect(func():
		game.reset_progress()
		get_tree().reload_current_scene())
	_ui.confirm = holder

func _refresh_campaign() -> void:
	var c = game.campaign
	var alive: int = c.alive_heroes().size()
	_ui.campaign.text = "Кампания: в строю %d из %d героев · пройдено кампаний: %d" % [alive, _heroes.size(), c.campaigns_won]
	var names := Enemies.all().map(func(e): return e.name)
	_ui.enemies.text = "Впереди %d врагов: %s" % [names.size(), " → ".join(names)]
	_ui.over.visible = c.state == "lost" or c.state == "won"
	if game.run_active():
		var h: Dictionary = Heroes.get_by_id(c.run.hero)
		_ui.campaign.text += "\nИдёт забег: %s, бой %d/%d, HP %d/%d" % [h.name, c.run.stage + 1, Enemies.count(), c.run.hp, c.run.max_hp]
	if c.state == "lost":
		_ui.over_title.text = "Все герои пали"
		_ui.over_text.text = "Кампания проиграна. В новой кампании все шесть героев снова в строю."
	elif c.state == "won":
		_ui.over_title.text = "Повелитель Тьмы повержен!"
		_ui.over_text.text = "Кампания пройдена. Начните новую — герои вернутся в строй."

func _select(i: int) -> void:
	_selected = i
	_update_tiles()
	var h: Dictionary = _heroes[i]
	var fallen: bool = not game.campaign.hero_alive(h.id)
	_ui.name.text = h.name
	_ui.name.add_theme_color_override("font_color", h.color.lightened(0.35))
	var els: Array = h.elements.map(func(e): return CardsDB.element_name(e))
	_ui.sub.text = "%s · HP %d" % [" · ".join(els), h.hp]
	_ui.trait_name.text = h.trait_name
	_ui.trait_text.text = h.trait_text
	_ui.style.text = h.style
	var kinds := {"attack": 0, "defense": 0, "spell": 0}
	var names := []
	for id in h.deck:
		var c := CardsDB.get_by_id(id)
		kinds[c.kind] += 1
		names.append(c.name)
	_ui.deck.text = "Колода (%d): атаки %d · щиты %d · заклинания %d\n%s" % [h.deck.size(), kinds.attack, kinds.defense, kinds.spell, ", ".join(names)]
	var c = game.campaign
	if game.run_active():
		var mine: bool = c.run.hero == h.id
		_ui.start.disabled = not mine
		_ui.start.text = ("ПРОДОЛЖИТЬ · бой %d/%d" % [c.run.stage + 1, Enemies.count()]) if mine else "ИДЁТ ЗАБЕГ ДРУГОГО ГЕРОЯ"
	else:
		_ui.start.disabled = fallen or c.state != "select"
		_ui.start.text = "ГЕРОЙ ПАЛ" if fallen else "В БОЙ"

func _start() -> void:
	if _selected < 0 or _ui.start.disabled:
		return
	if game.run_active():   # продолжить забег
		game.goto_battle()
		return
	game.campaign.start_run(_heroes[_selected].id)
	game.save_game()
	game.goto_battle()
