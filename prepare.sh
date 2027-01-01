#!/bin/sh
# Prépare les shaders, après un changement. Il faut glslc : le paquet du même nom sur Ubuntu et Debian, ou le SDK de Vulkan.
cd "$(dirname "$0")/shaders" || exit 1
for f in *.vert *.frag *.comp; do
    glslc -O --target-env=vulkan1.3 -I . "$f" -o "$f.spv" || exit 1
done
# Les particules d'une image sans MSAA.
glslc -O --target-env=vulkan1.3 -I . -DALONE specks.frag -o specks.alone.frag.spv
