extends Node2D


func _process(_delta: float) -> void:
	if Input.is_action_just_pressed("pause") or Input.is_action_just_pressed("interact"):
		get_tree().change_scene_to_file("res://scenes/hub/hub.tscn")

