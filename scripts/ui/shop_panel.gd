@tool
class_name KSShopPanel
extends Control

signal closed
signal item_selected(item_id: StringName)

const SHOP_ROW_SCENE := preload("res://scenes/ui/shop/shop_row.tscn")
const PNG_LOADER := preload("res://scripts/utils/png_texture_loader.gd")
const FRAME_BG_PATH := "res://assets/textures/shop/shopframe.png"
const FRAME_TALL_SOURCE_PATH := "res://assets/textures/shop/shopframe_tall_source.png"
const ROW_BG_PATH := "res://assets/textures/shop/shoprow.png"
const UI_FONT_PATH := "res://assets/fonts/tiny5/Tiny5-Regular.ttf"
const TEXT_COLOR := Color(0.18, 0.11, 0.07, 1.0)
const TITLE_COLOR := Color(0.95, 0.80, 0.24, 1.0)
const TITLE_OUTLINE_COLOR := Color(0.22, 0.12, 0.05, 1.0)

static var _cached_font: Font

@export var frame_margin_px := 0.0
@export var max_integer_scale := 2
@export var max_screen_scale := 2

@onready var dimmer: ColorRect = $Dimmer
@onready var frame_root: Control = $FrameRoot
@onready var frame_bg: TextureRect = $FrameRoot/Background
@onready var scroll: ScrollContainer = $FrameRoot/Scroll
@onready var rows_root: VBoxContainer = $FrameRoot/Scroll/Rows
@onready var header_strip: TextureRect = $FrameRoot/HeaderStrip
@onready var footer_strip: TextureRect = $FrameRoot/FooterStrip
@onready var title_label: Label = $FrameRoot/Title
@onready var hint_label: Label = $Hint

var _items: Array[Dictionary] = []
var _scroll_tween

@export var wheel_scroll_step_px := 36
@export var scroll_anim_time := 0.14
@export var scrollbar_width_px := 10
@export var frame_target_base_height := 450
@export var frame_min_base_height := 300
@export var frame_keep_top_px := 190
@export var scroll_bottom_inset_px := 50

var _frame_src_image: Image
var _frame_cached_height := 0
var _frame_cached_texture: Texture2D
var _row_strip_texture_top: Texture2D
var _row_strip_texture_bottom: Texture2D


func _ready() -> void:
	visible = false
	dimmer.set_anchors_preset(Control.PRESET_FULL_RECT)
	hint_label.visible = true
	frame_bg.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST

	rows_root.add_theme_constant_override("separation", -3)
	_setup_header_strip()
	if scroll != null:
		scroll.gui_input.connect(_on_scroll_gui_input)
		_style_scrollbar()
	_apply_style()


func _apply_style() -> void:
	var font := _load_ui_font()
	if title_label != null:

		var ls := LabelSettings.new()
		if font != null:
			ls.font = font
		ls.font_color = TITLE_COLOR
		ls.font_size = 28
		ls.outline_color = TITLE_OUTLINE_COLOR
		ls.outline_size = 8
		ls.shadow_color = Color(0.0, 0.0, 0.0, 0.35)
		ls.shadow_offset = Vector2(1, 1)
		title_label.label_settings = ls
	if hint_label != null:
		if font != null:
			hint_label.add_theme_font_override("font", font)
		hint_label.add_theme_color_override("font_color", Color(1, 1, 1, 0.9))
		hint_label.add_theme_font_size_override("font_size", 10)

func _setup_header_strip() -> void:
	if header_strip == null:
		return
	header_strip.mouse_filter = Control.MOUSE_FILTER_IGNORE
	header_strip.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	header_strip.z_index = 5
	header_strip.stretch_mode = TextureRect.STRETCH_SCALE
	_setup_footer_strip()
	_ensure_row_strip_textures()
	header_strip.texture = _row_strip_texture_top


func _setup_footer_strip() -> void:
	if footer_strip == null:
		return
	footer_strip.mouse_filter = Control.MOUSE_FILTER_IGNORE
	footer_strip.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	footer_strip.z_index = 5
	footer_strip.stretch_mode = TextureRect.STRETCH_SCALE


func _ensure_row_strip_textures() -> void:
	if _row_strip_texture_top != null and _row_strip_texture_bottom != null:
		return
	var row_tex: Texture2D = PNG_LOADER.load_texture(ROW_BG_PATH)
	if row_tex == null:
		return
	var img := row_tex.get_image()
	if img == null:
		return
	var w := img.get_width()
	var h := img.get_height()
	if w <= 0 or h <= 0:
		return


	var strip_h := mini(3, h)
	var strip_top := Image.create(w, strip_h, false, Image.FORMAT_RGBA8)
	strip_top.blit_rect(img, Rect2i(0, 0, w, strip_h), Vector2i(0, 0))
	_row_strip_texture_top = ImageTexture.create_from_image(strip_top)


	var strip_bottom := Image.create(w, strip_h, false, Image.FORMAT_RGBA8)
	strip_bottom.blit_rect(img, Rect2i(0, h - strip_h, w, strip_h), Vector2i(0, 0))
	_row_strip_texture_bottom = ImageTexture.create_from_image(strip_bottom)

func _load_frame_source_image() -> Image:
	if _frame_src_image != null:
		return _frame_src_image

	var tex: Texture2D = PNG_LOADER.load_texture(FRAME_TALL_SOURCE_PATH)
	if tex == null:
		tex = PNG_LOADER.load_texture(FRAME_BG_PATH)
	if tex == null:
		return null

	var img: Image = tex.get_image()
	_frame_src_image = img
	return _frame_src_image


func _ensure_frame_texture_for_height(target_h: int) -> void:
	if frame_bg == null:
		return
	if target_h == _frame_cached_height and _frame_cached_texture != null:
		frame_bg.texture = _frame_cached_texture
		return

	var src := _load_frame_source_image()
	if src == null:
		frame_bg.texture = PNG_LOADER.load_texture(FRAME_BG_PATH)
		return

	var w := src.get_width()
	var h := src.get_height()
	if w <= 0 or h <= 0:
		return

	target_h = clampi(target_h, 64, h)

	var keep_top := clampi(frame_keep_top_px, 1, target_h - 1)
	var keep_bottom := target_h - keep_top
	var bottom_start := h - keep_bottom

	var out := Image.create(w, target_h, false, src.get_format())
	out.blit_rect(src, Rect2i(0, 0, w, keep_top), Vector2i(0, 0))
	out.blit_rect(src, Rect2i(0, bottom_start, w, keep_bottom), Vector2i(0, keep_top))

	var tex := ImageTexture.create_from_image(out)
	_frame_cached_height = target_h
	_frame_cached_texture = tex
	frame_bg.texture = tex


func _style_scrollbar() -> void:
	if scroll == null:
		return
	var vsb := scroll.get_v_scroll_bar()
	if vsb == null:
		return

	vsb.custom_minimum_size = Vector2(maxf(6.0, float(scrollbar_width_px)), 0.0)


	var track := StyleBoxFlat.new()
	track.bg_color = Color(0.22, 0.13, 0.08, 0.55)
	track.border_width_left = 1
	track.border_width_top = 1
	track.border_width_right = 1
	track.border_width_bottom = 1
	track.border_color = Color(0.10, 0.06, 0.03, 0.8)
	track.corner_radius_top_left = 2
	track.corner_radius_top_right = 2
	track.corner_radius_bottom_left = 2
	track.corner_radius_bottom_right = 2

	var grab := StyleBoxFlat.new()
	grab.bg_color = Color(0.55, 0.34, 0.18, 0.95)
	grab.border_width_left = 1
	grab.border_width_top = 1
	grab.border_width_right = 1
	grab.border_width_bottom = 1
	grab.border_color = Color(0.12, 0.07, 0.03, 0.85)
	grab.corner_radius_top_left = 2
	grab.corner_radius_top_right = 2
	grab.corner_radius_bottom_left = 2
	grab.corner_radius_bottom_right = 2

	var grab_hi := grab.duplicate()
	(grab_hi as StyleBoxFlat).bg_color = Color(0.65, 0.41, 0.22, 0.98)
	var grab_pressed := grab.duplicate()
	(grab_pressed as StyleBoxFlat).bg_color = Color(0.44, 0.27, 0.14, 0.98)

	vsb.add_theme_stylebox_override("scroll", track)
	vsb.add_theme_stylebox_override("grabber", grab)
	vsb.add_theme_stylebox_override("grabber_highlight", grab_hi)
	vsb.add_theme_stylebox_override("grabber_pressed", grab_pressed)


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


func open_shop(items: Array[Dictionary]) -> void:
	_items = items.duplicate(true)
	visible = true
	_populate()
	_layout_to_viewport()
	call_deferred("_resize_rows_to_fit")


func close_shop() -> void:
	if not visible:
		return
	visible = false
	closed.emit()


func is_open() -> bool:
	return visible


func _unhandled_input(event: InputEvent) -> void:
	if not visible:
		return
	if event.is_action_pressed("pause"):
		close_shop()


func _on_scroll_gui_input(event: InputEvent) -> void:
	if not visible or scroll == null:
		return
	if not (event is InputEventMouseButton):
		return
	var mb := event as InputEventMouseButton
	if not mb.pressed:
		return

	var direction := 0
	if mb.button_index == MOUSE_BUTTON_WHEEL_UP:
		direction = -1
	elif mb.button_index == MOUSE_BUTTON_WHEEL_DOWN:
		direction = 1
	else:
		return

	var step := maxi(1, int(wheel_scroll_step_px))
	var max_v := 0
	var vsb := scroll.get_v_scroll_bar()
	if vsb != null:
		max_v = int(vsb.max_value)
	var target := clampi(scroll.scroll_vertical + direction * step, 0, max_v)
	_scroll_to(target)
	scroll.accept_event()


func _scroll_to(target: int) -> void:
	if scroll == null:
		return
	if _scroll_tween != null:
		_scroll_tween.kill()
	_scroll_tween = create_tween()
	_scroll_tween.set_trans(Tween.TRANS_SINE)
	_scroll_tween.set_ease(Tween.EASE_OUT)
	_scroll_tween.tween_property(scroll, "scroll_vertical", target, maxf(0.01, float(scroll_anim_time)))


func _notification(what: int) -> void:
	if what == NOTIFICATION_RESIZED and visible:
		_layout_to_viewport()


func _layout_to_viewport() -> void:
	var vp := get_viewport_rect().size
	var usable_h: int = int(maxf(1.0, vp.y - frame_margin_px * 2.0))
	var desired_h := clampi(frame_target_base_height, frame_min_base_height, usable_h)
	_ensure_frame_texture_for_height(desired_h)

	var tex: Texture2D = frame_bg.texture
	if tex == null:
		tex = PNG_LOADER.load_texture(FRAME_BG_PATH)
		frame_bg.texture = tex
		return

	var base := Vector2(tex.get_width(), tex.get_height())
	if base.x <= 0.0 or base.y <= 0.0:
		return


	frame_root.position = Vector2.ZERO
	frame_root.size = base
	frame_bg.size = base
	if scroll != null:
		scroll.clip_contents = true
		scroll.offset_bottom = base.y - float(scroll_bottom_inset_px)
		if header_strip != null:

			header_strip.offset_left = scroll.offset_left
			header_strip.offset_right = scroll.offset_right
			header_strip.offset_top = scroll.offset_top
			header_strip.offset_bottom = scroll.offset_top + 3.0
			if header_strip.texture == null:
				_ensure_row_strip_textures()
				header_strip.texture = _row_strip_texture_top
		if footer_strip != null:

			footer_strip.offset_left = scroll.offset_left
			footer_strip.offset_right = scroll.offset_right
			footer_strip.offset_bottom = scroll.offset_bottom
			footer_strip.offset_top = scroll.offset_bottom - 3.0
			if footer_strip.texture == null:
				_ensure_row_strip_textures()
				footer_strip.texture = _row_strip_texture_bottom

	var usable := Vector2(maxf(1.0, vp.x - frame_margin_px * 2.0), maxf(1.0, vp.y - frame_margin_px * 2.0))
	var max_scale_x := int(floor(usable.x / base.x))
	var max_scale_y := int(floor(usable.y / base.y))
	var s := maxi(1, mini(max_scale_x, max_scale_y))
	s = clampi(s, 1, max_integer_scale)


	var win := DisplayServer.window_get_size()
	var g := maxi(1, int(round(float(win.x) / maxf(1.0, vp.x))))
	var target := clampi(max_screen_scale, 1, g)
	var screen_factor := float(target) / float(g)

	var ui_scale := float(s) * screen_factor
	frame_root.scale = Vector2(ui_scale, ui_scale)

	var scaled := base * ui_scale
	frame_root.position = Vector2(round((vp.x - scaled.x) * 0.5), round((vp.y - scaled.y) * 0.5))
	call_deferred("_resize_rows_to_fit")


func _resize_rows_to_fit() -> void:
	if rows_root == null:
		return
	if scroll == null:
		return

	var target_width := scroll.size.x
	var vsb := scroll.get_v_scroll_bar()
	if vsb != null and vsb.visible:
		target_width = maxf(1.0, target_width - vsb.size.x)

	for child in rows_root.get_children():
		if not (child is Control):
			continue
		var row_wrap := child as Control
		row_wrap.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row_wrap.custom_minimum_size = Vector2(target_width, row_wrap.custom_minimum_size.y)
		row_wrap.size = Vector2(target_width, row_wrap.size.y)

		var inner := row_wrap.get_child(0) if row_wrap.get_child_count() > 0 else null
		if not (inner is Control):
			continue
		var row := inner as Control
		var base_size := row.custom_minimum_size
		if base_size.x <= 0.0:
			base_size = row.size
		if base_size.x <= 0.0 or base_size.y <= 0.0:
			continue

		var scale_x := target_width / base_size.x
		row.scale = Vector2(scale_x, scale_x)
		row.position = Vector2.ZERO
		row_wrap.custom_minimum_size = Vector2(target_width, base_size.y * scale_x)
		row_wrap.size = row_wrap.custom_minimum_size


func _populate() -> void:
	for child in rows_root.get_children():
		child.queue_free()

	title_label.text = "UPGRADES"

	for it in _items:
		var row := SHOP_ROW_SCENE.instantiate()
		var display_name := str(it.get("name", "Upgrade"))
		var cost := int(it.get("cost", 0))
		var icon: Texture2D = it.get("icon", null)
		var id := StringName(str(it.get("id", display_name)))
		if row.has_method("configure"):
			row.call("configure", display_name, cost, icon, id)
		if row.has_signal("activated"):
			row.connect("activated", _on_row_activated)


		var row_wrap := Control.new()
		row_wrap.name = "RowWrap"
		row_wrap.mouse_filter = Control.MOUSE_FILTER_IGNORE
		row_wrap.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row_wrap.custom_minimum_size = (row as Control).custom_minimum_size
		row_wrap.add_child(row)
		(row as Control).position = Vector2.ZERO
		(row as Control).scale = Vector2.ONE
		rows_root.add_child(row_wrap)


	if rows_root.get_child_count() > 0:
		var first_wrap := rows_root.get_child(0)
		if first_wrap is Control and (first_wrap as Control).get_child_count() > 0:
			var first := (first_wrap as Control).get_child(0)
			if first is Control:
				(first as Control).grab_focus()


func _on_row_activated(id: StringName) -> void:
	item_selected.emit(id)
