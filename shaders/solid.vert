#version 450
#include "frame.glsl"
layout(location = 0) in vec3 corner;
layout(location = 1) in vec3 outward;
layout(location = 2) in vec4 rowX;      // où va chaque forme : trois lignes de quatre nombres
layout(location = 3) in vec4 rowY;
layout(location = 4) in vec4 rowZ;
layout(location = 5) in vec4 paint;     // sa couleur, puis la force de son quadrillage

layout(location = 0) out vec3 place;
layout(location = 1) out vec3 normal;
layout(location = 2) flat out vec4 color;

void main() {
    vec4 p = vec4(corner, 1);
    place = vec3(dot(rowX, p), dot(rowY, p), dot(rowZ, p));
    mat3 m = transpose(mat3(rowX.xyz, rowY.xyz, rowZ.xyz));
    normal = m * (outward / vec3(dot(m[0], m[0]), dot(m[1], m[1]), dot(m[2], m[2])));   // une forme étirée garde de bons côtés
    color = vec4(pow(paint.rgb, vec3(2.2)), paint.a);
    gl_Position = view * vec4(place, 1);
}
