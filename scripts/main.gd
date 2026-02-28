extends Node

const HUB_SCENE_PATH := "res://scenes/hub/hub.tscn"
const INPUT_DEFAULTS := preload("res://scripts/input_defaults.gd")


func _ready() -> void:

	INPUT_DEFAULTS.ensure_default_actions()

	call_deferred("_go_to_hub")


func _go_to_hub() -> void:
	get_tree().change_scene_to_file(HUB_SCENE_PATH)
