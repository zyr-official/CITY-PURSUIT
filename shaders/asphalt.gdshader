shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;

uniform vec4 road_tint : source_color = vec4(0.115, 0.125, 0.14, 1.0);\nvarying vec3 world_pos;\n\nvoid vertex() {\n    world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;\n}

float hash21(vec2 p) {
    p = fract(p * vec2(123.34, 456.21));
    p += dot(p, p + 45.32);
    return fract(p.x * p.y);
}

void fragment() {
    vec3 world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
    vec2 p = world_pos.xz;
    float grain = hash21(floor(p * 5.0));
    float grit = hash21(floor(p * 34.0));
    float patch = hash21(floor(p * 0.42));
    float fine = (grain - 0.5) * 0.075 + (grit - 0.5) * 0.035;
    float wear = smoothstep(0.25, 0.82, patch) * 0.035;
    vec3 asphalt = road_tint.rgb + vec3(fine - wear);
    ALBEDO = max(asphalt, vec3(0.025));
    ROUGHNESS = 0.94;
    METALLIC = 0.0;
}
