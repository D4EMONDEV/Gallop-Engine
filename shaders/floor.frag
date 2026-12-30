// Le sol de l'éditeur : des lignes tous les mètres, d'autres tous les dix, et les deux axes. On voit au travers.
#version 450
#include "scene.glsl"

float lines(vec2 p, float width) {
    vec2 w = fwidth(p);
    vec2 d = abs(fract(p - 0.5) - 0.5) / max(w * width, 1e-5);
    return (1 - min(min(d.x, d.y), 1)) * (1 - smoothstep(0.25, 0.7, max(w.x, w.y)));
}

void main() {
    vec2 p = place.xz;
    vec2 w = fwidth(p);
    float far = 1 - smoothstep(30, 140, length(eye - place));
    float a = max(lines(p, 1) * 0.28, lines(p / 10, 1.4) * 0.5) * far;
    vec3 c = vec3(0.62, 0.66, 0.72);
    float onX = 1 - min(abs(p.y) / (w.y * 1.5), 1), onZ = 1 - min(abs(p.x) / (w.x * 1.5), 1);
    if (onX > 0) { c = mix(c, vec3(0.94, 0.42, 0.38), onX); a = max(a, onX * 0.8 * far); }
    if (onZ > 0) { c = mix(c, vec3(0.42, 0.62, 0.98), onZ); a = max(a, onZ * 0.8 * far); }
    result = vec4(c, a);
}
