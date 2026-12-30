// Les lampes. Ce que l'on voit est découpé en petites boîtes, 16 en travers, 9 de haut en bas et 24 du plus près au plus loin : lamps.comp note pour chacune
// les lampes qui l'atteignent, et un pixel ne regarde que celles de sa boîte. render/vulkan/lighting.gp connaît ces mêmes nombres.
struct Lamp {
    vec3 place;
    float reach;                                // elle n'éclaire plus rien au-delà
    vec3 color;
    float first;                                // la première de ses images d'ombres ; -1 si elle n'en a pas
    vec3 way;                                   // vers où elle éclaire,
    float edge;                                 // jusqu'à cet angle, dont c'est le cosinus ; -2 si c'est tout autour
};
layout(set = 0, binding = 4, std430) readonly buffer Lamps { Lamp lamps[]; };

const uvec3 CELLS = uvec3(16, 9, 24);
const uint MOST = 128;                          // pour chaque boîte : combien de lampes, puis leurs numéros
const float CLOSE = 0.5;                        // la première boîte va jusque-là, les suivantes sont de plus en plus longues, et la dernière est sans fin
const float GROWTH = 0.272;

float cellStart(uint k) { return k == 0 ? 0 : k == CELLS.z ? 1e5 : CLOSE * exp(GROWTH * (k - 1)); }
uint cellOf(vec2 pixel, float depth) {
    uvec2 at = min(uvec2(pixel * vec2(CELLS.xy) / screen), CELLS.xy - 1);
    uint far = depth < CLOSE ? 0 : min(1 + uint(log(depth / CLOSE) / GROWTH), CELLS.z - 1);
    return (far * CELLS.y + at.y) * CELLS.x + at.x;
}
