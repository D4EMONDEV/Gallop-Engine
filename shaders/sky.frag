#version 450
#include "frame.glsl"
layout(location = 0) in vec3 toward;
layout(location = 0) out vec4 result;

void main() { result = vec4(skyAt(normalize(toward)), 1); }
