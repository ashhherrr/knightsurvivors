@tool
class_name KSDialogueBox
extends Control

signal continued
signal choice_selected(choice_id: StringName)
signal closed

const PNG_LOADER := preload("res://scripts/utils/png_texture_loader.gd")
const DIALOGUE_BG_PATH := "res://assets/textures/blankdialoguebox.png"
const UI_FONT_PATH := "res://assets/fonts/silkscreen/Silkscreen-Regular.ttf"
const DIALOGUE_COLOR := Color(0.17, 0.10, 0.06, 1.0)
const CHOICE_COLOR := Color(0.10, 0.18, 0.12, 1.0)
const CHOICE_SELECTED_COLOR := Color(0.42, 0.28, 0.08, 1.0)
const DIALOGUE_SIZE := 4
const CHOICE_SIZE := 4

static var _cached_font: Font

var _pixel_scale := 3

@export var portrait_slot_pos := Vector2(89, 21)
@export var portrait_slot_size := Vector2(22, 22)
@export var text_rect_pos := Vector2(18, 15)
@export var text_rect_size := Vector2(68, 24)
@export var choices_rect_pos := Vector2(28, 38)
@export var choices_rect_size := Vector2(58, 27)

@onready var background: TextureRect = $Background
@onready var portrait: TextureRect = $Portrait
@onready var text_label: RichTextLabel = $Text
@onready var choices_root: VBoxContainer = $Choices
@onready var continue_hint: Label = $ContinueHint

var _choice_ids: Array[StringName] = []
var _choice_labels: Array[Label] = []
var _choice_index := 0


func _ready() -> void:
	_apply_layout()
	background.texture = PNG_LOADER.load_texture(DIALOGUE_BG_PATH)
	background.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	portrait.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	choices_root.add_theme_constant_override("separation", -1)
	_apply_text_style()
	visible = false


func apply_layout() -> void:
	_apply_layout()

func set_pixel_scale(pixel_scale: int) -> void:
	_pixel_scale = maxi(1, pixel_scale)
	_apply_layout()
	_apply_text_style()


func _apply_text_style() -> void:
	var font := _load_ui_font()
	var s := maxi(1, _pixel_scale)
	if text_label != null:
		if font != null:
			text_label.add_theme_font_override("normal_font", font)
		text_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		if text_label.has_method("set_use_bbcode"):
			text_label.call("set_use_bbcode", false)
		text_label.add_theme_font_size_override("normal_font_size", DIALOGUE_SIZE * s)
		text_label.add_theme_color_override("default_color", DIALOGUE_COLOR)

		text_label.add_theme_constant_override("glyph_spacing", 0)
		text_label.add_theme_constant_override("line_separation", 0)
		text_label.clip_contents = true

	if continue_hint != null:
		if font != null:
			continue_hint.add_theme_font_override("font", font)
		continue_hint.add_theme_font_size_override("font_size", CHOICE_SIZE * s)
		continue_hint.add_theme_color_override("font_color", DIALOGUE_COLOR)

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

		font_file.set("hinting", TextServer.HINTING_LIGHT)
	if props.has("subpixel_positioning"):
		font_file.set("subpixel_positioning", TextServer.SUBPIXEL_POSITIONING_DISABLED)

	if props.has("extra_spacing_glyph"):
		font_file.set("extra_spacing_glyph", 0)
	if props.has("extra_spacing_space"):
		font_file.set("extra_spacing_space", 0)
	if props.has("spacing_glyph"):
		font_file.set("spacing_glyph", 0)
	if props.has("disable_embedded_bitmaps"):
		font_file.set("disable_embedded_bitmaps", false)


func open_dialogue(text: String, portrait_texture: Texture2D = null, choices: Array = []) -> void:
	visible = true
	text_label.text = text
	portrait.texture = portrait_texture
	_set_choices(choices)
	_choice_index = 0
	_update_choice_visuals()
	continue_hint.visible = choices.is_empty()


func close_dialogue() -> void:
	if not visible:
		return
	visible = false
	_emit_closed()


func is_open() -> bool:
	return visible


func _unhandled_input(event: InputEvent) -> void:
	if not visible:
		return

	if event.is_action_pressed("pause"):
		close_dialogue()
		return

	if _choice_ids.is_empty():
		if event.is_action_pressed("interact"):
			continued.emit()
			close_dialogue()
		return

	if event.is_action_pressed("move_up"):
		_choice_index = (_choice_index - 1 + _choice_ids.size()) % _choice_ids.size()
		_update_choice_visuals()
		return

	if event.is_action_pressed("move_down"):
		_choice_index = (_choice_index + 1) % _choice_ids.size()
		_update_choice_visuals()
		return

	if event.is_action_pressed("interact"):
		var id := _choice_ids[_choice_index]
		choice_selected.emit(id)
		close_dialogue()


func _apply_layout() -> void:
	var s := float(maxi(1, _pixel_scale))
	custom_minimum_size = Vector2(128, 64) * s
	size = custom_minimum_size

	portrait.offset_left = portrait_slot_pos.x * s
	portrait.offset_top = portrait_slot_pos.y * s
	portrait.offset_right = (portrait_slot_pos.x + portrait_slot_size.x) * s
	portrait.offset_bottom = (portrait_slot_pos.y + portrait_slot_size.y) * s

	text_label.offset_left = text_rect_pos.x * s
	text_label.offset_top = text_rect_pos.y * s
	text_label.offset_right = (text_rect_pos.x + text_rect_size.x) * s
	text_label.offset_bottom = (text_rect_pos.y + text_rect_size.y) * s

	choices_root.offset_left = choices_rect_pos.x * s
	choices_root.offset_top = choices_rect_pos.y * s
	choices_root.offset_right = (choices_rect_pos.x + choices_rect_size.x) * s
	choices_root.offset_bottom = (choices_rect_pos.y + choices_rect_size.y) * s


	var hint_top := portrait.offset_bottom + 3.0 * s
	continue_hint.offset_left = portrait.offset_left
	continue_hint.offset_right = portrait.offset_right
	continue_hint.offset_top = hint_top
	continue_hint.offset_bottom = hint_top + 14.0 * s
	continue_hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	continue_hint.vertical_alignment = VERTICAL_ALIGNMENT_CENTER


func _set_choices(choices: Array) -> void:
	_choice_ids.clear()
	_choice_labels.clear()

	for child in choices_root.get_children():
		child.queue_free()

	if choices.is_empty():
		choices_root.visible = false
		return

	choices_root.visible = true
	choices_root.clip_contents = true
	for c in choices:
		if not (c is Dictionary):
			continue
		var c_dict: Dictionary = c
		var label := Label.new()
		label.autowrap_mode = TextServer.AUTOWRAP_OFF
		var font := _load_ui_font()
		if font != null:
			label.add_theme_font_override("font", font)
		label.add_theme_font_size_override("font_size", CHOICE_SIZE * maxi(1, _pixel_scale))
		label.add_theme_color_override("font_color", CHOICE_COLOR)
		label.clip_text = true
		var base_text := str(c_dict.get("text", ""))
		label.text = base_text
		label.set_meta("base_text", base_text)
		choices_root.add_child(label)
		_choice_labels.append(label)

		var id_val = c_dict.get("id", label.text)
		var id := StringName(str(id_val))
		_choice_ids.append(id)


func _update_choice_visuals() -> void:
	for i in range(_choice_labels.size()):
		var base_text: String = str(_choice_labels[i].get_meta("base_text", _choice_labels[i].text))
		var prefix := "> " if i == _choice_index else "  "
		_choice_labels[i].text = prefix + base_text
		_choice_labels[i].add_theme_color_override(
			"font_color",
			CHOICE_SELECTED_COLOR if i == _choice_index else CHOICE_COLOR
		)


func _emit_closed() -> void:
	closed.emit()
