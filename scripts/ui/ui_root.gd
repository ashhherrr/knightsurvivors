@tool
class_name KSUIRoot
extends CanvasLayer

signal dialogue_choice_selected(choice_id: StringName)
signal dialogue_closed
signal shop_closed
signal shop_item_selected(item_id: StringName)

@export var dialogue_margin_px := 9.0
@export var dialogue_box_scale := 3.2
@export var dialogue_box_scale_small := 2.0

@onready var root: Control = $Root
@onready var dialogue_box := $Root/DialogueBox
@onready var shop_panel := $Root/ShopPanel


func _ready() -> void:
	layer = 10
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	get_viewport().size_changed.connect(_layout_dialogue)

	dialogue_box.choice_selected.connect(_on_dialogue_choice_selected)
	dialogue_box.closed.connect(_on_dialogue_closed)
	shop_panel.closed.connect(_on_shop_closed)
	shop_panel.item_selected.connect(_on_shop_item_selected)

	_layout_dialogue()


func is_blocking_input() -> bool:
	return dialogue_box.is_open() or shop_panel.is_open()


func show_dialogue(text: String, portrait_texture: Texture2D = null, choices: Array = []) -> void:
	_layout_dialogue()
	if shop_panel != null and shop_panel.is_open():
		shop_panel.close_shop()
	dialogue_box.open_dialogue(text, portrait_texture, _to_dict_array(choices))


func close_dialogue() -> void:
	dialogue_box.close_dialogue()


func open_shop(items: Array) -> void:
	if dialogue_box != null and dialogue_box.is_open():
		dialogue_box.close_dialogue()
	shop_panel.open_shop(_to_dict_array(items))


func close_shop() -> void:
	shop_panel.close_shop()


func _layout_dialogue() -> void:
	if dialogue_box == null:
		return
	var vp := get_viewport().get_visible_rect().size
	var base := Vector2(128, 64)


	var s_i := int(floor(dialogue_box_scale))
	if vp.x < 340 or vp.y < 220:
		s_i = int(floor(dialogue_box_scale_small))
	s_i = maxi(1, s_i)

	if dialogue_box.has_method("set_pixel_scale"):
		dialogue_box.call("set_pixel_scale", s_i)

	dialogue_box.scale = Vector2.ONE
	var scaled := base * float(s_i)
	dialogue_box.position = Vector2(round((vp.x - scaled.x) * 0.5), round(vp.y - scaled.y - dialogue_margin_px) - 1)

static func _to_dict_array(values: Array) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for v in values:
		if v is Dictionary:
			var d: Dictionary = v
			out.append(d)
	return out


func _on_dialogue_choice_selected(id: StringName) -> void:
	dialogue_choice_selected.emit(id)


func _on_dialogue_closed() -> void:
	dialogue_closed.emit()


func _on_shop_closed() -> void:
	shop_closed.emit()


func _on_shop_item_selected(item_id: StringName) -> void:
	shop_item_selected.emit(item_id)
