#version 450
#include "frame.glsl"
layout(location = 0) out vec3 toward;

// Un seul grand triangle, qui couvre l'écran, derrière tout le reste.
void main() {
    vec2 p = vec2(gl_VertexIndex == 1 ? 3 : -1, gl_VertexIndex == 2 ? 3 : -1);
    vec3 right = vec3(view[0][0], view[1][0], view[2][0]);
    vec3 down = vec3(view[0][1], view[1][1], view[2][1]);
    vec3 ahead = vec3(view[0][3], view[1][3], view[2][3]);
    toward = ahead + right / dot(right, right) * p.x + down / dot(down, down) * p.y;
    gl_Position = vec4(p, 0, 1);
}
