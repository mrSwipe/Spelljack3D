## 3D-карта Spelljack.
##
## Узлы (scenes/card.tscn):
##   Card (Node3D, этот скрипт) — позиция и масштаб на столе; Card лежит
##   плашмя: Body повёрнут на −90° по X, лицо карты смотрит вверх.
##     Body/Flip — поворот по Y на 180° переворачивает карту рубашкой вверх
##       Face (QuadMesh, текстура frame_<стихия>_<вид>.png), Back (рубашка),
##       LabelMT, LabelName, LabelStat (ATK или прочность), LabelDesc (текст заклинания)
##
## Размер карты 0.9 x 1.254 м; координаты надписей заданы в «пикселях карты»
## 112x156 — как в tools/gen_card_art.py.
extends Node3D

const CARD_W := 0.9
const PX := CARD_W / 112.0           ## метров в одном «пикселе карты»
const LABEL_PIXEL_SIZE := 0.002      ## pixel_size всех Label3D
const NAME_MAX_W := 98.0 * PX        ## ширина плашки имени
const DESC_MAX_W := 88.0 * PX        ## ширина поля текста заклинания
const TEXTURE_DIR := "res://assets/cards/"

const COLOR_DARK := Color(0.11, 0.13, 0.19)
const COLOR_MT := Color(0.24, 0.16, 0.02)
const OUTLINE_ATK := Color(0.35, 0.05, 0.05)
const OUTLINE_DEF := Color(0.05, 0.15, 0.35)

@onready var flip_node: Node3D = $Body/Flip
@onready var face: MeshInstance3D = $Body/Flip/Face
@onready var label_mt: Label3D = $Body/Flip/LabelMT
@onready var label_name: Label3D = $Body/Flip/LabelName
@onready var label_stat: Label3D = $Body/Flip/LabelStat
@onready var label_desc: Label3D = $Body/Flip/LabelDesc

var card: Dictionary = {}    ## данные карты из логики (только для отображения)
var face_up := false
var _move_tween: Tween
var _flip_tween: Tween
var _scale_tween: Tween

static var _texture_cache := {}

static func _texture(name: String) -> Texture2D:
	if not _texture_cache.has(name):
		_texture_cache[name] = load(TEXTURE_DIR + name + ".png")
	return _texture_cache[name]

func _ready() -> void:
	flip_node.rotation.y = PI   # из колоды карта приходит рубашкой вверх
	face_up = false

## Заполнить карту данными: { name, mt, atk, def, kind, element, effect?, desc? }.
## Повторный вызов обновляет текст (MT и прочность меняются по ходу игры).
func set_card(data: Dictionary, desc: String = "") -> void:
	card = data
	var mat := StandardMaterial3D.new()
	mat.albedo_texture = _texture("frame_%s_%s" % [data.element, data.kind])
	mat.roughness = 0.85
	mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	face.material_override = mat
	label_mt.text = str(data.mt)
	label_name.text = data.name
	match data.kind:
		"attack":
			label_stat.text = str(data.atk)
			label_stat.outline_modulate = OUTLINE_ATK
			label_stat.visible = true
			label_desc.visible = false
		"defense":
			label_stat.text = str(data.def)
			label_stat.outline_modulate = OUTLINE_DEF
			label_stat.visible = true
			label_desc.visible = false
		_:
			label_stat.visible = false
			label_desc.text = desc
			label_desc.visible = true
	_fit(label_name, NAME_MAX_W)
	_fit(label_desc, DESC_MAX_W)

## Ужать надпись, если она шире плашки (меряем самую широкую строку).
func _fit(label: Label3D, max_w: float) -> void:
	var font: Font = label.font if label.font else ThemeDB.fallback_font
	var widest := 0.0
	for line in label.text.split("\n"):
		widest = maxf(widest, font.get_string_size(line, HORIZONTAL_ALIGNMENT_LEFT, -1, label.font_size).x)
	var w := widest * label.pixel_size
	var k := max_w / w if w > max_w else 1.0
	label.scale = Vector3(k, k, 1.0)

## Плавно переместить карту в точку (мировые координаты).
func move_to(target: Vector3, duration := 0.35) -> void:
	if _move_tween:
		_move_tween.kill()
	_move_tween = create_tween().set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	# лёгкая дуга: карта приподнимается над столом в полёте
	var mid := (global_position + target) * 0.5 + Vector3(0, 0.35, 0)
	_move_tween.tween_property(self, "global_position", mid, duration * 0.5)
	_move_tween.tween_property(self, "global_position", target, duration * 0.5)

## Повернуть карту нужной стороной (с анимацией переворота).
func set_face(up: bool, duration := 0.3) -> void:
	if up == face_up and not (_flip_tween and _flip_tween.is_running()):
		return
	face_up = up
	if _flip_tween:
		_flip_tween.kill()
	_flip_tween = create_tween().set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	_flip_tween.tween_property(flip_node, "rotation:y", 0.0 if up else PI, duration)

func scale_to(s: float, duration := 0.25) -> void:
	if _scale_tween:
		_scale_tween.kill()
	_scale_tween = create_tween().set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	_scale_tween.tween_property(self, "scale", Vector3.ONE * s, duration)

## Короткий «удар»: карта подпрыгивает (атака в бою, срабатывание заклинания).
func pulse() -> void:
	var t := create_tween()
	var base := scale
	t.tween_property(self, "scale", base * 1.12, 0.1)
	t.tween_property(self, "scale", base, 0.15)
