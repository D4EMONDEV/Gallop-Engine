// La couleur d'une particule. Une lumière s'ajoute à ce qui est derrière, une fumée le cache ; et l'une comme l'autre se fond dans ce qu'elle touche.
#version 450
#include "frame.glsl"
#include "specks.glsl"
layout(set = 0, binding = 2) uniform sampler2D around;
layout(set = 1, binding = 0) uniform sampler2D picture;
// Le même shader sert à une image calculée en plusieurs points par pixel, et à une image qui n'en a qu'un : voir prepare.sh.
#ifdef ALONE
layout(set = 1, binding = 1) uniform sampler2D depths;
#else
layout(set = 1, binding = 1) uniform sampler2DMS depths;
#endif

layout(location = 0) in vec2 spot;
layout(location = 1) in vec2 onPicture;
layout(location = 2) flat in vec4 color;
layout(location = 3) flat in vec3 light;
layout(location = 4) flat in vec3 sunLight;
layout(location = 5) flat in vec3 toSun2;
layout(location = 6) flat in vec2 about;
layout(location = 7) in float far;
layout(location = 0) out vec4 result;           // sa couleur, déjà multipliée par son opacité

const float COVER = 0.45;                       // ce qu'une lumière cache quand même : sans cela, un feu ne se verrait pas devant un ciel clair

void main() {
    Cloud c = clouds[int(about.x)];
    int form = int(c.form);
    vec4 seen = color;
    float away = dot(spot, spot);
    if (form == 0) { seen.a *= pow(max(1 - away, 0), 2); }
    else if (form == 1) { seen.a *= texture(picture, onPicture).a; }
    else if (form == 2) { seen.a *= max(1 - spot.x * spot.x, 0) * max(1 - pow(abs(spot.y), 3), 0); }
    else if (form == 4) { seen *= texture(picture, onPicture); }
    if (seen.a < 0.003) { discard; }

    float behind = texelFetch(depths, ivec2(gl_FragCoord.xy), 0).r;
    if (behind > 0) { seen.a *= clamp((NEAREST / behind - far) / about.y, 0, 1); }

    float left = fog == 0 ? 1 : exp(-fog * far);
    if (c.emission > 0) {
        vec3 shine = c.emission == 1 ? seen.rgb : pow(pow(seen.rgb, vec3(2.2)) * c.emission, vec3(1 / 2.2));
        result = vec4(shine * seen.a * left, seen.a * (form == 4 ? 1 : COVER));
        return;
    }
    // Ce qui est rond est plus clair du côté du soleil, et la lumière traverse un peu.
    float lit = form == 3 ? abs(toSun2.z) : 0.25 + 0.5 * max(dot(toSun2, vec3(spot * 0.8, sqrt(max(1 - away * 0.64, 0.05)))) * 0.5 + 0.5, 0);
    vec3 all = pow(pow(seen.rgb, vec3(2.2)) * (light + sunLight * lit), vec3(1 / 2.2));
    result = vec4(mix(fogColor, all, left) * seen.a, seen.a);
}
