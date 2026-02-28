class_name KSPlayer
extends CharacterBody2D

@export var move_speed: float = 140.0
@export var input_enabled: bool = true

const PLAYER_TEXTURE_DIR := "res://assets/characters/basic_knight/"
const OUTLINE_SHADER := preload("res://shaders/sprite_outline.gdshader")


const PLAYER_CANVAS_SOURCE_PX := 80.0
const PLAYER_CANVAS_TARGET_PX := 96.0
const OPAQUE_ALPHA_THRESHOLD := 0.05
const PNG_LOADER := preload("res://scripts/utils/png_texture_loader.gd")
const SEQ_LOADER := preload("res://scripts/utils/frame_sequence_loader.gd")
const ANIM_DIR := PLAYER_TEXTURE_DIR + "anim/"
const ANIM_FPS_IDLE := 2.0
const ANIM_FPS_WALK := 10.0
const INPUT_DEADZONE := 0.22
const BULK_X := 1.3
const SHADOW_SCALE := 1.18

@onready var sprite: Sprite2D = $Sprite2D

var _shadow: Sprite2D
var _canvas_scale := 2.0
var _tex_south: Texture2D
var _tex_north: Texture2D
var _tex_east: Texture2D
var _tex_west: Texture2D

var _anim_idle: Dictionary = {}
var _anim_walk: Dictionary = {}
var _facing := "south"
var _anim_time := 0.0
var _sprite_base_pos := Vector2.ZERO


func _ready() -> void:
	_load_textures()
	_load_animations()
	_ensure_placeholder_texture()

	sprite.light_mask = 2
	_apply_full_body_outline(sprite)
	_auto_anchor_sprite_to_feet(sprite.texture)
	_sprite_base_pos = sprite.position
	_ensure_shadow()
	_remove_occluder_if_any()


func _physics_process(delta: float) -> void:
	if not input_enabled:
		velocity = Vector2.ZERO
		move_and_slide()


		_update_animation(Vector2.ZERO, delta)
		return

	var direction := Input.get_vector("move_left", "move_right", "move_up", "move_down")

	if direction.length() < INPUT_DEADZONE:
		direction = Vector2.ZERO
	velocity = direction * move_speed
	move_and_slide()

	_update_facing(direction)
	_update_animation(direction, delta)


func _load_textures() -> void:
	_tex_south = _normalize_texture(PNG_LOADER.load_texture(PLAYER_TEXTURE_DIR + "south.png"))
	_tex_north = _normalize_texture(PNG_LOADER.load_texture(PLAYER_TEXTURE_DIR + "north.png"))
	_tex_east = _normalize_texture(PNG_LOADER.load_texture(PLAYER_TEXTURE_DIR + "east.png"))
	_tex_west = _normalize_texture(PNG_LOADER.load_texture(PLAYER_TEXTURE_DIR + "west.png"))


func _update_facing(direction: Vector2) -> void:
	if direction.length_squared() < 0.0001:
		return

	if absf(direction.x) > absf(direction.y):
		_facing = "east" if direction.x > 0.0 else "west"
	else:
		_facing = "south" if direction.y > 0.0 else "north"


func _ensure_placeholder_texture() -> void:
	sprite.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_apply_canvas_scale(sprite.texture)

	if _tex_south != null:
		sprite.texture = _tex_south
		_apply_canvas_scale(sprite.texture)
		return

	if sprite.texture != null:
		return

	var image := Image.create(16, 16, false, Image.FORMAT_RGBA8)
	image.fill(Color(0, 0, 0, 0))


	for y in range(4, 10):
		for x in range(5, 11):
			image.set_pixel(x, y, Color(0.75, 0.78, 0.85, 1.0))

	for y in range(9, 15):
		for x in range(4, 12):
			image.set_pixel(x, y, Color(0.15, 0.25, 0.65, 1.0))

	var texture := ImageTexture.create_from_image(image)
	sprite.texture = texture
	_apply_canvas_scale(sprite.texture)


func _load_animations() -> void:
	_anim_idle["south"] = SEQ_LOADER.load_sequence(ANIM_DIR + "idle/south")
	_anim_idle["east"] = SEQ_LOADER.load_sequence(ANIM_DIR + "idle/east")
	_anim_idle["north"] = SEQ_LOADER.load_sequence(ANIM_DIR + "idle/north")
	_anim_idle["west"] = SEQ_LOADER.load_sequence(ANIM_DIR + "idle/west")


	_anim_walk["south"] = SEQ_LOADER.load_sequence(ANIM_DIR + "walk/south")
	_anim_walk["east"] = SEQ_LOADER.load_sequence(ANIM_DIR + "walk/east")
	_anim_walk["north"] = SEQ_LOADER.load_sequence(ANIM_DIR + "walk/north")
	_anim_walk["west"] = SEQ_LOADER.load_sequence(ANIM_DIR + "walk/west")

	_normalize_bank(_anim_idle)
	_normalize_bank(_anim_walk)


func _update_animation(direction: Vector2, delta: float) -> void:
	var is_walking := direction != Vector2.ZERO
	var bank: Dictionary = _anim_walk if is_walking else _anim_idle
	var flip := false
	var frames: Array[Texture2D] = bank.get(_facing, [])

	if frames.is_empty():

		if _facing == "west":
			frames = bank.get("east", [])
			flip = not frames.is_empty()
		elif _facing == "east":
			frames = bank.get("west", [])
			flip = not frames.is_empty()

	if frames.is_empty():

		var static_tex: Texture2D = null
		flip = false
		match _facing:
			"north":
				static_tex = _tex_north
			"east":
				static_tex = _tex_east
			"west":

				static_tex = _tex_east if _tex_east != null else _tex_west
				flip = _tex_east != null
			_:
				static_tex = _tex_south
		if static_tex != null:
			if sprite.texture != static_tex:
				sprite.texture = static_tex
				_apply_canvas_scale(sprite.texture)
		sprite.flip_h = false
		_apply_bob(is_walking)
		return

	_anim_time += delta
	var fps := ANIM_FPS_WALK if is_walking else ANIM_FPS_IDLE
	var idx := int(floor(_anim_time * fps)) % frames.size()
	var next_tex := frames[idx]
	if next_tex != null and sprite.texture != next_tex:
		sprite.texture = next_tex
		_apply_canvas_scale(sprite.texture)
	sprite.flip_h = flip
	_apply_bob(is_walking)


func _apply_bob(is_walking: bool) -> void:

	sprite.position = _sprite_base_pos


func _ensure_shadow() -> void:

	var existing := get_node_or_null("Shadow")
	if existing is Sprite2D:
		_shadow = existing
	else:
		_shadow = Sprite2D.new()
		_shadow.name = "Shadow"
		add_child(_shadow)
		move_child(_shadow, 0)

	_shadow.z_index = -1
	_shadow.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_shadow.texture = _make_shadow_texture(60, 22)

	_shadow.modulate = Color(0.06, 0.06, 0.08, 0.82)
	if _shadow.material is CanvasItemMaterial:
		_shadow.material = null

	_shadow.light_mask = 0
	_shadow.position = Vector2(0, 2)
	_shadow.scale = Vector2(_canvas_scale * SHADOW_SCALE, _canvas_scale * SHADOW_SCALE)


func _apply_canvas_scale(tex: Texture2D) -> void:


	var canvas_h := PLAYER_CANVAS_SOURCE_PX
	if tex != null:
		var h := float(tex.get_height())
		if h > 0.0:
			canvas_h = h
	_canvas_scale = PLAYER_CANVAS_TARGET_PX / canvas_h
	sprite.scale = Vector2(_canvas_scale * BULK_X, _canvas_scale)
	if _shadow != null:
		_shadow.scale = Vector2(_canvas_scale * SHADOW_SCALE, _canvas_scale * SHADOW_SCALE)


func _remove_occluder_if_any() -> void:

	var existing := get_node_or_null("LightOccluder2D")
	if existing is LightOccluder2D:
		existing.queue_free()


func _auto_anchor_sprite_to_feet(reference_tex: Texture2D) -> void:


	if reference_tex == null:
		return

	var img := reference_tex.get_image()
	if img == null:
		return

	var bbox := _opaque_bbox(img, OPAQUE_ALPHA_THRESHOLD)
	if bbox.size == Vector2i.ZERO:
		return

	var max_y := bbox.position.y + bbox.size.y - 1
	var bottom_offset := (float(max_y) + 0.5) - (float(img.get_height()) * 0.5)
	sprite.position = Vector2(0.0, -bottom_offset * _canvas_scale)


func _opaque_bbox(img: Image, alpha_threshold: float = 0.0) -> Rect2i:
	var w := img.get_width()
	var h := img.get_height()
	if w <= 0 or h <= 0:
		return Rect2i()

	var min_x := w
	var min_y := h
	var max_x := -1
	var max_y := -1

	for y in range(h):
		for x in range(w):
			if img.get_pixel(x, y).a > alpha_threshold:
				if x < min_x:
					min_x = x
				if y < min_y:
					min_y = y
				if x > max_x:
					max_x = x
				if y > max_y:
					max_y = y

	if max_x < 0:
		return Rect2i()

	return Rect2i(min_x, min_y, max_x - min_x + 1, max_y - min_y + 1)


func _apply_full_body_outline(s: Sprite2D) -> void:
	if s == null:
		return
	if s.material is ShaderMaterial:
		var sm := s.material as ShaderMaterial
		if sm.shader == OUTLINE_SHADER:
			return
	var mat := ShaderMaterial.new()
	mat.shader = OUTLINE_SHADER
	mat.set_shader_parameter("outline_color", Color(0.10, 0.09, 0.09, 1.0))

	mat.set_shader_parameter("thickness_px", 1.0)
	mat.set_shader_parameter("alpha_threshold", 0.001)
	s.material = mat


func _normalize_bank(bank: Dictionary) -> void:
	for k in bank.keys():
		var frames: Array = bank.get(k, [])
		if frames.is_empty():
			continue
		var out: Array[Texture2D] = []
		out.resize(frames.size())
		for i in range(frames.size()):
			var t: Texture2D = frames[i]
			out[i] = _normalize_texture(t)
		bank[k] = out


func _normalize_texture(tex: Texture2D) -> Texture2D:
	if tex == null:
		return null
	var img := tex.get_image()
	if img == null:
		return tex

	var target := int(PLAYER_CANVAS_SOURCE_PX)
	if img.get_width() == target and img.get_height() == target:
		return tex


	var bbox := _opaque_bbox(img, OPAQUE_ALPHA_THRESHOLD)
	if bbox.size == Vector2i.ZERO:

		bbox = Rect2i(0, 0, min(img.get_width(), target), min(img.get_height(), target))

	if bbox.size.x > target or bbox.size.y > target:

		img.resize(target, target, Image.INTERPOLATE_NEAREST)
		return ImageTexture.create_from_image(img)

	var out := Image.create(target, target, false, Image.FORMAT_RGBA8)
	out.fill(Color(0, 0, 0, 0))

	var dst_x := int(floor(float(target - bbox.size.x) * 0.5))
	var dst_y := target - bbox.size.y
	out.blit_rect(img, bbox, Vector2i(dst_x, dst_y))
	return ImageTexture.create_from_image(out)


func _make_shadow_texture(w: int, h: int) -> Texture2D:
	var img := Image.create(w, h, false, Image.FORMAT_RGBA8)
	img.fill(Color(0, 0, 0, 0))

	var cx := float(w - 1) * 0.5
	var cy := float(h - 1) * 0.5
	var rx := maxf(1.0, float(w) * 0.5)
	var ry := maxf(1.0, float(h) * 0.5)

	for y in range(h):
		for x in range(w):
			var nx := (float(x) - cx) / rx
			var ny := (float(y) - cy) / ry
			var d := sqrt(nx * nx + ny * ny)
			var a := clampf(1.0 - d, 0.0, 1.0)
			a = pow(a, 2.0)
			img.set_pixel(x, y, Color(1, 1, 1, a))

	return ImageTexture.create_from_image(img)
