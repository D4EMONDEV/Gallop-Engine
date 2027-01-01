// Ce qu'un nuage de particules dit à ses deux shaders : render/vulkan/painter.gp le remplit, à partir de Cloud, dans render/frame.gp.
struct Cloud {
    vec4 toX;                                   // trois lignes qui placent, tournent et agrandissent ses particules, si elles suivent un objet
    vec4 toY;
    vec4 toZ;
    vec4 pull;                                  // ce qui les tire, en mètres par seconde à chaque seconde, puis ce que l'air les freine
    vec4 start;                                 // leur couleur en naissant, puis en disparaissant
    vec4 end;
    float now;                                  // l'heure qu'il est pour lui
    float size;                                 // leur taille en naissant, puis en disparaissant
    float endSize;
    float form;                                 // 0 : douce ; 1 : bouffée ; 2 : étincelle ; 3 : papier ; 4 : une image
    float emission;                             // la force de leur lumière ; 0 : la scène les éclaire
    float turbulence;                           // de combien elles s'écartent en tourbillons, en mètres
    float spin;                                 // en radians par seconde
    float randomness;                           // de combien elles diffèrent, de 0 à 1
};
layout(set = 1, binding = 2, std430) readonly buffer Clouds { Cloud clouds[]; };
const float NEAREST = 0.02;                     // rien n'est dessiné plus près de la caméra : le même que dans painter.gp
