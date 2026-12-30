#version 450
#include "frame.glsl"
layout(location = 0) in vec3 place;
layout(location = 1) in vec3 normal;
layout(location = 2) flat in vec4 color;
layout(location = 0) out vec4 result;

// Des lignes tous les mètres, aussi fines de loin que de près.
float lines(vec2 p) {
    vec2 w = fwidth(p);
    vec2 d = abs(fract(p - 0.5) - 0.5) / max(w, 1e-5);
    return (1 - min(min(d.x, d.y), 1)) * (1 - smoothstep(0.2, 0.6, max(w.x, w.y)));
}

void main() {
    vec3 n = normalize(normal);
    vec3 base = color.rgb;
    if (color.a > 0) {
        vec3 a = abs(n);
        vec2 p = a.y > a.x && a.y > a.z ? place.xz : a.x > a.z ? place.zy : place.xy;
        base *= 1 - color.a * lines(p);
    }
    vec3 around = mix(vec3(0.55, 0.5, 0.45), mix(sky.rgb, vec3(1), 0.5), n.y * 0.5 + 0.5);
    vec3 lit = base * (around * sun.w + light.rgb * max(dot(n, sun.xyz), 0));
    vec3 toward = place - eye.xyz;
    float far = length(toward);
    vec3 d = toward / far;
    result = vec4(mix(skyAt(vec3(d.x, max(d.y, 0), d.z)), lit, exp(-far * eye.w)), 1);
}
