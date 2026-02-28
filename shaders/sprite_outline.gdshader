shader_type canvas_item;


uniform vec4 outline_color : source_color = vec4(0.06, 0.06, 0.07, 1.0);


uniform float thickness_px = 1.0;
uniform float alpha_threshold = 0.05;

void fragment() {
	vec4 src = texture(TEXTURE, UV);
	float a = src.a;

	vec4 out_col = src;


	if (a <= alpha_threshold) {
		vec2 px = TEXTURE_PIXEL_SIZE * thickness_px;
		float hit = 0.0;

		hit = max(hit, texture(TEXTURE, UV + vec2( px.x, 0.0)).a);
		hit = max(hit, texture(TEXTURE, UV + vec2(-px.x, 0.0)).a);
		hit = max(hit, texture(TEXTURE, UV + vec2(0.0,  px.y)).a);
		hit = max(hit, texture(TEXTURE, UV + vec2(0.0, -px.y)).a);
		hit = max(hit, texture(TEXTURE, UV + vec2( px.x,  px.y)).a);
		hit = max(hit, texture(TEXTURE, UV + vec2(-px.x,  px.y)).a);
		hit = max(hit, texture(TEXTURE, UV + vec2( px.x, -px.y)).a);
		hit = max(hit, texture(TEXTURE, UV + vec2(-px.x, -px.y)).a);

		if (hit > alpha_threshold) {
			out_col = outline_color;
		} else {
			out_col = vec4(0.0);
		}
	}

	COLOR = out_col;
}
