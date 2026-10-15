@tool
extends RefCounted

const SURFACE = preload("res://assets/materials/urban_surface.gdshader")
static var _cache: Dictionary = {}
static var _grain: NoiseTexture2D

static func surface(color: Color, finish: int = 0) -> Material:
	var key: String = color.to_html(true) + "-%d" % finish
	if not _cache.has(key):
		if _grain == null:
			var noise := FastNoiseLite.new()
			noise.seed = 42819
			noise.frequency = 0.18
			_grain = NoiseTexture2D.new()
			_grain.width = 256
			_grain.height = 256
			_grain.noise = noise
			_grain.seamless = true
			_grain.generate_mipmaps = true
		var result := ShaderMaterial.new()
		result.shader = SURFACE
		result.set_shader_parameter("base_color", color)
		result.set_shader_parameter("grain", _grain)
		result.set_shader_parameter("finish", finish)
		_cache[key] = result
	return _cache[key] as Material

static func box_finish(size: Vector3, color: Color) -> int:
	if size.y < 0.65 and maxf(size.x, size.z) > 12:
		if color.v < 0.43:
			return 4
		if color.g > color.r * 1.03 and color.g > color.b * 1.03:
			return 6
		return 3
	return 0
