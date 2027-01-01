// Où est une particule en ce moment : tout se calcule d'après sa naissance, et le programme n'a jamais à la déplacer. Puis les quatre coins de son carré,
// tourné vers nous, et la lumière qu'elle reçoit.
#version 450
#include "frame.glsl"
#include "lamps.glsl"
#include "specks.glsl"
layout(set = 0, binding = 1) uniform sampler2DShadow sunShadows;
layout(set = 0, binding = 2) uniform sampler2D around;
layout(set = 0, binding = 6, std430) readonly buffer Near { uint near[]; };
layout(push_constant) uniform Values { float cloudNumber; };

layout(location = 0) in vec4 birth;             // où elle est née, et quand
layout(location = 1) in vec4 flight;            // sa vitesse en naissant, et combien de temps elle vit

layout(location = 0) out vec2 spot;             // de -1 à 1, dans son carré
layout(location = 1) out vec2 onPicture;
layout(location = 2) flat out vec4 color;
layout(location = 3) flat out vec3 light;       // ce qui l'éclaire de partout,
layout(location = 4) flat out vec3 sunLight;    // et le soleil, qui la montre ronde
layout(location = 5) flat out vec3 toSun2;      // vers où il est, vu de son carré
layout(location = 6) flat out vec2 about;       // le numéro du nuage ; à partir de quelle distance de ce qui est derrière elle est entière
layout(location = 7) out float far;

float hash(float x) { return fract(sin(x * 91.3458) * 47453.5453); }

// La part du soleil qui arrive ici : la première image d'ombres où l'on est suffit.
float sunAt(vec3 p) {
    for (int i = 0; i < int(partCount); i++) {
        vec4 part = sunParts[i];
        vec3 s = (toSun * vec4(p, 1)).xyz;
        vec2 at = (s.xy - part.xy) / part.z;
        if (max(abs(at.x), abs(at.y)) >= 0.98) { continue; }
        return textureLod(sunShadows, vec3(vec2(i % 2, i / 2) / 2 + (at * 0.5 + 0.5) / 2, s.z - 0.1 / sunDepth), 0);
    }
    return 1;
}

vec3 lampsAt(vec3 p) {
    vec4 s = toScreen * vec4(p, 1);
    vec2 at = s.xy / s.w * 0.5 + 0.5;
    if (lampCount == 0 || s.w <= 0 || at != clamp(at, 0, 1)) { return vec3(0); }
    uint first = cellOf(at * screen, s.w) * MOST;
    vec3 sum = vec3(0);
    for (uint i = 1; i <= near[first]; i++) {
        Lamp l = lamps[near[first + i]];
        vec3 to = l.place - p;
        float d = dot(to, to), most = l.reach * l.reach;
        if (d >= most) { continue; }
        float fade = 1 - d * d / (most * most);
        float power = fade * fade / (d + 0.05) * 0.5;
        if (l.edge > -2) { power *= smoothstep(l.edge, mix(l.edge, 1, 0.3), dot(l.way, -to / sqrt(max(d, 1e-6)))); }
        sum += l.color * power;
    }
    return sum;
}

void main() {
    Cloud c = clouds[int(cloudNumber)];
    gl_Position = vec4(0, 0, -1, 1);                // pas encore née, ou plus là : rien ne se dessine
    float age = c.now - birth.w, life = flight.w;
    if (age < 0 || age >= life) { return; }
    float part = age / life;
    float seed = hash(birth.w * 7.31 + flight.x * 3.17 + flight.y + flight.z * 1.71 + birth.x + birth.z * 2.3);

    // Ce que l'air freine s'arrête peu à peu ; ce qui tombe, tombe de plus en plus vite.
    float k = c.pull.w;
    float glide = k > 0.001 ? (1 - exp(-k * age)) / k : age;
    vec3 p = birth.xyz + flight.xyz * glide;
    mat3 turn = mat3(c.toX.xyz, c.toY.xyz, c.toZ.xyz);      // ses lignes sont des colonnes : « v * turn » tourne v
    p = p * turn + vec3(c.toX.w, c.toY.w, c.toZ.w);
    p += c.pull.xyz * (k > 0.001 ? (age - glide) / k : age * age / 2);
    vec3 speed = flight.xyz * exp(-k * age) * turn + c.pull.xyz * glide;
    if (c.turbulence > 0) {
        vec3 q = p * 1.1 + vec3(0, -c.now * 0.9, seed * 1.5);
        vec3 w = vec3(sin(q.y * 1.7 + q.z) + sin(q.y * 3.9 + 1.3) * 0.5, (sin(q.x * 1.9 + 2.1) + sin(q.z * 3.3)) * 0.4, sin(q.y * 2.1 + q.x + 4.2) + sin(q.y * 4.3) * 0.5);
        p += w * c.turbulence * part;
    }

    float size = mix(c.size, c.endSize, part) * (1 + c.randomness * (hash(seed * 17.1) - 0.5)) / 2;
    color = mix(c.start, c.end, part);
    int form = int(c.form);
    if (form == 1) { color.a *= smoothstep(0, 0.12, part); }        // une bouffée d'un seul coup se verrait
    if (form == 3) { color = mix(c.start, c.end, hash(seed * 11.9)); color.a *= 1 - smoothstep(0.9, 1, part); }        // un papier garde sa couleur, entre les deux

    mat4 m = transpose(toScreen);
    vec3 right = normalize(m[0].xyz), top = -normalize(m[1].xyz), front = m[3].xyz;
    vec2 corner = vec2(gl_VertexIndex & 1, gl_VertexIndex >> 1) * 2 - 1;
    spot = corner;
    float angle = (form == 1 || form == 3 || c.spin != 0 ? seed * 2 * PI : 0) + c.spin * age * (hash(seed * 5.3) < 0.5 ? -1 : 1);
    vec3 a = right, b = top;
    vec3 n = -front;
    if (form == 2) {
        // Une étincelle s'étire dans le sens où elle va, comme sur une photo.
        vec3 way = length(speed) > 0.01 ? normalize(speed) : top;
        vec3 side = cross(way, p - eye);
        side = length(side) > 1e-4 ? normalize(side) : right;
        a = side;
        b = way * (1 + length(speed) * 0.03 / max(size, 1e-4));
    } else if (form == 3) {
        // Un papier tourne sur lui-même et se montre de face, puis de côté.
        float other = seed * 31 + age * (5 + 4 * hash(seed * 3.7));
        vec3 u = vec3(cos(angle), 0, sin(angle)), v = vec3(0, 1, 0);
        vec3 w = cross(u, v);
        a = u;
        b = (v * cos(other) + w * sin(other)) * 1.5;
        n = normalize(cross(a, b));
        if (dot(n, eye - p) < 0) { n = -n; }
    } else {
        float s = sin(angle), t = cos(angle);
        a = right * t + top * s;
        b = top * t - right * s;
    }
    onPicture = vec2(corner.x, -corner.y) * 0.5 + 0.5;
    if (form == 1) { onPicture = (onPicture + vec2(int(seed * 4) % 2, int(seed * 4) / 2)) / 2; }       // l'une des quatre bouffées

    light = vec3(1);
    sunLight = vec3(0);
    toSun2 = vec3(dot(sun, normalize(a)), dot(sun, normalize(b)), dot(sun, n));
    if (c.emission <= 0) {
        float high = form == 3 ? acos(clamp(n.y, -1, 1)) / PI : 0.25;
        light = (hasSky == 1 ? textureLod(around, vec2(0.5, high), skyLevels - 2).rgb * backLight : vec3(ambient)) + lampsAt(p);
        sunLight = sunColor * (1 - ambient) * sunAt(p);
    }
    // Tout près de la caméra, elle s'efface au lieu de remplir l'image d'un coup.
    far = dot(p - eye, front);
    if (form != 2 && form != 3) { color.a *= smoothstep(0.1, 0.3 + size * 2, far); }
    about = vec2(cloudNumber, form == 2 || form == 3 ? 0.02 : max(size * 0.7, 0.02));
    p += a * corner.x * size + b * corner.y * size;
    far = dot(p - eye, front);
    gl_Position = toScreen * vec4(p, 1);
}
