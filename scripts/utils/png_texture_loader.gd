class_name KSPngTextureLoader
extends RefCounted

static func load_texture(res_path: String) -> Texture2D:


	var abs_path := ProjectSettings.globalize_path(res_path)
	if FileAccess.file_exists(abs_path):
		var img := Image.new()
		if img.load(abs_path) == OK:
			return ImageTexture.create_from_image(img)

	if ResourceLoader.exists(res_path):
		var imported := ResourceLoader.load(res_path, "", ResourceLoader.CACHE_MODE_IGNORE)
		if imported is Texture2D:
			return imported

	return null
