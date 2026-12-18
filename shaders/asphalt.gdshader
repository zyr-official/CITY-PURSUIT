shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;

uniform vec4 road_tint : source_color = vec4(0.115, 0.125, 0.14, 1.0);
uniform float texture_scale = 1.0;
varying vec3 world_pos;

float hash21(vec2 p) {
    p = fract(p * vec2(123.34, 456.21));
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

float fbm(vec2 p) {
    float v = 0.0;
    float a = 0.5;
    for (int i = 0; i < 4; i++) {
        v += noise21(p) * a;
        p *= 2.03;
        a *= 0.5;
    }
    return v;
}

void vertex() {
    world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
    vec2 p = world_pos.xz * 0.72 * texture_scale;
    float broad = fbm(p * 0.22);
    float grain = noise21(p * 7.0);
    float grit = hash21(floor(p * 31.0));
    float aggregate = noise21(p * 18.0);
    float fine_stone = hash21(floor(p * 58.0));
    float crack_noise = abs(noise21(p * vec2(0.8, 8.0)) - 0.5);
    float hairline_cracks = 1.0 - smoothstep(0.009, 0.038, crack_noise);
    float patch_wear = smoothstep(0.52, 0.76, broad);
    float tar_patch = smoothstep(0.62, 0.79, noise21(p * 0.42 + vec2(17.0, 9.0)));
    vec3 asphalt = road_tint.rgb;
    asphalt *= 0.76 + broad * 0.38;
    asphalt += vec3((grain - 0.5) * 0.075 + (grit - 0.5) * 0.045);
    asphalt += vec3((aggregate - 0.5) * 0.065 + (fine_stone - 0.5) * 0.018);
    asphalt = mix(asphalt, asphalt * 0.48, hairline_cracks * 0.24);
    asphalt = mix(asphalt, asphalt * 0.76, tar_patch * 0.16);
    asphalt = mix(asphalt, asphalt + vec3(0.045,0.041,0.034), patch_wear * 0.24);
    ALBEDO = max(asphalt, vec3(0.018));
    ROUGHNESS = 0.96;
    METALLIC = 0.0;
}
