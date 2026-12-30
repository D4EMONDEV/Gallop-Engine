// La couleur d'une forme à plat : à quelle distance de son bord est ce pixel ?
#version 450
layout(location = 0) in vec2 at;
layout(location = 1) in vec2 onImage;
layout(location = 2) flat in vec4 place;
layout(location = 3) flat in vec4 spot;
layout(location = 4) flat in vec4 color;
layout(location = 5) flat in vec4 more;
layout(location = 6) flat in vec4 clip;
layout(location = 0) out vec4 result;
layout(set = 0, binding = 0) uniform sampler2D picture;

float toBox(vec2 p, vec2 halfSize, float radius) {
    vec2 q = abs(p) - halfSize + radius;
    return length(max(q, 0)) + min(max(q.x, q.y), 0) - radius;
}

float toLine(vec2 p, vec2 a, vec2 b) {
    vec2 ab = b - a, ap = p - a;
    return length(ap - ab * clamp(dot(ap, ab) / max(dot(ab, ab), 1e-6), 0, 1));
}

float toTriangle(vec2 p, vec2 a, vec2 b, vec2 c) {
    float turn = sign((b.x - a.x) * (c.y - a.y) - (b.y - a.y) * (c.x - a.x));
    vec2 ab = b - a, bc = c - b, ca = a - c;
    float inside = min(min(turn * (ab.x * (p.y - a.y) - ab.y * (p.x - a.x)), turn * (bc.x * (p.y - b.y) - bc.y * (p.x - b.x))), turn * (ca.x * (p.y - c.y) - ca.y * (p.x - c.x)));
    float d = min(min(toLine(p, a, b), toLine(p, b, c)), toLine(p, c, a));
    return inside > 0 ? -d : d;
}

void main() {
    vec2 p = gl_FragCoord.xy;
    if (p.x < clip.x || p.y < clip.y || p.x > clip.z || p.y > clip.w) { discard; }
    int kind = int(more.w);
    result = color;
    if (kind == 1) { result.a *= texture(picture, onImage).a; return; }
    float d;
    if (kind == 3) { d = toLine(at, place.xy, place.zw) - more.x / 2; }
    else if (kind == 4) { d = toTriangle(at, place.xy, place.zw, spot.xy); }
    else { d = toBox(at - place.xy - place.zw / 2, place.zw / 2, min(more.x, min(place.z, place.w) / 2)); }
    if (kind == 2) { result *= texture(picture, onImage); if (more.x == 0) { return; } }
    if (kind == 0 && more.z > 0) { result.a *= 1 - smoothstep(-more.z, more.z, d); return; }
    result.a *= clamp(0.5 - d, 0, 1);
    if (kind == 0 && more.y > 0) { result.a *= clamp(0.5 + d + more.y, 0, 1); }
}
