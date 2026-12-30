// Une surface ordinaire, avec des lignes tous les mètres, aussi fines de loin que de près.
#version 450
#include "scene.glsl"

float lines(vec2 p) {
    vec2 w = fwidth(p);
    vec2 d = abs(fract(p - 0.5) - 0.5) / max(w, 1e-5);
    return (1 - min(min(d.x, d.y), 1)) * (1 - smoothstep(0.2, 0.6, max(w.x, w.y)));
}

void main() {
    vec3 n = facing();
    vec3 a = abs(n);
    vec2 p = a.y > a.x && a.y > a.z ? place.xz : a.x > a.z ? place.zy : place.xy;
    vec4 c = color * texture(picture, spot);
    c.rgb *= 1 - 0.3 * lines(p);
    result = lit(c, n);
}
