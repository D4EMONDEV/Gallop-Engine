// Ce que tous les shaders du moteur reçoivent : 128 octets, envoyés à chaque image. Voir Look, dans gpu.gp.
layout(push_constant) uniform Frame {
    mat4 view;
    vec4 eye;       // l'œil, puis l'épaisseur du brouillard
    vec4 sun;       // vers le soleil, puis la part de lumière qui reste à l'ombre
    vec4 sky;       // la couleur du ciel, tout en haut
    vec4 light;     // celle du soleil
};

// Le ciel dans cette direction : plus pâle à l'horizon, avec le soleil.
vec3 skyAt(vec3 d) {
    vec3 pale = mix(sky.rgb, vec3(1), 0.55);
    vec3 c = mix(pale, sky.rgb, sqrt(clamp(d.y, 0, 1)));
    float near = dot(d, sun.xyz);
    return c + light.rgb * (smoothstep(0.9994, 0.9998, near) * 4 + pow(max(near, 0), 200) * 0.3);
}
