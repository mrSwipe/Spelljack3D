## HUD дуэли Spelljack 3D (CanvasLayer поверх 3D-сцены).
##
## Панели: герой слева внизу, враг слева вверху — имя, HP, MT с полосой
## (зелёный, жёлтый за 3 до лимита, красный — перебор), «ATK / Броня / Щиты»,
## метка STAND, строка резонанса и особенность героя / врага. Справа внизу —
## HIT / STAND, сверху по центру — строка статуса.
## Между боями — кнопки наград под картами (show_rewards); итог забега —
## панель с кнопкой (show_result).
##
## Вход: update_state({ hp, max_hp?, names?, limit?, mt_hidden?, traits?, stage?,
##        mt, atk, armor, shields, resonance, turn, stood, phase, status, my_turn })
##        — массивы по игрокам [игрок, враг].
## Кнопка «Меню» справа вверху (и Esc) — подтверждение выхода на главный экран;
## пока окно открыто, игра на паузе.
## Выход: сигналы hit_pressed, stand_pressed, reward_pressed(i), result_pressed, menu_pressed.
extends CanvasLayer

signal hit_pressed
signal stand_pressed
signal reward_pressed(index: int)   ## -1 — пропустить
signal result_pressed
signal menu_pressed      ## игрок подтвердил выход на главный экран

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
var _status: Label
var _status_bg: PanelContainer
var _battle_ui: Control         ## панели и кнопки боя (прячутся на экране награды)
var _reward_ui: Control
var _reward_buttons: Array = []
var _reward_text: Label
var _result: PanelContainer
var _result_title: Label
var _result_text: Label
var _result_button: Button
var _btn_menu: Button
var _confirm: PanelContainer
var _confirm_text: Label

func _ready() -> void:
	var top := Control.new()
	top.set_anchors_preset(Control.PRESET_FULL_RECT)
	top.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(top)
	var root := Control.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	top.add_child(root)
	_battle_ui = root
	_panels.append(_make_panel(root, "ВЫ", false))
	_panels.append(_make_panel(root, "ВРАГ", true))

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

	_build_rewards(top)
	_build_result(top)
	_build_menu(top)

## Кнопка «Меню» и окно подтверждения выхода. Работают и на паузе.
func _build_menu(top: Control) -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_btn_menu = _make_button(top, "Меню", Color(0.3, 0.32, 0.38))
	_btn_menu.add_theme_font_size_override("font_size", 20)
	_place(_btn_menu, 1, 0, Vector2(-132, 12), Vector2(118, 46))
	_btn_menu.pressed.connect(open_menu)
	var shade := ColorRect.new()
	shade.color = Color(0, 0, 0, 0.5)
	shade.set_anchors_preset(Control.PRESET_FULL_RECT)
	_confirm = PanelContainer.new()
	_confirm.add_theme_stylebox_override("panel", _box(Color(0.06, 0.06, 0.08, 0.95), 16, 28))
	var holder := Control.new()
	holder.set_anchors_preset(Control.PRESET_FULL_RECT)
	holder.visible = false
	top.add_child(holder)
	holder.add_child(shade)
	holder.add_child(_confirm)
	_place(_confirm, 0.5, 0.5, Vector2(-300, -130), Vector2(600, 260))
	var v := VBoxContainer.new()
	v.alignment = BoxContainer.ALIGNMENT_CENTER
	v.add_theme_constant_override("separation", 16)
	_confirm.add_child(v)
	var t := _label(v, "Выйти в главное меню?", 32, GOLD, FONT_BOLD)
	t.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_confirm_text = _label(v, "", 19, Color.WHITE)
	_confirm_text.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_confirm_text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_confirm_text.custom_minimum_size = Vector2(540, 0)
	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", 16)
	v.add_child(row)
	var stay := _make_button(row, "Продолжить бой", HIT_COLOR)
	stay.custom_minimum_size = Vector2(230, 56)
	stay.add_theme_font_size_override("font_size", 22)
	stay.pressed.connect(close_menu)
	var leave := _make_button(row, "Выйти", Color(0.7, 0.22, 0.2))
	leave.custom_minimum_size = Vector2(230, 56)
	leave.add_theme_font_size_override("font_size", 22)
	leave.pressed.connect(func():
		get_tree().paused = false
		menu_pressed.emit())
	_confirm.set_meta("holder", holder)

## Открыть окно выхода и поставить игру на паузу. text — что будет с прогрессом.
func open_menu(text := "") -> void:
	if _result.visible:   # итог уже на экране — там своя кнопка
		return
	if text == "":
		text = "Прогресс забега сохранён. Текущий бой при возвращении начнётся заново."
	_confirm_text.text = text
	_confirm.get_meta("holder").visible = true
	get_tree().paused = true

func close_menu() -> void:
	_confirm.get_meta("holder").visible = false
	get_tree().paused = false

func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_ESCAPE:
		if _confirm.get_meta("holder").visible:
			close_menu()
		else:
			open_menu()
		get_viewport().set_input_as_handled()

func _build_rewards(top: Control) -> void:
	_reward_ui = Control.new()
	_reward_ui.set_anchors_preset(Control.PRESET_FULL_RECT)
	_reward_ui.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_reward_ui.visible = false
	top.add_child(_reward_ui)
	var bg := PanelContainer.new()
	bg.add_theme_stylebox_override("panel", _box(Color(0, 0, 0, 0.55), 14, 16))
	bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_reward_ui.add_child(bg)
	_place(bg, 0.5, 0, Vector2(-430, 12), Vector2(860, 0))
	_reward_text = _label(bg, "", 22, Color.WHITE, FONT_SEMI)
	_reward_text.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_reward_text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	for k in 3:
		var b := _make_button(_reward_ui, "Взять", Color(0.2, 0.55, 0.3))
		b.add_theme_font_size_override("font_size", 22)
		b.pressed.connect(func(): reward_pressed.emit(k))
		_reward_buttons.append(b)
	var skip := _make_button(_reward_ui, "Пропустить", Color(0.35, 0.37, 0.42))
	skip.add_theme_font_size_override("font_size", 20)
	_place(skip, 1, 1, Vector2(-214, -70), Vector2(196, 52))
	skip.pressed.connect(func(): reward_pressed.emit(-1))

func _build_result(top: Control) -> void:
	_result = PanelContainer.new()
	_result.add_theme_stylebox_override("panel", _box(Color(0, 0, 0, 0.82), 16, 28))
	_result.visible = false
	top.add_child(_result)
	_place(_result, 0.5, 0.5, Vector2(-320, -140), Vector2(640, 280))
	var v := VBoxContainer.new()
	v.alignment = BoxContainer.ALIGNMENT_CENTER
	v.add_theme_constant_override("separation", 14)
	_result.add_child(v)
	_result_title = _label(v, "", 38, GOLD, FONT_BOLD)
	_result_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_result_text = _label(v, "", 20, Color.WHITE)
	_result_text.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_result_text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_result_text.custom_minimum_size = Vector2(560, 0)
	_result_button = _make_button(v, "", Color(0.25, 0.45, 0.85))
	_result_button.custom_minimum_size = Vector2(0, 58)
	_result_button.pressed.connect(func(): result_pressed.emit())

## Кнопки «Взять» под картами наград (экранные точки), текст сверху.
func show_rewards(points: Array, text: String) -> void:
	_battle_ui.visible = false
	_reward_ui.visible = true
	_reward_text.text = text
	for k in _reward_buttons.size():
		var b: Button = _reward_buttons[k]
		b.visible = k < points.size()
		if b.visible:
			var p: Vector2 = points[k]
			b.anchor_left = 0
			b.anchor_right = 0
			b.anchor_top = 0
			b.anchor_bottom = 0
			b.offset_left = p.x - 80
			b.offset_right = p.x + 80
			b.offset_top = p.y
			b.offset_bottom = p.y + 50

func hide_rewards() -> void:
	_reward_ui.visible = false
	_battle_ui.visible = true

## Итоговая панель (герой пал / кампания пройдена).
func show_result(title: String, text: String, button: String) -> void:
	_result_title.text = title
	_result_text.text = text
	_result_button.text = button
	_result.visible = true
	_status_bg.visible = false
	_btn_menu.visible = false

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
	var hp := _label(left, "HP 30", 30, Color.WHITE, FONT_BOLD)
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
	var trait_label := _label(root, "", 15, Color(0.85, 0.8, 1.0))
	trait_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	if top:
		_place(trait_label, 0, 0, Vector2(22, 134), Vector2(400, 44))
	else:   # растёт вверх от строки резонанса
		_place(trait_label, 0, 1, Vector2(22, -186), Vector2(640, 44))
		trait_label.vertical_alignment = VERTICAL_ALIGNMENT_BOTTOM
	trait_label.add_theme_constant_override("outline_size", 5)
	trait_label.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.85))
	return {"panel": panel, "name": name, "stood": stood, "hp": hp, "mt": mt, "bar": bar,
		"fill": fill, "stats": stats, "res": res, "trait": trait_label, "top": top}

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

func _mt_color(mt: int, limit: int) -> Color:
	if mt > limit:
		return RED
	if mt >= limit - 3:
		return YELLOW
	return GREEN

func update_state(s: Dictionary) -> void:
	for i in 2:
		var p: Dictionary = _panels[i]
		var limit: int = s.get("limit", [MT_LIMIT, MT_LIMIT])[i]
		var names: Array = s.get("names", ["", ""])
		if names[i] != "":
			var title: String = names[i].to_upper()
			if i == 1 and s.get("stage", "") != "":
				title += "  ·  " + s.stage
			p.name.text = title
		p.hp.text = "HP %d" % maxi(0, s.hp[i])
		if s.has("max_hp"):
			p.hp.text += " / %d" % s.max_hp[i]
		var hidden: bool = s.get("mt_hidden", [false, false])[i]
		p.mt.text = ("MT %d+? / %d" if hidden else "MT %d / %d") % [s.mt[i], limit]
		p.mt.add_theme_color_override("font_color", _mt_color(s.mt[i], limit))
		p.bar.max_value = limit
		p.bar.value = mini(s.mt[i], limit)
		p.fill.bg_color = _mt_color(s.mt[i], limit)
		var traits: Array = s.get("traits", ["", ""])
		p.trait.text = traits[i]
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
	if _result.visible:
		_status_bg.visible = false
