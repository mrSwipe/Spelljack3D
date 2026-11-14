## HUD дуэли Spelljack 3D (CanvasLayer поверх 3D-сцены).
##
## Панели игроков: «ВЫ» слева внизу, «БОТ» слева вверху — HP, MT с полосой
## (зелёный < 18, жёлтый 18–21, красный > 21), «ATK / Броня / Щиты»,
## метка STAND и строка резонанса стихий. Справа внизу — HIT / STAND,
## по центру — строка статуса, после матча — кнопка «Новая игра».
##
## Вход: update_state({ hp, mt, atk, armor, shields, resonance, turn, stood,
##        phase, status, my_turn }) — массивы по игрокам [игрок, бот].
## Выход: сигналы hit_pressed, stand_pressed, restart_pressed.
extends CanvasLayer

signal hit_pressed
signal stand_pressed
signal restart_pressed

const MT_LIMIT := 21
const GREEN := Color(0.4, 0.9, 0.5)
const YELLOW := Color(1, 0.82, 0.25)
const RED := Color(1, 0.3, 0.25)
const GOLD := Color(1, 0.84, 0.4)
const GREY := Color(0.8, 0.84, 0.88)
const HIT_COLOR := Color(0.16, 0.6, 0.34)
const STAND_COLOR := Color(0.85, 0.52, 0.12)

const FONT_SEMI := preload("res://assets/fonts/NotoSans-SemiBold.ttf")
const FONT_BOLD := preload("res://assets/fonts/NotoSans-Bold.ttf")

var _panels := []          ## по игрокам: { panel, name, stood, hp, mt, bar, stats, res }
var _btn_hit: Button
var _btn_stand: Button
var _btn_restart: Button
var _status: Label
var _status_bg: PanelContainer

func _ready() -> void:
	var root := Control.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(root)
	_panels.append(_make_panel(root, "ВЫ", false))
	_panels.append(_make_panel(root, "БОТ", true))

	_btn_hit = _make_button(root, "HIT", HIT_COLOR)
	_btn_stand = _make_button(root, "STAND", STAND_COLOR)
	_place(_btn_hit, 1, 1, Vector2(-340, -76), Vector2(156, 60))
	_place(_btn_stand, 1, 1, Vector2(-174, -76), Vector2(156, 60))
	_btn_hit.pressed.connect(func(): hit_pressed.emit())
	_btn_stand.pressed.connect(func(): stand_pressed.emit())

	_status_bg = PanelContainer.new()
	_status_bg.add_theme_stylebox_override("panel", _box(Color(0, 0, 0, 0.45), 14, 18))
	_status_bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(_status_bg)
	_status = _label(_status_bg, "", 28, Color.WHITE, FONT_BOLD)
	_status.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_status.add_theme_constant_override("outline_size", 6)
	_status.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.8))

	_btn_restart = _make_button(root, "Новая игра", Color(0.25, 0.45, 0.85))
	_place(_btn_restart, 0.5, 0.5, Vector2(-120, 62), Vector2(240, 58))
	_btn_restart.visible = false
	_btn_restart.pressed.connect(func(): restart_pressed.emit())

## Поставить элемент: якорь (ax, ay) в долях экрана, отступ и размер в пикселях.
static func _place(c: Control, ax: float, ay: float, offset: Vector2, size: Vector2) -> void:
	c.anchor_left = ax
	c.anchor_right = ax
	c.anchor_top = ay
	c.anchor_bottom = ay
	c.offset_left = offset.x
	c.offset_top = offset.y
	c.offset_right = offset.x + size.x
	c.offset_bottom = offset.y + size.y

func _box(c: Color, radius := 10, pad := 10) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = c
	sb.set_corner_radius_all(radius)
	sb.set_content_margin_all(pad)
	return sb

func _label(parent: Node, text: String, size: int, color: Color, font: Font = FONT_SEMI) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_override("font", font)
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", color)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(l)
	return l

func _make_panel(root: Control, title: String, top: bool) -> Dictionary:
	var panel := PanelContainer.new()
	panel.add_theme_stylebox_override("panel", _box(Color(0, 0, 0, 0.5), 12, 12))
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(panel)
	_place(panel, 0, 0 if top else 1, Vector2(14, 12) if top else Vector2(14, -106), Vector2(440, 94))
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 18)
	panel.add_child(row)
	var left := VBoxContainer.new()
	left.add_theme_constant_override("separation", 0)
	row.add_child(left)
	var name_row := HBoxContainer.new()
	left.add_child(name_row)
	var name := _label(name_row, title, 18, GOLD)
	var stood := _label(name_row, "STAND", 18, Color(1, 0.62, 0.2))
	stood.visible = false
	var hp := _label(left, "HP 30", 34, Color.WHITE, FONT_BOLD)
	var right := VBoxContainer.new()
	right.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	right.add_theme_constant_override("separation", 4)
	row.add_child(right)
	var mt := _label(right, "MT 0 / 21", 18, GREEN)
	var bar := ProgressBar.new()
	bar.max_value = MT_LIMIT
	bar.show_percentage = false
	bar.custom_minimum_size = Vector2(0, 12)
	bar.add_theme_stylebox_override("background", _box(Color(0.08, 0.08, 0.1), 4, 0))
	var fill := _box(GREEN, 4, 0)
	bar.add_theme_stylebox_override("fill", fill)
	right.add_child(bar)
	var stats := _label(right, "ATK 0  Броня 0  Щиты 0", 17, GREY)
	var res := _label(root, "", 17, GOLD)
	_place(res, 0, 0 if top else 1, Vector2(22, 110) if top else Vector2(22, -138), Vector2(800, 28))
	res.add_theme_constant_override("outline_size", 5)
	res.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.85))
	return {"panel": panel, "name": name, "stood": stood, "hp": hp, "mt": mt, "bar": bar,
		"fill": fill, "stats": stats, "res": res}

func _make_button(root: Control, text: String, color: Color) -> Button:
	var b := Button.new()
	b.text = text
	b.add_theme_font_override("font", FONT_BOLD)
	b.add_theme_font_size_override("font_size", 28)
	b.add_theme_stylebox_override("normal", _box(color, 10, 8))
	b.add_theme_stylebox_override("hover", _box(color.lightened(0.15), 10, 8))
	b.add_theme_stylebox_override("pressed", _box(color.darkened(0.2), 10, 8))
	b.add_theme_stylebox_override("disabled", _box(Color(0.3, 0.32, 0.34, 0.7), 10, 8))
	b.add_theme_color_override("font_disabled_color", Color(1, 1, 1, 0.45))
	b.focus_mode = Control.FOCUS_NONE
	root.add_child(b)
	return b

func _mt_color(mt: int) -> Color:
	if mt > MT_LIMIT:
		return RED
	if mt >= 18:
		return YELLOW
	return GREEN

func update_state(s: Dictionary) -> void:
	for i in 2:
		var p: Dictionary = _panels[i]
		p.hp.text = "HP %d" % maxi(0, s.hp[i])
		p.mt.text = "MT %d / %d" % [s.mt[i], MT_LIMIT]
		p.mt.add_theme_color_override("font_color", _mt_color(s.mt[i]))
		p.bar.value = mini(s.mt[i], MT_LIMIT)
		p.fill.bg_color = _mt_color(s.mt[i])
		p.stats.text = "ATK %d  Броня %d  Щиты %d" % [s.atk[i], s.armor[i], s.shields[i]]
		p.res.text = ("Резонанс: " + s.resonance[i]) if s.resonance[i] != "" else ""
		p.stood.visible = s.stood[i] and s.phase == "duel"
		var active: bool = s.phase == "duel" and s.turn == i
		p.name.add_theme_color_override("font_color", GOLD if active else Color(0.75, 0.7, 0.6))
		p.panel.modulate = Color(1, 1, 1, 1.0 if active else 0.85)
	_btn_hit.disabled = not s.my_turn
	_btn_stand.disabled = not s.my_turn
	_status.text = s.status
	_status_bg.visible = s.status != ""
	var sz := _status_bg.get_combined_minimum_size()
	if s.phase == "game_over":   # итог матча — крупно по центру
		_status.add_theme_font_size_override("font_size", 40)
		sz = _status_bg.get_combined_minimum_size()
		_place(_status_bg, 0.5, 0.5, -sz * 0.5 + Vector2(0, -20), sz)
	else:                        # подсказки хода и итог боя — сверху по центру
		_status.add_theme_font_size_override("font_size", 22)
		sz = _status_bg.get_combined_minimum_size()
		_place(_status_bg, 0.5, 0, Vector2(-sz.x * 0.5, 12), sz)
	_btn_restart.visible = s.phase == "game_over"
