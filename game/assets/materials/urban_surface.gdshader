shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;
uniform vec4 base_color : source_color = vec4(0.5, 0.5, 0.5, 1.0);
uniform sampler2D grain : filter_linear_mipmap, repeat_enable;
uniform int finish = 0;
uniform bool use_vertex_color = false;
varying vec3 world_position;
varying vec3 world_normal;

void vertex() {
	world_position = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	world_normal = normalize(mat3(MODEL_MATRIX) * NORMAL);
}

void fragment() {
	vec3 axis = abs(world_normal);
	vec2 surface_uv = world_position.xz;
	if (axis.x > axis.y && axis.x > axis.z) surface_uv = world_position.zy;
	else if (axis.z > axis.y) surface_uv = world_position.xy;
	float variation = texture(grain, surface_uv * 0.35).r - 0.5;
	vec3 tint = use_vertex_color ? COLOR.rgb : base_color.rgb;
	ALBEDO = tint * (1.0 + variation * (finish == 1 ? 0.0 : 0.13));
	ROUGHNESS = 0.78;
	METALLIC = 0.0;
	SPECULAR = 0.35;
	if (finish == 1) {
		float fresnel = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 4.0);
		ALBEDO = mix(tint, vec3(0.44, 0.56, 0.64), fresnel * 0.45);
		ROUGHNESS = 0.16;
		METALLIC = 0.24;
	} else if (finish == 2) {
		ROUGHNESS = 0.38;
		METALLIC = 0.68;
	} else if (finish == 3) {
		ROUGHNESS = 0.94;
	} else if (finish == 4) {
		ALBEDO *= 1.0 + variation * 0.2;
		ROUGHNESS = 0.98;
	} else if (finish == 5 && axis.y < 0.7) {
		float row = floor(surface_uv.y / 0.45);
		vec2 block = fract(vec2(surface_uv.x / 1.2 + mod(row, 2.0) * 0.5, surface_uv.y / 0.45));
		ALBEDO *= mix(0.76, 1.0, step(0.02, block.x) * step(0.035, block.y));
		ROUGHNESS = 0.88;
	} else if (finish == 6) {
		ALBEDO *= 1.0 + (texture(grain, surface_uv * 0.055).r - 0.5) * 0.25;
		ROUGHNESS = 1.0;
	}
}
