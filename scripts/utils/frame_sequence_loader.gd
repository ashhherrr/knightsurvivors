class_name KSFrameSequenceLoader
extends RefCounted

const PNG_LOADER := preload("res://scripts/utils/png_texture_loader.gd")

static func load_sequence(dir_path: String) -> Array[Texture2D]:
	var dir := DirAccess.open(dir_path)
	if dir == null:
		return []

	var files := dir.get_files()
	files.sort()

	var frames: Array[Texture2D] = []
	for f in files:
		var lf := f.to_lower()
		if not lf.ends_with(".png"):
			continue
		var tex := PNG_LOADER.load_texture(dir_path.path_join(f))
		if tex != null:
			frames.append(tex)

	return frames
