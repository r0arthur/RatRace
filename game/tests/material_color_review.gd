extends Node3D

const Surfaces = preload("res://scripts/world/urban_materials.gd")
const Batcher = preload("res://scripts/world/world_visual_batcher.gd")

func _ready() -> void:
	if DisplayServer.get_name() == "headless":
		get_tree().quit(1)
		return
	get_tree().create_timer(10).timeout.connect(func() -> void: get_tree().quit(1))
	var environment := WorldEnvironment.new()
	environment.environment = Environment.new()
	environment.environment.background_mode = Environment.BG_COLOR
	environment.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	environment.environment.ambient_light_color = Color.WHITE
	environment.environment.ambient_light_energy = 1
	add_child(environment)
	var camera := Camera3D.new()
	camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	camera.keep_aspect = Camera3D.KEEP_WIDTH
	camera.size = 4.6
	camera.position = Vector3(0, 0, 3)
	add_child(camera)
	var tint := Color("99806b")
	for index: int in range(3):
		var box := BoxMesh.new()
		box.size = Vector3(0.9, 0.9, 0.1)
		var view := MeshInstance3D.new()
		view.mesh = box
		view.position.x = (index - 1) * 1.4
		var material: ShaderMaterial = Surfaces.surface(tint, 1).duplicate() as ShaderMaterial
		if index == 1:
			view.set_meta("static_batchable", true)
		elif index == 2:
			var arrays: Array = box.surface_get_arrays(0)
			var colors := PackedColorArray()
			colors.resize((arrays[Mesh.ARRAY_VERTEX] as PackedVector3Array).size())
			colors.fill(tint.srgb_to_linear())
			arrays[Mesh.ARRAY_COLOR] = colors
			var mesh := ArrayMesh.new()
			mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
			view.mesh = mesh
			material.set_shader_parameter("use_vertex_color", true)
		view.material_override = material
		add_child(view)
	add_child(Batcher.new())
	await get_tree().create_timer(1).timeout
	await RenderingServer.frame_post_draw
	var picture: Image = get_viewport().get_texture().get_image()
	var samples: Array[Color] = []
	for index: int in range(3):
		var pixel: Vector2 = camera.unproject_position(Vector3((index - 1) * 1.4, 0, 0.05))
		samples.append(picture.get_pixel(int(pixel.x), int(pixel.y)))
	var file := FileAccess.open("res://../artifacts/city/material_colors.json", FileAccess.WRITE)
	var matches: bool = absf(samples[0].r - samples[1].r) < 0.02 and absf(samples[0].g - samples[1].g) < 0.02 and absf(samples[0].b - samples[1].b) < 0.02
	file.store_string(JSON.stringify({"uniform": samples[0].to_html(), "batched": samples[1].to_html(), "linear_control": samples[2].to_html(), "matches": matches}, "\t"))
	file.close()
	print("MATERIAL_COLOR_REVIEW ", samples)
	get_tree().quit(0 if matches else 1)
