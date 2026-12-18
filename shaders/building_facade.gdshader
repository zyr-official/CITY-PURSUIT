shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;

uniform vec4 base_tint : source_color = vec4(0.28, 0.32, 0.36, 1.0);
uniform float window_seed = 0.0;
varying vec3 world_position;
varying vec3 world_normal;

float hash21(vec2 p) {
    p = fract(p * vec2(123.34, 456.21) + window_seed);
    p += dot(p, p + 45.32);
    return fract(p.x * p.y);
}

void vertex() {
    world_position = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
    world_normal = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
}

void fragment() {
    vec3 n = normalize(world_normal);
    float side_x = step(abs(n.z), abs(n.x));
    float facade = 1.0 - abs(n.y);
    float horizontal = mix(world_position.x, world_position.z, side_x);
    vec2 grid = vec2(horizontal / 3.2, world_position.y / 4.5);
    vec2 cell = fract(grid);
    float window_mask = step(0.16, cell.x) * (1.0 - step(0.83, cell.x))
        * step(0.20, cell.y) * (1.0 - step(0.80, cell.y));
    float wall_face = smoothstep(0.25, 0.82, facade);
    float lit = step(0.58, hash21(floor(grid)));
    vec3 glass = mix(vec3(0.025,0.055,0.085), vec3(0.42,0.57,0.68), lit * 0.22);
    vec3 wall = base_tint.rgb;
    float concrete_grain = (hash21(floor(world_position.xz * 7.0)) - 0.5) * 0.045;
    wall += vec3(concrete_grain);
    vec3 color = mix(wall, glass, window_mask * wall_face);
    float sill = smoothstep(0.02,0.06,abs(cell.y - 0.18)) * (1.0 - smoothstep(0.08,0.12,abs(cell.y - 0.18)));
    color = mix(color, wall * 0.72, sill * wall_face * 0.22);
    ALBEDO = color;
    ROUGHNESS = mix(0.88, 0.28, window_mask * wall_face);
    METALLIC = 0.08 * window_mask * wall_face;
    EMISSION = glass * window_mask * wall_face * lit * 0.055;
}
