shader_type canvas_item;

// Bumped intensity up so it's clearly visible
uniform float grain_amount : hint_range(0.0, 0.2) = 0.06;
uniform float grain_scale : hint_range(0.5, 10.0) = 2.0;

float random(vec2 p) {
    return fract(sin(dot(p, vec2(12.9898, 78.233))) * 43758.5453123);
}

void fragment() {
    vec4 base_color = COLOR;
    // Uses screen pixel coordinates instead of UV for crisp noise
    float noise = (random(floor(FRAGCOORD.xy / grain_scale)) - 0.5) * grain_amount;
    COLOR = vec4(base_color.rgb + vec3(noise), base_color.a);
}