shader_type canvas_item;
// A territory under attack: the part behind the front line is in the attacker's
// colour (striped), the rest in the defender's. The front line glows.

uniform vec4 att_color : source_color = vec4(0.96, 0.73, 0.26, 1.0);
uniform vec4 def_color : source_color = vec4(0.49, 0.53, 0.59, 1.0);
uniform vec2 origin = vec2(0.0);
uniform vec2 dir = vec2(1.0, 0.0);
uniform float cut = 0.0;
uniform float line_w = 1.2;
uniform float stripe = 3.0;
uniform float wobble = 1.2;
uniform float time_s = 0.0;

varying vec2 wpos;

void vertex() {
	wpos = VERTEX;
}

void fragment() {
	vec2 perp = vec2(-dir.y, dir.x);
	float along = dot(wpos - origin, perp);
	float w = sin(along * 0.35) * wobble + sin(along * 0.9 + 1.7) * wobble * 0.4;
	float d = dot(wpos - origin, dir) - w;
	vec4 c = def_color;
	if (d < cut) {
		c = att_color;
		float s = step(0.5, fract((wpos.x + wpos.y) / stripe));
		c.rgb = mix(c.rgb, c.rgb * 0.82, s * 0.7);
	}
	float g = 1.0 - smoothstep(0.0, line_w, abs(d - cut));
	float pulse = 0.75 + 0.25 * sin(time_s * 4.0);
	c.rgb = mix(c.rgb, vec3(1.0, 0.93, 0.78), g * pulse);
	COLOR = c;
}
