shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;

uniform vec4 base_tint : source_color = vec4(0.28, 0.32, 0.36, 1.0);
uniform float window_seed = 0.0;
uniform float brick_amount : hint_range(0.0, 1.0) = 0.28;
varying vec3 world_position;
varying vec3 world_normal;

float hash21(vec2 p) {
    p = fract(p * vec2(123.34, 456.21) + window_seed);
    p += dot(p, p + 45.32);
    return fract(p.x * p.y);
}

float noise21(vec2 p) {
    vec2 i = floor(p);
    vec2 f = fract(p);
    f = f * f * (3.0 - 2.0 * f);
    return mix(mix(hash21(i), hash21(i + vec2(1.0,0.0)), f.x),
               mix(hash21(i + vec2(0.0,1.0)), hash21(i + vec2(1.0,1.0)), f.x), f.y);
}

void vertex() {
    world_position = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
    world_normal = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
}

void fragment() {
    vec3 n = abs(normalize(world_normal));
    float axis = step(n.x, n.z);
    float horizontal = mix(world_position.x, world_position.z, axis);
    vec2 facade_uv = vec2(horizontal, world_position.y);
    vec2 cell = fract(vec2(horizontal / 3.2, world_position.y / 4.5));
    vec2 coarse_uv = facade_uv * 0.62;
    float plaster = noise21(coarse_uv * 2.0) * 0.105
                  + noise21(coarse_uv * 9.0) * 0.042
                  + (hash21(floor(coarse_uv * 30.0)) - 0.5) * 0.04;
    float fine_grain = hash21(floor(facade_uv * 95.0)) - 0.5;
    float brick_row = mod(floor(facade_uv.y / 0.58), 2.0);
    float brick_x = facade_uv.x / 1.05 + brick_row * 0.5;
    vec2 brick_cell = fract(vec2(brick_x, facade_uv.y / 0.58));
    float mortar = step(0.955, brick_cell.x) + step(0.94, brick_cell.y);
    float brick_variation = 0.74 + hash21(floor(vec2(brick_x, facade_uv.y / 0.58))) * 0.42;
    vec3 brick = base_tint.rgb * vec3(1.08,0.83,0.68) * brick_variation;
    brick = mix(brick, base_tint.rgb * 0.55, clamp(mortar,0.0,1.0) * 0.55);
    vec3 plaster_color = base_tint.rgb * (0.88 + plaster + fine_grain * 0.035);
    float stain = smoothstep(0.62,0.94,noise21(vec2(horizontal*0.16,world_position.y*0.035)));
    float rain_streak = smoothstep(0.68,0.92,noise21(vec2(floor(horizontal*1.7),world_position.y*0.12)));
    plaster_color *= 1.0 - stain * 0.12 - rain_streak * 0.045;
    vec3 wall = mix(plaster_color, brick, brick_amount);

    float window_mask = step(0.16, cell.x) * (1.0 - step(0.83, cell.x))
        * step(0.20, cell.y) * (1.0 - step(0.80, cell.y));
    float wall_face = 1.0 - smoothstep(0.25, 0.82, n.y);
    float edge_x = min(cell.x - 0.16, 0.83 - cell.x);
    float edge_y = min(cell.y - 0.20, 0.80 - cell.y);
    float frame_mask = window_mask * (1.0 - smoothstep(0.025,0.055,min(edge_x,edge_y)));
    float mullion_v = window_mask * (1.0 - smoothstep(0.012,0.035,abs(cell.x-0.495)));
    float mullion_h = window_mask * (1.0 - smoothstep(0.012,0.035,abs(cell.y-0.50)));
    float lit = step(0.58, hash21(floor(vec2(horizontal / 3.2, world_position.y / 4.5))));
    float reflection_band = 0.5 + 0.5 * sin(world_position.y * 0.42 + horizontal * 0.16);
    vec3 glass = mix(vec3(0.008,0.022,0.038), vec3(0.34,0.55,0.69), 0.20 + lit * 0.26 + reflection_band * 0.12);
    float window_area = window_mask * wall_face;
    vec3 color = mix(wall, glass, window_area);
    vec3 frame_color = mix(base_tint.rgb * 0.48, vec3(0.68,0.72,0.72), 0.48);
    color = mix(color, frame_color, max(frame_mask,max(mullion_v*0.8,mullion_h*0.8)) * wall_face);
    float slab_line = 1.0 - smoothstep(0.012,0.04,abs(fract(world_position.y/3.5)-0.08));
    color = mix(color, base_tint.rgb*0.72, slab_line * wall_face * 0.16);
    ALBEDO = color;
    ROUGHNESS = mix(0.92, 0.22, window_area);
    METALLIC = 0.08 * window_area;
    EMISSION = glass * window_area * lit * 0.095;
}
