// Ce que tous les shaders savent de l'image en cours. scene.glsl et corner.glsl le contiennent déjà ; render/vulkan/painter.gp le remplit.
layout(set = 0, binding = 0, std140, row_major) uniform Frame {
    mat4 toScreen;
    mat4 toSun;                                 // vu du soleil : en mètres, puis de 0 à 1 du plus près au plus loin de lui
    vec4 sunParts[4];                           // ses images d'ombres, de la plus fine à la plus large : où elles sont, leur demi-côté, et la taille d'un pixel
    vec3 eye;                                   // où est la caméra
    float time;                                 // les secondes écoulées depuis le début de la scène
    vec3 sun;                                   // vers où est la lumière
    float ambient;                              // la part de lumière qui reste à l'ombre
    float partCount;                            // combien il y en a ; 0 sans ombres
    float sunDepth;                             // la distance du plus près au plus loin
    float fog;                                  // ce que le brouillard cache en un pas
    float hasSky;                               // 1 si un ciel ou une image entoure la scène
    vec3 fogColor;
    float lampCount;
    vec2 screen;                                // la taille de l'image, en pixels
    float skyLevels;                            // combien de fois l'image de ce qui entoure la scène se réduit de moitié
    float backLight;                                // ce que cette image éclaire
    vec3 sunColor;                              // blanc, sauf sous un ciel où le soleil se couche
    float unused;
};
const float PI = 3.14159265358979;
