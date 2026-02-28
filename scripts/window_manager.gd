extends Node

const BASE_VIEWPORT_SIZE := Vector2i(640, 360)

var _window_props_cached := false
var _has_content_scale_mode := false
var _has_content_scale_aspect := false
var _has_content_scale_size := false
var _has_content_scale_factor := false

var _viewport_props_cached := false
var _has_canvas_item_default_texture_filter := false


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	set_process_unhandled_input(true)

	_cache_window_props()
	_cache_viewport_props()


	_apply_display_defaults()
	call_deferred("_apply_display_defaults")

	var window := get_window()
	if window != null and window.has_signal("size_changed"):
		window.size_changed.connect(_on_window_size_changed)


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("toggle_fullscreen"):
		_toggle_fullscreen()
		get_viewport().set_input_as_handled()


func _toggle_fullscreen() -> void:
	var window := get_window()
	if window == null:
		return

	var mode: int = int(window.mode)
	var is_fullscreen := mode == Window.MODE_FULLSCREEN or mode == Window.MODE_EXCLUSIVE_FULLSCREEN
	if is_fullscreen:
		window.mode = Window.MODE_WINDOWED
		window.size = Vector2i(1280, 720)
	else:
		window.mode = Window.MODE_EXCLUSIVE_FULLSCREEN

	_apply_content_scaling()


func _on_window_size_changed() -> void:

	_apply_content_scaling()


func _apply_display_defaults() -> void:
	var window := get_window()
	if window == null:
		return


	window.mode = Window.MODE_EXCLUSIVE_FULLSCREEN

	_apply_content_scaling()
	_apply_pixel_filter_defaults()


func _apply_content_scaling() -> void:
	var window := get_window()
	if window == null:
		return

	if _has_content_scale_mode:
		window.content_scale_mode = Window.CONTENT_SCALE_MODE_CANVAS_ITEMS
	if _has_content_scale_aspect:
		window.content_scale_aspect = Window.CONTENT_SCALE_ASPECT_EXPAND
	if _has_content_scale_size:
		window.content_scale_size = BASE_VIEWPORT_SIZE
	if _has_content_scale_factor:
		window.content_scale_factor = 1.0


func _apply_pixel_filter_defaults() -> void:
	var vp := get_viewport()
	if vp == null:
		return
	if _has_canvas_item_default_texture_filter:
		vp.canvas_item_default_texture_filter = Viewport.DEFAULT_CANVAS_ITEM_TEXTURE_FILTER_NEAREST


func _cache_window_props() -> void:
	if _window_props_cached:
		return
	_window_props_cached = true

	var window := get_window()
	if window == null:
		return

	var props := {}
	for p in window.get_property_list():
		props[p.name] = true

	_has_content_scale_mode = props.has("content_scale_mode")
	_has_content_scale_aspect = props.has("content_scale_aspect")
	_has_content_scale_size = props.has("content_scale_size")
	_has_content_scale_factor = props.has("content_scale_factor")


func _cache_viewport_props() -> void:
	if _viewport_props_cached:
		return
	_viewport_props_cached = true

	var vp := get_viewport()
	if vp == null:
		return

	var props := {}
	for p in vp.get_property_list():
		props[p.name] = true
	_has_canvas_item_default_texture_filter = props.has("canvas_item_default_texture_filter")

