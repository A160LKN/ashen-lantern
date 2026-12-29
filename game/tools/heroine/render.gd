extends SceneTree
## Renders jobs from a JSON file: godot --path game -s tools/heroine/render.gd -- jobs.json
## A job: {"out", "w", "h", "set": {uniform: value}}, optional "shader", "raw" (no smoothing), "transparent" and "textures".
## Tiles keep every GPU call short.

const TILE: int = 200
const SUPERSAMPLE: int = 2


func _init() -> void:
	_run.call_deferred()


func _run() -> void:
	var path: String = OS.get_cmdline_user_args()[0]
	var jobs: Array = JSON.parse_string(FileAccess.get_file_as_string(path))
	for job: Dictionary in jobs:
		await _render(job, load(job.get("shader", "res://tools/heroine/heroine.gdshader")))
	quit()


func _render(job: Dictionary, shader: Shader) -> void:
	var raw: bool = job.get("raw", false)
	var size: Vector2i = Vector2i(int(job["w"]), int(job["h"])) * (1 if raw else SUPERSAMPLE)
	var material: ShaderMaterial = ShaderMaterial.new()
	material.shader = shader
	material.set_shader_parameter("image_size", Vector2(size))
	var values: Dictionary = job["set"]
	for key: String in values:
		var value: Variant = values[key]
		if value is Array:
			value = [Vector2(value[0], value[1]), Vector3(value[0], value[1], value[-1]), Vector4(value[0], value[1], value[-2], value[-1])][value.size() - 2]
		elif key in ["only", "debug", "who", "prop", "figures"]:
			value = int(value)
		material.set_shader_parameter(key, value)
	for key: String in job.get("textures", {}):
		material.set_shader_parameter(key, ImageTexture.create_from_image(Image.load_from_file(job["textures"][key])))
	var view: SubViewport = SubViewport.new()
	view.size = size
	view.transparent_bg = job.get("transparent", false)
	view.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	view.render_target_clear_mode = SubViewport.CLEAR_MODE_ONCE
	var rect: ColorRect = ColorRect.new()
	rect.material = material
	view.add_child(rect)
	root.add_child(view)
	await process_frame
	await process_frame
	for y: int in range(0, size.y, TILE):
		for x: int in range(0, size.x, TILE):
			rect.position = Vector2(x, y)
			rect.size = Vector2(TILE, TILE)
			await process_frame
	await RenderingServer.frame_post_draw
	await process_frame
	await RenderingServer.frame_post_draw
	var image: Image = view.get_texture().get_image()
	if not raw:
		image.resize(int(job["w"]), int(job["h"]), Image.INTERPOLATE_LANCZOS)
	print(job["out"], " ", error_string(image.save_png(job["out"])))
	view.queue_free()
