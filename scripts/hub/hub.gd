extends Node2D

const RUN_SCENE_PATH := "res://scenes/run/run_placeholder.tscn"
const MERCHANT_TEXTURE_DIR := "res://assets/characters/elf_merchant/"
const MERCHANT_PORTRAIT_PATH := "res://assets/textures/portraits/merchant.png"
const SHOP_ICON_DIR := "res://assets/textures/shop/icons/"
const SHOP_ICON_BASE_HEALTH := SHOP_ICON_DIR + "base_health.png"
const SHOP_ICON_MOVE_SPEED := SHOP_ICON_DIR + "move_speed.png"
const SHOP_ICON_MAGNET_RADIUS := SHOP_ICON_DIR + "magnet_radius.png"
const SHOP_ICON_CRIT_HIT := SHOP_ICON_DIR + "crit_hit.png"
const MERCHANT_CANVAS_TARGET_PX := 84.0
const HUB_PROP_TEXTURE_DIR := "res://assets/props/hub/"
const HUB_PROP_CANVAS_TARGET_PX := 96.0
const HUB_GRASS_TILE_DIR := "res://assets/tiles/hub/"
const CAMPFIRE_ANIM_DIR := "res://assets/props/hub/campfire"
const BACKDROP_SIZE := Vector2i(320, 180)
const BACKDROP_SCALE := 2.0
const OUTLINE_SHADER := preload("res://shaders/sprite_outline.gdshader")
const MERCHANT_SHADOW_SCALE := 1.18
const CAMPFIRE_ANIM_FPS := 5.0
const MERCHANT_INTERACT_RADIUS := 66.0
const CAMPFIRE_SHADOW_SCALE := 1.32
const CAMPFIRE_OUTLINE_THICKNESS := 3.0

const PNG_LOADER := preload("res://scripts/utils/png_texture_loader.gd")
const SEQ_LOADER := preload("res://scripts/utils/frame_sequence_loader.gd")
const MERCHANT_ANIM_DIR := MERCHANT_TEXTURE_DIR + "anim/"
const MERCHANT_ANIM_FPS_IDLE := 1.2


const GRASS_CROP_BORDER := 1
const GRASS_CROP_BOTTOM := 6

@onready var player: CharacterBody2D = $World/Player
@onready var merchant: Node2D = $World/Merchant
@onready var hint_label: Label = $UILayer/HintLabel
@onready var ui_root := $UIRoot
@onready var campfire_particles: GPUParticles2D = $World/Campfire/FireParticles
@onready var campfire_glow: Sprite2D = $World/Campfire/Glow
@onready var sky: ColorRect = $BackgroundLayer/Sky
@onready var ground: ColorRect = $BackgroundLayer/Ground
@onready var canvas_modulate: CanvasModulate = $CanvasModulate
@onready var backdrop_sprite: Sprite2D = $World/Backdrop/Sprite2D

var _player_near_merchant := false
var _interact_prompt: Sprite2D
var _prompt_t := 0.0
var _campfire_shadow_light: PointLight2D
var _campfire_fill_light: PointLight2D
var _campfire_light_tex: Texture2D
var _merchant_tex_south: Texture2D
var _merchant_tex_north: Texture2D
var _merchant_tex_east: Texture2D
var _merchant_tex_west: Texture2D
var _merchant_idle: Dictionary = {}
var _merchant_facing := "south"
var _merchant_anim_time := 0.0
var _merchant_sprite_base_pos := Vector2.ZERO
var _light2d_mask_props_cache: Dictionary = {}
var _merchant_portrait: Texture2D
var _shop_icons: Dictionary = {}


func _ready() -> void:
	_configure_background()
	_configure_ui()
	_load_merchant_textures()
	_load_shop_icons()
	_configure_merchant_placeholder()
	_merchant_sprite_base_pos = $World/Merchant/Sprite2D.position
	_ensure_interact_prompt()
	_configure_campfire()
	_configure_props()
	_ensure_world_bounds()
	_configure_lighting()
	_ensure_merchant_shadow()
	_update_hint()
	_update_interact_prompt(0.0)


func _process(delta: float) -> void:
	_update_flicker()
	_player_near_merchant = player.global_position.distance_to(merchant.global_position) <= MERCHANT_INTERACT_RADIUS
	_update_hint()
	_update_interact_prompt(delta)
	_update_merchant_facing()
	_update_merchant_animation(delta)

	if Input.is_action_just_pressed("interact") and _player_near_merchant and not _ui_blocking():
		_open_merchant_dialogue()


func _configure_background() -> void:
	sky.set_anchors_preset(Control.PRESET_FULL_RECT)
	ground.set_anchors_preset(Control.PRESET_FULL_RECT)
	sky.color = Color(0, 0, 0, 1.0)
	ground.color = Color(0, 0, 0, 1.0)
	ground.position.y = 0.0


	sky.visible = false
	ground.visible = true
	_configure_backdrop()


func _configure_backdrop() -> void:
	backdrop_sprite.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	backdrop_sprite.scale = Vector2(BACKDROP_SCALE, BACKDROP_SCALE)

	backdrop_sprite.light_mask = 1
	var tiles: Array[Image] = []
	for i in range(4):
		var img := _load_image(HUB_GRASS_TILE_DIR + "grass_%d.png" % i)
		if img != null:
			tiles.append(img)

	if tiles.is_empty():
		var fallback := _load_image(HUB_GRASS_TILE_DIR + "grass_edge.png")
		if fallback != null:
			tiles.append(fallback)

	backdrop_sprite.texture = _make_backdrop_texture() if tiles.is_empty() else _make_grass_backdrop_texture(tiles)


func _load_image(path: String) -> Image:

	var tex := PNG_LOADER.load_texture(path)
	if tex == null:
		return null
	var img := tex.get_image()
	return img


func _make_grass_backdrop_texture(tiles: Array[Image]) -> Texture2D:


	var image := Image.create(BACKDROP_SIZE.x, BACKDROP_SIZE.y, false, Image.FORMAT_RGBA8)
	image.fill(Color(0.07, 0.10, 0.07, 1.0))

	var base: Image = tiles[0]
	var tile_w := base.get_width()
	var tile_h := base.get_height()
	if tile_w <= 0 or tile_h <= 0:
		return ImageTexture.create_from_image(image)

	var crop_w := tile_w - (GRASS_CROP_BORDER * 2)

	var crop_h := tile_h - (GRASS_CROP_BORDER * 2) - GRASS_CROP_BOTTOM
	if crop_w <= 0 or crop_h <= 0:
		return ImageTexture.create_from_image(image)

	var crop_rect := Rect2i(GRASS_CROP_BORDER, GRASS_CROP_BORDER, crop_w, crop_h)

	var row := 0
	for y in range(0, BACKDROP_SIZE.y, crop_h):
		var x_start := 0

		if (row & 1) == 1:
			x_start = -int(crop_w / 2)

		for x in range(x_start, BACKDROP_SIZE.x, crop_w):
			var tile_x := int(floor(float(x) / float(crop_w)))
			var tile_y := int(floor(float(y) / float(crop_h)))
			var idx := _grass_variant_index(tile_x, tile_y, tiles.size())
			_blit_rect_clipped(image, tiles[idx], crop_rect, Vector2i(x, y))
		row += 1

	_overlay_grass_fringe(image, tiles, tile_w, tile_h, crop_w)
	return ImageTexture.create_from_image(image)


func _grass_variant_index(tx: int, ty: int, count: int) -> int:
	if count <= 1:
		return 0

	var h := int(tx * 73856093) ^ int(ty * 19349663) ^ 0x9e3779b9
	if h < 0:
		h = -h
	return h % count


func _blit_rect_clipped(dst: Image, src: Image, src_rect: Rect2i, dst_pos: Vector2i) -> void:
	var r := src_rect
	var p := dst_pos


	if p.x < 0:
		var dx := -p.x
		r.position.x += dx
		r.size.x -= dx
		p.x = 0
	if p.y < 0:
		var dy := -p.y
		r.position.y += dy
		r.size.y -= dy
		p.y = 0


	if p.x + r.size.x > dst.get_width():
		r.size.x = dst.get_width() - p.x
	if p.y + r.size.y > dst.get_height():
		r.size.y = dst.get_height() - p.y

	if r.size.x <= 0 or r.size.y <= 0:
		return

	dst.blit_rect(src, r, p)


func _overlay_grass_fringe(dst: Image, tiles: Array[Image], tile_w: int, tile_h: int, crop_w: int) -> void:

	var strip_rect := Rect2i(GRASS_CROP_BORDER, tile_h - GRASS_CROP_BOTTOM - GRASS_CROP_BORDER, crop_w, GRASS_CROP_BOTTOM)
	if strip_rect.position.y < 0 or strip_rect.size.y <= 0:
		return


	for x in range(0, BACKDROP_SIZE.x, crop_w):
		var tx := int(floor(float(x) / float(crop_w)))
		var idx := _grass_variant_index(tx, 99991, tiles.size())
		_blit_rect_clipped(dst, tiles[idx], strip_rect, Vector2i(x, BACKDROP_SIZE.y - GRASS_CROP_BOTTOM))


	for x in range(0, BACKDROP_SIZE.x, crop_w):
		var tx := int(floor(float(x) / float(crop_w)))
		var idx := _grass_variant_index(tx, 99989, tiles.size())
		var strip := tiles[idx].get_region(strip_rect)
		strip.flip_y()
		_blit_rect_clipped(dst, strip, Rect2i(0, 0, strip.get_width(), strip.get_height()), Vector2i(x, 0))


	for y in range(0, BACKDROP_SIZE.y, crop_w):
		var ty := int(floor(float(y) / float(crop_w)))
		var idx := _grass_variant_index(99971, ty, tiles.size())
		var strip := tiles[idx].get_region(strip_rect)
		strip.rotate_90(COUNTERCLOCKWISE)
		_blit_rect_clipped(dst, strip, Rect2i(0, 0, strip.get_width(), strip.get_height()), Vector2i(0, y))


	for y in range(0, BACKDROP_SIZE.y, crop_w):
		var ty := int(floor(float(y) / float(crop_w)))
		var idx := _grass_variant_index(99973, ty, tiles.size())
		var strip := tiles[idx].get_region(strip_rect)
		strip.rotate_90(CLOCKWISE)
		_blit_rect_clipped(dst, strip, Rect2i(0, 0, strip.get_width(), strip.get_height()), Vector2i(BACKDROP_SIZE.x - GRASS_CROP_BOTTOM, y))


func _make_backdrop_texture() -> Texture2D:
	var image := Image.create(BACKDROP_SIZE.x, BACKDROP_SIZE.y, false, Image.FORMAT_RGBA8)
	var sky_top := Color(0.05, 0.06, 0.10, 1.0)
	var sky_bottom := Color(0.08, 0.09, 0.15, 1.0)
	var grass_dark := Color(0.05, 0.10, 0.06, 1.0)
	var grass_light := Color(0.08, 0.14, 0.07, 1.0)
	var dirt := Color(0.16, 0.12, 0.08, 1.0)
	var dirt_light := Color(0.20, 0.16, 0.10, 1.0)
	var stone := Color(0.20, 0.20, 0.22, 1.0)
	var mushroom := Color(0.65, 0.20, 0.18, 1.0)
	var shroom_dot := Color(0.92, 0.88, 0.78, 1.0)


	for y in range(BACKDROP_SIZE.y):
		var t := float(y) / float(BACKDROP_SIZE.y - 1)
		var sky_col := sky_top.lerp(sky_bottom, t)
		for x in range(BACKDROP_SIZE.x):
			var n := (hash(Vector2i(x, y)) & 7) / 7.0
			var base := sky_col.lerp(grass_dark, clampf((t - 0.35) * 1.8, 0.0, 1.0))
			base = base.lerp(grass_light, n * 0.08)
			image.set_pixel(x, y, base)


	var backdrop_center: Vector2 = ($World/Backdrop as Node2D).global_position
	var fire_world: Vector2 = ($World/Campfire as Node2D).global_position
	var fire_px := Vector2(
		(fire_world.x - backdrop_center.x) / BACKDROP_SCALE + (BACKDROP_SIZE.x * 0.5),
		(fire_world.y - backdrop_center.y) / BACKDROP_SCALE + (BACKDROP_SIZE.y * 0.5)
	)

	var clearing_r := 32.0
	for y in range(BACKDROP_SIZE.y):
		for x in range(BACKDROP_SIZE.x):
			var d := fire_px.distance_to(Vector2(x + 0.5, y + 0.5))
			if d <= clearing_r:
				var m := clampf(1.0 - (d / clearing_r), 0.0, 1.0)
				var n := (hash(Vector2i(x * 3, y * 3)) & 3) / 3.0
				var c := dirt.lerp(dirt_light, n * 0.25 + m * 0.25)
				image.set_pixel(x, y, c)


	for a in range(0, 360, 12):
		var rad := deg_to_rad(float(a))
		var p := fire_px + Vector2(cos(rad), sin(rad)) * 12.0
		var ix := int(round(p.x))
		var iy := int(round(p.y))
		if ix >= 1 and ix < BACKDROP_SIZE.x - 1 and iy >= 1 and iy < BACKDROP_SIZE.y - 1:
			image.set_pixel(ix, iy, stone)
			image.set_pixel(ix + (hash(Vector2i(ix, iy)) & 1), iy, stone)


	_stamp_log(image, fire_px + Vector2(-18, 10))
	_stamp_log(image, fire_px + Vector2(20, 14))
	_stamp_mushroom(image, fire_px + Vector2(-30, 26), mushroom, shroom_dot)
	_stamp_mushroom(image, fire_px + Vector2(34, 22), mushroom, shroom_dot)


	var cx := BACKDROP_SIZE.x * 0.5
	var cy := BACKDROP_SIZE.y * 0.5
	var maxd := Vector2(cx, cy).length()
	for y in range(BACKDROP_SIZE.y):
		for x in range(BACKDROP_SIZE.x):
			var d := Vector2(x - cx, y - cy).length() / maxd
			var v := clampf(1.0 - pow(d, 1.8) * 0.35, 0.6, 1.0)
			var c := image.get_pixel(x, y)
			image.set_pixel(x, y, Color(c.r * v, c.g * v, c.b * v, 1.0))

	return ImageTexture.create_from_image(image)


func _stamp_log(image: Image, center: Vector2) -> void:
	var wood := Color(0.22, 0.14, 0.09, 1.0)
	var wood_hi := Color(0.30, 0.20, 0.12, 1.0)
	for y in range(-2, 3):
		for x in range(-8, 9):
			var p := Vector2(center.x + x, center.y + y)
			var ix := int(p.x)
			var iy := int(p.y)
			if ix < 1 or ix >= BACKDROP_SIZE.x - 1 or iy < 1 or iy >= BACKDROP_SIZE.y - 1:
				continue
			var c := wood_hi if (x + y) % 4 == 0 else wood
			image.set_pixel(ix, iy, c)


func _stamp_mushroom(image: Image, center: Vector2, cap: Color, dot: Color) -> void:
	var stem := Color(0.65, 0.58, 0.48, 1.0)
	for y in range(-3, 1):
		for x in range(-3, 4):
			var p := Vector2(center.x + x, center.y + y)
			var ix := int(p.x)
			var iy := int(p.y)
			if ix < 1 or ix >= BACKDROP_SIZE.x - 1 or iy < 1 or iy >= BACKDROP_SIZE.y - 1:
				continue
			if y <= -1 and abs(x) <= 2:
				image.set_pixel(ix, iy, cap)
			elif y == 0 and abs(x) <= 1:
				image.set_pixel(ix, iy, stem)

	image.set_pixel(int(center.x), int(center.y - 2), dot)


func _configure_ui() -> void:
	hint_label.visible = false
	if ui_root == null:
		return
	ui_root.dialogue_choice_selected.connect(_on_dialogue_choice_selected)
	ui_root.dialogue_closed.connect(_on_ui_closed)
	ui_root.shop_closed.connect(_on_ui_closed)
	ui_root.shop_item_selected.connect(_on_shop_item_selected)


func _load_merchant_textures() -> void:
	_merchant_tex_south = PNG_LOADER.load_texture(MERCHANT_TEXTURE_DIR + "south.png")
	_merchant_tex_north = PNG_LOADER.load_texture(MERCHANT_TEXTURE_DIR + "north.png")
	_merchant_tex_east = PNG_LOADER.load_texture(MERCHANT_TEXTURE_DIR + "east.png")
	_merchant_tex_west = PNG_LOADER.load_texture(MERCHANT_TEXTURE_DIR + "west.png")

	_merchant_idle["south"] = SEQ_LOADER.load_sequence(MERCHANT_ANIM_DIR + "idle/south")
	_merchant_idle["east"] = SEQ_LOADER.load_sequence(MERCHANT_ANIM_DIR + "idle/east")
	_merchant_idle["north"] = SEQ_LOADER.load_sequence(MERCHANT_ANIM_DIR + "idle/north")
	_merchant_idle["west"] = SEQ_LOADER.load_sequence(MERCHANT_ANIM_DIR + "idle/west")


func _configure_merchant_placeholder() -> void:
	var sprite: Sprite2D = $World/Merchant/Sprite2D
	sprite.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	sprite.position = Vector2(0, -12)
	sprite.scale = Vector2.ONE

	sprite.light_mask = 2
	_apply_full_body_outline(sprite)

	if _merchant_tex_south != null:
		sprite.texture = _merchant_tex_south
		_apply_canvas_scale(sprite)
		_anchor_sprite_to_feet(sprite, MERCHANT_TEXTURE_DIR + "south.png")
		return

	if sprite.texture != null:
		return

	var image := Image.create(20, 24, false, Image.FORMAT_RGBA8)
	image.fill(Color(0, 0, 0, 0))

	var cloak := Color(0.08, 0.08, 0.10, 1.0)
	var hood := Color(0.12, 0.12, 0.16, 1.0)
	var face := Color(0.92, 0.80, 0.68, 1.0)
	var ear := Color(0.30, 0.90, 0.55, 1.0)
	var satchel := Color(0.42, 0.28, 0.15, 1.0)


	for y in range(8, 22):
		for x in range(6, 14):
			image.set_pixel(x, y, cloak)
	for y in range(18, 22):
		for x in range(4, 16):
			image.set_pixel(x, y, cloak)


	for y in range(2, 10):
		for x in range(6, 14):
			image.set_pixel(x, y, hood)


	for y in range(6, 10):
		for x in range(8, 12):
			image.set_pixel(x, y, face)


	image.set_pixel(12, 7, ear)
	image.set_pixel(13, 8, ear)


	for y in range(12, 16):
		for x in range(12, 15):
			image.set_pixel(x, y, satchel)

	var texture := ImageTexture.create_from_image(image)
	sprite.texture = texture
	_apply_canvas_scale(sprite)


func _apply_canvas_scale(sprite: Sprite2D) -> void:
	if sprite.texture == null:
		return
	var h := float(sprite.texture.get_height())
	if h <= 0.0:
		return
	var s := MERCHANT_CANVAS_TARGET_PX / h
	sprite.scale = Vector2(s, s)


func _update_merchant_facing() -> void:
	var sprite: Sprite2D = $World/Merchant/Sprite2D
	if sprite.texture == null:
		return

	var to_player := player.global_position - merchant.global_position
	if to_player.length_squared() < 0.0001:
		return

	if absf(to_player.x) > absf(to_player.y):
		_merchant_facing = "east" if to_player.x > 0.0 else "west"
	else:

		_merchant_facing = "south" if to_player.y > 0.0 else "north"


func _update_merchant_animation(delta: float) -> void:
	var sprite: Sprite2D = $World/Merchant/Sprite2D
	if sprite == null:
		return

	var frames: Array[Texture2D] = _merchant_idle.get(_merchant_facing, [])
	var flip := false
	if frames.is_empty():
		if _merchant_facing == "west":
			frames = _merchant_idle.get("east", [])
			flip = not frames.is_empty()
		elif _merchant_facing == "east":
			frames = _merchant_idle.get("west", [])
			flip = not frames.is_empty()

	if frames.is_empty():

		var static_tex: Texture2D = null
		flip = false
		match _merchant_facing:
			"north":
				static_tex = _merchant_tex_north
			"east":
				static_tex = _merchant_tex_east
			"west":
				static_tex = _merchant_tex_west
			_:
				static_tex = _merchant_tex_south
		if static_tex != null and sprite.texture != static_tex:
			sprite.texture = static_tex
			_apply_canvas_scale(sprite)
		sprite.flip_h = false
		_apply_merchant_bob(false)
		return

	_merchant_anim_time += delta
	var idx := int(floor(_merchant_anim_time * MERCHANT_ANIM_FPS_IDLE)) % frames.size()
	var tex := frames[idx]
	if tex != null and sprite.texture != tex:
		sprite.texture = tex
		_apply_canvas_scale(sprite)
	sprite.flip_h = flip
	_apply_merchant_bob(true)


func _apply_merchant_bob(has_frames: bool) -> void:

	$World/Merchant/Sprite2D.position = _merchant_sprite_base_pos


func _configure_campfire() -> void:
	var dot := _make_dot_texture(6, Color(1, 1, 1, 1))
	campfire_particles.texture = dot
	campfire_particles.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST

	campfire_particles.emitting = false
	campfire_particles.visible = false

	var mat := ParticleProcessMaterial.new()
	mat.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_POINT
	mat.initial_velocity_min = 10.0
	mat.initial_velocity_max = 34.0
	mat.angle_min = -120.0
	mat.angle_max = -60.0
	mat.gravity = Vector3(0.0, -10.0, 0.0)
	mat.scale_min = 0.35
	mat.scale_max = 0.85
	mat.color = Color(1.0, 0.55, 0.20, 0.95)
	mat.color_ramp = _make_fire_ramp()
	campfire_particles.process_material = mat

	campfire_particles.emitting = true
	_ensure_campfire_sprite()


func _configure_props() -> void:

	var props_root: Node = $World/Props
	if props_root == null:
		return


	_hide_prop("Signpost")
	_set_prop_sprite("Tent", HUB_PROP_TEXTURE_DIR + "tent.png")
	_ensure_prop_shadow("Tent", Vector2(54, 18), Vector2(0, 30), 0.30)


	_ensure_prop_collider("Tent", Vector2(60, 56), Vector2(0, 0))
	_hide_prop("LogPile")
	_hide_prop("Crate")
	_set_prop_sprite("Mushrooms", HUB_PROP_TEXTURE_DIR + "mushrooms.png")
	_ensure_prop_shadow("Mushrooms", Vector2(30, 12), Vector2(0, 26), 0.28)
	_ensure_tent_occluder()
	_ensure_mushrooms_occluder()
	_ensure_merchant_occluder()


func _ensure_prop_collider(sprite_name: String, size: Vector2, offset: Vector2) -> void:
	var props_root: Node = $World/Props
	if props_root == null:
		return
	var sprite: Sprite2D = props_root.get_node_or_null(sprite_name)
	if sprite == null:
		return


	var body_name := "CollisionBody"


	var legacy_name := sprite_name + "Body"
	var legacy := props_root.get_node_or_null(legacy_name)
	if legacy is StaticBody2D:
		legacy.queue_free()

	var body := sprite.get_node_or_null(body_name) as StaticBody2D
	if body == null:
		body = StaticBody2D.new()
		body.name = body_name
		sprite.add_child(body)

		var shape := CollisionShape2D.new()
		shape.name = "CollisionShape2D"
		body.add_child(shape)

	body.collision_layer = 1
	body.collision_mask = 1
	(body as Node2D).position = Vector2.ZERO

	var cs := body.get_node_or_null("CollisionShape2D") as CollisionShape2D
	if cs == null:
		return
	cs.position = offset
	var rect := cs.shape if cs.shape is RectangleShape2D else RectangleShape2D.new()
	rect.size = size
	cs.shape = rect


func _hide_prop(node_name: String) -> void:
	var sprite: Sprite2D = $World/Props.get_node_or_null(node_name)
	if sprite != null:
		sprite.visible = false


func _set_prop_sprite(node_name: String, res_path: String) -> void:
	var sprite: Sprite2D = $World/Props.get_node_or_null(node_name)
	if sprite == null:
		return
	var tex := PNG_LOADER.load_texture(res_path)
	if tex == null:
		return
	sprite.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	sprite.texture = tex

	sprite.light_mask = 2
	var h := float(tex.get_height())
	if h > 0.0:
		var s := HUB_PROP_CANVAS_TARGET_PX / h
		sprite.scale = Vector2(s, s)


func _configure_lighting() -> void:

	campfire_glow.texture = _make_radial_glow_texture(64)
	campfire_glow.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	campfire_glow.modulate = Color(1.0, 0.55, 0.20, 0.55)
	campfire_glow.light_mask = 0

	campfire_glow.visible = false
	_campfire_light_tex = _make_radial_glow_texture(128)

	var add := CanvasItemMaterial.new()
	add.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
	campfire_glow.material = add


	canvas_modulate.color = Color(0.11, 0.11, 0.12, 1.0)
	_ensure_campfire_light()


func _ensure_campfire_sprite() -> void:

	var campfire_root: Node2D = $World/Campfire
	if campfire_root == null:
		return

	var anim_node := campfire_root.get_node_or_null("CampfireSprite")
	var s: AnimatedSprite2D = anim_node if anim_node is AnimatedSprite2D else null
	if s == null:
		if anim_node != null:
			anim_node.queue_free()
		s = AnimatedSprite2D.new()
		s.name = "CampfireSprite"
		campfire_root.add_child(s)
		campfire_root.move_child(s, 0)

	s.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	s.z_index = -2
	s.position = Vector2(0, 0)

	s.light_mask = 2

	var frames: Array[Texture2D] = SEQ_LOADER.load_sequence(CAMPFIRE_ANIM_DIR)
	if frames.is_empty():
		s.visible = false
		return

	var sf := SpriteFrames.new()
	sf.add_animation("idle")
	sf.set_animation_speed("idle", CAMPFIRE_ANIM_FPS)
	sf.set_animation_loop("idle", true)
	for t in frames:
		if t != null:
			sf.add_frame("idle", t)

	s.visible = true
	s.sprite_frames = sf
	s.animation = "idle"
	s.play()
	_apply_outline_to_canvas_item(s, CAMPFIRE_OUTLINE_THICKNESS)


	var h := float(frames[0].get_height()) if frames[0] != null else 64.0
	if h > 0.0:
		var target := 102.0
		var scale := target / h
		s.scale = Vector2(scale, scale)

	_ensure_campfire_shadow(s, campfire_root)
	_ensure_campfire_collision(campfire_root)


func _ensure_campfire_shadow(campfire_sprite: Node2D, campfire_root: Node2D) -> void:

	if campfire_sprite == null or campfire_root == null:
		return
	var existing := campfire_root.get_node_or_null("Shadow")
	var sh: Sprite2D = existing if existing is Sprite2D else null
	if sh == null:
		sh = Sprite2D.new()
		sh.name = "Shadow"
		campfire_root.add_child(sh)
		campfire_root.move_child(sh, 0)
	sh.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	sh.texture = _make_shadow_texture(94, 36)

	sh.modulate = Color(0.06, 0.06, 0.08, 0.42)
	sh.light_mask = 0
	sh.z_index = -3
	sh.scale = campfire_sprite.scale * CAMPFIRE_SHADOW_SCALE
	sh.position = Vector2(0, 23)


func _ensure_campfire_collision(campfire_root: Node2D) -> void:

	if campfire_root == null:
		return
	var existing := campfire_root.get_node_or_null("CollisionBody")
	var body: StaticBody2D = existing if existing is StaticBody2D else null
	if body == null:
		body = StaticBody2D.new()
		body.name = "CollisionBody"
		campfire_root.add_child(body)

		var shape := CollisionShape2D.new()
		shape.name = "CollisionShape2D"
		body.add_child(shape)

	body.collision_layer = 1
	body.collision_mask = 1

	var cs: CollisionShape2D = body.get_node_or_null("CollisionShape2D")
	if cs == null:
		cs = CollisionShape2D.new()
		cs.name = "CollisionShape2D"
		body.add_child(cs)

	if not (cs.shape is CircleShape2D):
		var circle := CircleShape2D.new()
		circle.radius = 12.0
		cs.shape = circle

	cs.position = Vector2(0, 10)


func _ensure_campfire_light() -> void:


	var campfire_root: Node2D = $World/Campfire
	if campfire_root == null:
		return

	var existing_shadow := campfire_root.get_node_or_null("CampfireShadowLight")
	var shadow_light: PointLight2D = existing_shadow if existing_shadow is PointLight2D else null
	if shadow_light == null:
		shadow_light = PointLight2D.new()
		shadow_light.name = "CampfireShadowLight"
		campfire_root.add_child(shadow_light)

	var existing_fill := campfire_root.get_node_or_null("CampfireFillLight")
	var fill_light: PointLight2D = existing_fill if existing_fill is PointLight2D else null
	if fill_light == null:
		fill_light = PointLight2D.new()
		fill_light.name = "CampfireFillLight"
		campfire_root.add_child(fill_light)

	var light_tex := _campfire_light_tex if _campfire_light_tex != null else campfire_glow.texture
	shadow_light.texture = light_tex

	var tex_w := float(light_tex.get_width()) if light_tex != null else 48.0
	var scale_factor := 48.0 / maxf(1.0, tex_w)
	shadow_light.texture_scale = 13.0 * scale_factor
	shadow_light.color = Color(1.0, 0.55, 0.20, 1.0)

	shadow_light.energy = 2.10
	shadow_light.shadow_enabled = true

	shadow_light.shadow_color = Color(0, 0, 0, 0.38)

	_set_light2d_item_masks(shadow_light, 1, 1)
	_apply_shadow_softness(shadow_light)

	fill_light.texture = light_tex
	fill_light.texture_scale = 12.0 * scale_factor
	fill_light.color = Color(1.0, 0.60, 0.25, 1.0)
	fill_light.energy = 1.85
	fill_light.shadow_enabled = false

	_set_light2d_item_masks(fill_light, 2, 0)

	_campfire_shadow_light = shadow_light
	_campfire_fill_light = fill_light


func _ensure_player_occluder() -> void:


	var sprite: Sprite2D = player.get_node_or_null("Sprite2D")
	var existing := player.get_node_or_null("LightOccluder2D")
	var occ: LightOccluder2D = existing if existing is LightOccluder2D else null
	if occ != null:

		return

	occ = LightOccluder2D.new()
	occ.name = "LightOccluder2D"
	var poly := OccluderPolygon2D.new()
	poly.polygon = PackedVector2Array([
		Vector2(-16, -60),
		Vector2(16, -60),
		Vector2(22, -8),
		Vector2(-22, -8),
	])
	occ.occluder = poly
	occ.position = Vector2.ZERO
	if sprite != null:
		occ.scale = sprite.scale
	player.add_child(occ)


func _ensure_tent_occluder() -> void:
	var tent: Sprite2D = $World/Props.get_node_or_null("Tent")
	if tent == null:
		return

	var existing := tent.get_node_or_null("LightOccluder2D")
	if existing is LightOccluder2D:
		_set_occluder_mask(existing as LightOccluder2D, 1)
		return

	var occ := LightOccluder2D.new()
	occ.name = "LightOccluder2D"
	_set_occluder_mask(occ, 1)
	var poly := OccluderPolygon2D.new()

	poly.polygon = PackedVector2Array([
		Vector2(-26, -14),
		Vector2(26, -14),
		Vector2(30, 18),
		Vector2(-30, 18),
	])
	occ.occluder = poly
	tent.add_child(occ)


func _ensure_mushrooms_occluder() -> void:
	var shrooms: Sprite2D = $World/Props.get_node_or_null("Mushrooms")
	if shrooms == null:
		return

	var existing := shrooms.get_node_or_null("LightOccluder2D")
	if existing is LightOccluder2D:
		_set_occluder_mask(existing as LightOccluder2D, 1)
		return

	var occ := LightOccluder2D.new()
	occ.name = "LightOccluder2D"
	_set_occluder_mask(occ, 1)
	var poly := OccluderPolygon2D.new()

	poly.polygon = PackedVector2Array([
		Vector2(-14, 8),
		Vector2(14, 8),
		Vector2(18, 22),
		Vector2(-18, 22),
	])
	occ.occluder = poly
	shrooms.add_child(occ)


func _ensure_merchant_shadow() -> void:
	var root: Node2D = $World/Merchant
	if root == null:
		return

	var sprite: Sprite2D = root.get_node_or_null("Sprite2D")
	if sprite == null:
		return

	var existing := root.get_node_or_null("Shadow")
	var sh: Sprite2D = existing if existing is Sprite2D else null
	if sh == null:
		sh = Sprite2D.new()
		sh.name = "Shadow"
		root.add_child(sh)
		root.move_child(sh, 0)

	sh.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	sh.texture = _make_shadow_texture(64, 24)

	sh.modulate = Color(0.06, 0.06, 0.08, 0.78)
	if sh.material is CanvasItemMaterial:
		sh.material = null

	sh.light_mask = 0
	sh.z_index = -10
	sh.visible = true
	sh.scale = Vector2(sprite.scale.x, sprite.scale.y) * MERCHANT_SHADOW_SCALE

	sh.position = Vector2(0, 2)


func _ensure_merchant_occluder() -> void:
	var root: Node2D = $World/Merchant
	if root == null:
		return

	var existing := root.get_node_or_null("LightOccluder2D")
	var occ: LightOccluder2D = existing if existing is LightOccluder2D else null

	if occ == null:
		occ = LightOccluder2D.new()
		occ.name = "LightOccluder2D"
		_set_occluder_mask(occ, 1)
		root.add_child(occ)
	else:
		_set_occluder_mask(occ, 1)


	var sprite: Sprite2D = root.get_node_or_null("Sprite2D")
	if sprite != null:
		occ.position = Vector2.ZERO
		occ.scale = sprite.scale
		_rebuild_occluder_polygon(occ, MERCHANT_TEXTURE_DIR + "south.png")


func _ensure_prop_shadow(node_name: String, size_px: Vector2, offset: Vector2, alpha: float) -> void:
	var spr: Sprite2D = $World/Props.get_node_or_null(node_name)
	if spr == null:
		return

	var existing := spr.get_node_or_null("Shadow")
	var sh: Sprite2D = existing if existing is Sprite2D else null
	if sh == null:
		sh = Sprite2D.new()
		sh.name = "Shadow"
		spr.add_child(sh)
		spr.move_child(sh, 0)

	sh.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	sh.texture = _make_shadow_texture(int(size_px.x), int(size_px.y))
	sh.modulate = Color(0, 0, 0, alpha)
	if sh.material is CanvasItemMaterial:
		sh.material = null
	sh.light_mask = 0
	sh.z_index = -1
	sh.position = offset
	sh.scale = spr.scale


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


func _anchor_sprite_to_feet(sprite: Sprite2D, reference_path: String) -> void:

	var img := _load_image(reference_path)
	if img == null:
		return

	var bbox := _opaque_bbox(img)
	if bbox.size == Vector2i.ZERO:
		return

	var max_y := bbox.position.y + bbox.size.y - 1
	var bottom_offset := (float(max_y) + 0.5) - (float(img.get_height()) * 0.5)
	sprite.position = Vector2(sprite.position.x, -bottom_offset * sprite.scale.y)


func _opaque_bbox(img: Image) -> Rect2i:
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
			if img.get_pixel(x, y).a > 0.0:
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


func _rebuild_occluder_polygon(occ: LightOccluder2D, reference_path: String) -> void:
	var img := _load_image(reference_path)
	if img == null:
		return

	var bbox := _opaque_bbox(img)
	if bbox.size == Vector2i.ZERO:
		return


	var img_w := float(img.get_width())

	var foot_h := clampi(int(round(float(bbox.size.y) * 0.12)), 2, 4)


	var min_x := img.get_width()
	var max_x := -1
	var y0 := maxi(0, bbox.position.y + bbox.size.y - foot_h)
	var y1 := bbox.position.y + bbox.size.y - 1
	for y in range(y0, y1 + 1):
		for x in range(bbox.position.x, bbox.position.x + bbox.size.x):
			if img.get_pixel(x, y).a > 0.0:
				if x < min_x:
					min_x = x
				if x > max_x:
					max_x = x

	if max_x < 0:
		min_x = bbox.position.x
		max_x = bbox.position.x + bbox.size.x - 1

	var left_x := float(min_x) - (img_w * 0.5)
	var right_x := float(max_x + 1) - (img_w * 0.5)
	var top_y := -float(foot_h)
	var bottom_y := 0.0
	var w := right_x - left_x
	var inset := clampf(w * 0.18, 0.0, maxf(0.0, w * 0.35))

	var poly := OccluderPolygon2D.new()
	poly.polygon = PackedVector2Array([
		Vector2(left_x + inset, top_y),
		Vector2(right_x - inset, top_y),
		Vector2(right_x, bottom_y),
		Vector2(left_x, bottom_y),
	])
	occ.occluder = poly


func _make_fire_ramp() -> Texture2D:
	var gradient := Gradient.new()
	gradient.colors = PackedColorArray([
		Color(1.0, 0.85, 0.45, 0.95),
		Color(1.0, 0.45, 0.10, 0.85),
		Color(0.8, 0.10, 0.02, 0.0),
	])
	gradient.offsets = PackedFloat32Array([0.0, 0.45, 1.0])

	var ramp := GradientTexture1D.new()
	ramp.gradient = gradient
	ramp.width = 64
	return ramp


func _make_dot_texture(size: int, color: Color) -> Texture2D:
	var image := Image.create(size, size, false, Image.FORMAT_RGBA8)
	image.fill(color)
	return ImageTexture.create_from_image(image)


func _make_radial_glow_texture(size: int) -> Texture2D:
	var image := Image.create(size, size, false, Image.FORMAT_RGBA8)
	image.fill(Color(0, 0, 0, 0))

	var center := Vector2(size * 0.5, size * 0.5)
	var radius := float(size) * 0.5

	for y in range(size):
		for x in range(size):
			var d := center.distance_to(Vector2(x + 0.5, y + 0.5))
			var a := clampf(1.0 - (d / radius), 0.0, 1.0)
			a = pow(a, 2.2) * 0.9
			image.set_pixel(x, y, Color(1, 1, 1, a))

	return ImageTexture.create_from_image(image)


func _update_flicker() -> void:
	var t := Time.get_ticks_msec() / 1000.0
	var flicker := 0.85 + 0.10 * sin(t * 7.3) + 0.06 * sin(t * 13.1)
	flicker = clampf(flicker, 0.65, 1.0)

	campfire_glow.modulate.a = 0.30 + 0.45 * flicker
	if _campfire_shadow_light != null:
		_campfire_shadow_light.energy = 1.70 + 1.00 * flicker
	if _campfire_fill_light != null:
		_campfire_fill_light.energy = 1.35 + 0.85 * flicker


func _apply_full_body_outline(sprite: Sprite2D) -> void:

	if sprite == null:
		return
	if sprite.material is ShaderMaterial:
		var sm := sprite.material as ShaderMaterial
		if sm.shader == OUTLINE_SHADER:
			return
	var mat := ShaderMaterial.new()
	mat.shader = OUTLINE_SHADER

	mat.set_shader_parameter("outline_color", Color(0.10, 0.09, 0.09, 1.0))
	mat.set_shader_parameter("thickness_px", 2.0)

	mat.set_shader_parameter("alpha_threshold", 0.001)
	sprite.material = mat


func _apply_outline_to_canvas_item(item: CanvasItem, thickness: float) -> void:
	if item == null:
		return
	if item.material is ShaderMaterial:
		var sm := item.material as ShaderMaterial
		if sm.shader == OUTLINE_SHADER:
			return
	var mat := ShaderMaterial.new()
	mat.shader = OUTLINE_SHADER
	mat.set_shader_parameter("outline_color", Color(0.10, 0.09, 0.09, 1.0))
	mat.set_shader_parameter("thickness_px", thickness)
	mat.set_shader_parameter("alpha_threshold", 0.001)
	item.material = mat


func _light2d_mask_props(light: PointLight2D) -> Dictionary:


	var cls := light.get_class()
	if _light2d_mask_props_cache.has(cls):
		return _light2d_mask_props_cache[cls]

	var props := {}
	for p in light.get_property_list():
		props[p.name] = true
	_light2d_mask_props_cache[cls] = props
	return props


func _set_light2d_item_masks(light: PointLight2D, items_mask: int, shadows_mask: int) -> void:
	if light == null:
		return
	var props := _light2d_mask_props(light)


	if props.has("item_cull_mask"):
		light.set("item_cull_mask", items_mask)
	elif props.has("range_item_cull_mask"):
		light.set("range_item_cull_mask", items_mask)
	elif props.has("cull_mask"):
		light.set("cull_mask", items_mask)

	if shadows_mask <= 0:

		if props.has("shadow_item_cull_mask"):
			light.set("shadow_item_cull_mask", 0)
		elif props.has("shadow_cull_mask"):
			light.set("shadow_cull_mask", 0)
		return

	if props.has("shadow_item_cull_mask"):
		light.set("shadow_item_cull_mask", shadows_mask)
	elif props.has("shadow_cull_mask"):
		light.set("shadow_cull_mask", shadows_mask)


func _apply_shadow_softness(light: PointLight2D) -> void:

	if light == null:
		return
	var props := _light2d_mask_props(light)


	if props.has("shadow_filter"):


		light.set("shadow_filter", 2)
	if props.has("shadow_filter_smooth"):
		light.set("shadow_filter_smooth", 16.0)
	if props.has("shadow_filter_size"):
		light.set("shadow_filter_size", 12.0)


func _ensure_world_bounds() -> void:

	var world: Node2D = $World
	if world == null:
		return
	var existing := world.get_node_or_null("WorldBounds")
	var root: Node2D = existing if existing is Node2D else null
	if root == null:
		root = Node2D.new()
		root.name = "WorldBounds"
		world.add_child(root)

	var center := Vector2(320, 180)
	var half := Vector2(float(BACKDROP_SIZE.x) * BACKDROP_SCALE * 0.5, float(BACKDROP_SIZE.y) * BACKDROP_SCALE * 0.5)
	var margin := 10.0
	var thickness := 24.0

	_ensure_bound_rect(root, "Top", center + Vector2(0, -half.y - thickness * 0.5 + margin), Vector2(half.x * 2.0, thickness))
	_ensure_bound_rect(root, "Bottom", center + Vector2(0, half.y + thickness * 0.5 - margin), Vector2(half.x * 2.0, thickness))
	_ensure_bound_rect(root, "Left", center + Vector2(-half.x - thickness * 0.5 + margin, 0), Vector2(thickness, half.y * 2.0))
	_ensure_bound_rect(root, "Right", center + Vector2(half.x + thickness * 0.5 - margin, 0), Vector2(thickness, half.y * 2.0))


func _ensure_bound_rect(parent: Node2D, name: String, pos: Vector2, size: Vector2) -> void:
	var existing := parent.get_node_or_null(name)
	var body: StaticBody2D = existing if existing is StaticBody2D else null
	if body == null:
		body = StaticBody2D.new()
		body.name = name
		parent.add_child(body)
		var cs := CollisionShape2D.new()
		cs.name = "CollisionShape2D"
		body.add_child(cs)

	body.collision_layer = 1
	body.collision_mask = 1
	body.position = pos

	var cs: CollisionShape2D = body.get_node_or_null("CollisionShape2D")
	if cs == null:
		cs = CollisionShape2D.new()
		cs.name = "CollisionShape2D"
		body.add_child(cs)
	var rect := cs.shape if cs.shape is RectangleShape2D else RectangleShape2D.new()
	rect.size = size
	cs.shape = rect


func _set_occluder_mask(occ: LightOccluder2D, mask: int) -> void:
	if occ == null:
		return

	var props := {}
	for p in occ.get_property_list():
		props[p.name] = true
	if props.has("occluder_light_mask"):
		occ.set("occluder_light_mask", mask)
	elif props.has("light_mask"):
		occ.set("light_mask", mask)


func _open_merchant_dialogue() -> void:
	if ui_root == null:
		return
	ui_root.show_dialogue(
		"\"I used to be an adventurer like you. Then I took an arrow in the knee...\"",
		_load_merchant_portrait(),
		[
			{"id": "spend_gold", "text": "Spend Gold"},
			{"id": "depart", "text": "Depart (20 min)"},
		]
	)
	_sync_player_input_enabled()


func _on_dialogue_choice_selected(choice_id: StringName) -> void:
	match choice_id:
		&"spend_gold":
			_open_shop()
		&"depart":
			_depart_run()
		_:
			_open_shop()


func _open_shop() -> void:
	if ui_root == null:
		return
	ui_root.open_shop(_sample_shop_items())
	_sync_player_input_enabled()


func _sample_shop_items() -> Array[Dictionary]:
	return [
		{"id": "base_health", "name": "Base Health", "cost": 50, "icon": _shop_icons.get(&"base_health", null)},
		{"id": "move_speed", "name": "Move Speed", "cost": 75, "icon": _shop_icons.get(&"move_speed", null)},
		{"id": "magnet", "name": "Magnet Radius", "cost": 60, "icon": _shop_icons.get(&"magnet", null)},
		{"id": "crit_chance", "name": "Critical Hit %", "cost": 120, "icon": _shop_icons.get(&"crit_chance", null)},
	]


func _on_shop_item_selected(item_id: StringName) -> void:
	if ui_root == null:
		return
	ui_root.close_shop()
	ui_root.show_dialogue(
		"this is a placeholder!!\n(You clicked: %s)" % String(item_id),
		_load_merchant_portrait()
	)
	_sync_player_input_enabled()


func _depart_run() -> void:
	get_tree().change_scene_to_file(RUN_SCENE_PATH)


func _on_ui_closed() -> void:
	call_deferred("_sync_player_input_enabled")


func _sync_player_input_enabled() -> void:
	if player == null:
		return
	player.set("input_enabled", not _ui_blocking())


func _load_merchant_portrait() -> Texture2D:
	if _merchant_portrait != null:
		return _merchant_portrait
	_merchant_portrait = PNG_LOADER.load_texture(MERCHANT_PORTRAIT_PATH)
	if _merchant_portrait != null:
		return _merchant_portrait
	return null


func _load_shop_icons() -> void:
	var t: Texture2D
	t = PNG_LOADER.load_texture(SHOP_ICON_BASE_HEALTH)
	_shop_icons[&"base_health"] = t
	t = PNG_LOADER.load_texture(SHOP_ICON_MOVE_SPEED)
	_shop_icons[&"move_speed"] = t
	t = PNG_LOADER.load_texture(SHOP_ICON_MAGNET_RADIUS)
	_shop_icons[&"magnet"] = t
	t = PNG_LOADER.load_texture(SHOP_ICON_CRIT_HIT)
	_shop_icons[&"crit_chance"] = t


func _update_hint() -> void:
	if ui_root != null and _ui_blocking():

		hint_label.visible = false
	elif _player_near_merchant:
		hint_label.text = "E: talk to merchant"
		hint_label.visible = true
	else:
		hint_label.text = "WASD/Arrows: move - E: talk"

		hint_label.visible = false


func _ui_blocking() -> bool:
	if ui_root == null:
		return false
	if not ui_root.has_method("is_blocking_input"):
		return false
	return bool(ui_root.call("is_blocking_input"))


func _ensure_interact_prompt() -> void:
	var existing := merchant.get_node_or_null("InteractPrompt")
	_interact_prompt = existing as Sprite2D if existing is Sprite2D else null
	if _interact_prompt != null:
		return

	_interact_prompt = Sprite2D.new()
	_interact_prompt.name = "InteractPrompt"
	_interact_prompt.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_interact_prompt.z_index = 50
	_interact_prompt.light_mask = 2
	_interact_prompt.position = Vector2(0, -40)
	_interact_prompt.visible = false
	_interact_prompt.texture = _make_e_prompt_texture()
	merchant.add_child(_interact_prompt)


func _make_e_prompt_texture() -> Texture2D:

	var w := 16
	var h := 16
	var img := Image.create(w, h, false, Image.FORMAT_RGBA8)
	img.fill(Color(0, 0, 0, 0))

	var bg := Color(0.96, 0.86, 0.65, 1.0)
	var border := Color(0.20, 0.12, 0.08, 1.0)
	var ink := Color(0.12, 0.08, 0.06, 1.0)


	for y in range(2, 14):
		for x in range(2, 14):
			img.set_pixel(x, y, bg)
	for x in range(3, 13):
		img.set_pixel(x, 2, bg)
		img.set_pixel(x, 13, bg)
	for y in range(3, 13):
		img.set_pixel(2, y, bg)
		img.set_pixel(13, y, bg)

	for x in range(3, 13):
		img.set_pixel(x, 1, border)
		img.set_pixel(x, 14, border)
	for y in range(3, 13):
		img.set_pixel(1, y, border)
		img.set_pixel(14, y, border)
	img.set_pixel(2, 2, border)
	img.set_pixel(13, 2, border)
	img.set_pixel(2, 13, border)
	img.set_pixel(13, 13, border)


	for x in range(5, 11):
		img.set_pixel(x, 5, ink)
		img.set_pixel(x, 8, ink)
		img.set_pixel(x, 11, ink)
	for y in range(5, 12):
		img.set_pixel(5, y, ink)

	return ImageTexture.create_from_image(img)


func _update_interact_prompt(delta: float) -> void:
	if _interact_prompt == null:
		return

	var should_show: bool = _player_near_merchant and not _ui_blocking()
	_interact_prompt.visible = should_show
	if not should_show:
		return

	_prompt_t += delta
	var bob := sin(_prompt_t * 6.0) * 1.5
	_interact_prompt.position = Vector2(0, -40 + bob)
