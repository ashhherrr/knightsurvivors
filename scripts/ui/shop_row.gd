@tool
class_name KSShopRow
extends Button

signal activated(item_id: StringName)

const PNG_LOADER := preload("res://scripts/utils/png_texture_loader.gd")
const ROW_BG_PATH := "res://assets/textures/shop/shoprow.png"
const UI_FONT_PATH := "res://assets/fonts/tiny5/Tiny5-Regular.ttf"
const OUTLINE_SHADER := preload("res://shaders/sprite_outline.gdshader")
const TEXT_COLOR := Color(0.18, 0.11, 0.07, 1.0)
const TEXT_OUTLINE_COLOR := Color(0.96, 0.85, 0.70, 0.65)

@export var item_id: StringName = &""

@onready var icon_rect: TextureRect = $Icon
@onready var name_label: Label = $Name
@onready var cost_label: Label = $Cost
@onready var background: TextureRect = $Background

static var _cached_font: Font
static var _cached_icon_outline_material: ShaderMaterial


func _ready() -> void:
	flat = true
	focus_mode = Control.FOCUS_ALL
	pressed.connect(_on_pressed)
	background.texture = PNG_LOADER.load_texture(ROW_BG_PATH)
	background.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	if icon_rect != null:
		icon_rect.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		icon_rect.material = _get_icon_outline_material()
	_sync_size_to_background()
	_apply_style()

static func _get_icon_outline_material() -> ShaderMaterial:
	if _cached_icon_outline_material != null:
		return _cached_icon_outline_material
	var mat := ShaderMaterial.new()
	mat.shader = OUTLINE_SHADER
	mat.set_shader_parameter("outline_color", Color(0.10, 0.07, 0.04, 1.0))
	mat.set_shader_parameter("thickness_px", 1.0)
	mat.set_shader_parameter("alpha_threshold", 0.05)
	_cached_icon_outline_material = mat
	return _cached_icon_outline_material

func _sync_size_to_background() -> void:
	if background == null:
		return
	var tex := background.texture
	if tex == null:
		return
	var target := Vector2(tex.get_width(), tex.get_height())
	if target.x <= 0.0 or target.y <= 0.0:
		return
	custom_minimum_size = target
	size = target


func _apply_style() -> void:
	var font := _load_ui_font()
	if name_label != null:
		if font != null:
			name_label.add_theme_font_override("font", font)
		name_label.add_theme_color_override("font_color", TEXT_COLOR)
		name_label.add_theme_font_size_override("font_size", 16)
		name_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		name_label.max_lines_visible = 2
		name_label.clip_text = true
		name_label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		name_label.add_theme_color_override("font_outline_color", TEXT_OUTLINE_COLOR)
		name_label.add_theme_constant_override("outline_size", 2)
		name_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		name_label.add_theme_constant_override("line_spacing", -2)
	if cost_label != null:
		if font != null:
			cost_label.add_theme_font_override("font", font)
		cost_label.add_theme_color_override("font_color", TEXT_COLOR)
		cost_label.add_theme_font_size_override("font_size", 14)
		cost_label.clip_text = true
		cost_label.add_theme_color_override("font_outline_color", TEXT_OUTLINE_COLOR)
		cost_label.add_theme_constant_override("outline_size", 2)
		cost_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		cost_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER


static func _load_ui_font() -> Font:
	if _cached_font != null:
		return _cached_font
	if not FileAccess.file_exists(UI_FONT_PATH):
		return null

	var font_file := FontFile.new()

	if font_file.has_method("load_dynamic_font"):
		var err_dyn: int = int(font_file.call("load_dynamic_font", UI_FONT_PATH))
		if err_dyn == OK:
			_configure_font_file(font_file)
			_cached_font = font_file
			return _cached_font

	if font_file.has_method("load"):
		var err: int = int(font_file.call("load", UI_FONT_PATH))
		if err == OK:
			_configure_font_file(font_file)
			_cached_font = font_file
			return _cached_font

	return null


static func _configure_font_file(font_file: FontFile) -> void:
	if font_file == null:
		return

	var props := {}
	for p in font_file.get_property_list():
		props[p.name] = true

	if props.has("antialiasing"):
		font_file.set("antialiasing", TextServer.FONT_ANTIALIASING_NONE)
	if props.has("hinting"):
		font_file.set("hinting", TextServer.HINTING_NONE)
	if props.has("subpixel_positioning"):
		font_file.set("subpixel_positioning", TextServer.SUBPIXEL_POSITIONING_DISABLED)


func configure(display_name: String, cost: int, icon_texture: Texture2D = null, id: StringName = &"") -> void:
	if id != &"":
		item_id = id
	if name_label == null:
		name_label = get_node_or_null("Name") as Label
	if cost_label == null:
		cost_label = get_node_or_null("Cost") as Label
	if icon_rect == null:
		icon_rect = get_node_or_null("Icon") as TextureRect
	if name_label != null:
		name_label.text = display_name
	if cost_label != null:
		cost_label.text = str(cost)
	if icon_rect != null:
		icon_rect.texture = icon_texture


func _on_pressed() -> void:
	activated.emit(item_id)
