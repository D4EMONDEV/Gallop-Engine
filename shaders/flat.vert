// Une forme à plat : un rectangle autour d'elle, un pixel plus grand pour des bords lisses. Voir render/front.gp.
#version 450
layout(location = 0) in vec4 place;     // son coin et sa taille ; ou les deux bouts d'un trait ; ou deux coins d'un triangle
layout(location = 1) in vec4 spot;      // sa place dans l'image ; ou le troisième coin
layout(location = 2) in vec4 color;
layout(location = 3) in vec4 more;      // son arrondi, l'épaisseur de son bord, son flou, et sa sorte
layout(location = 4) in vec4 clip;      // rien ne se voit hors de ce cadre
layout(push_constant) uniform Values { vec2 screen; };

layout(location = 0) out vec2 at;
layout(location = 1) out vec2 onImage;
layout(location = 2) flat out vec4 placeOut;
layout(location = 3) flat out vec4 spotOut;
layout(location = 4) flat out vec4 colorOut;
layout(location = 5) flat out vec4 moreOut;
layout(location = 6) flat out vec4 clipOut;

void main() {
    vec2 corner = vec2(gl_VertexIndex & 1, gl_VertexIndex >> 1);
    int kind = int(more.w);
    if (kind == 3) {
        vec2 way = place.zw - place.xy;
        way = length(way) > 1e-4 ? normalize(way) : vec2(1, 0);
        float reach = more.x / 2 + 1;
        at = mix(place.xy - way * reach, place.zw + way * reach, corner.x) + vec2(-way.y, way.x) * (corner.y * 2 - 1) * reach;
    } else if (kind == 4) {
        vec2 low = min(min(place.xy, place.zw), spot.xy) - 1, high = max(max(place.xy, place.zw), spot.xy) + 1;
        at = mix(low, high, corner);
    } else {
        float reach = kind == 0 ? 1 + more.z : 0;
        at = mix(place.xy - reach, place.xy + place.zw + reach, corner);
    }
    onImage = mix(spot.xy, spot.zw, corner);
    placeOut = place; spotOut = spot; colorOut = color; moreOut = more; clipOut = clip;
    gl_Position = vec4(at / screen * 2 - 1, 0, 1);
}
