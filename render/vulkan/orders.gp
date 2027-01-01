// La suite d'ordres que la carte exécutera.
import native;
import native.vulkan;
import render.vulkan.device;
import render.vulkan.memory;
import render.vulkan.pipelines;

let PAINT = VK_PIPELINE_BIND_POINT_GRAPHICS;        // un ordre concerne le dessin, ou le calcul
let COUNT = VK_PIPELINE_BIND_POINT_COMPUTE;

private let ANYTHING = VK_PIPELINE_STAGE_2_ALL_COMMANDS_BIT;
private let ANY_USE = VK_ACCESS_2_MEMORY_READ_BIT | VK_ACCESS_2_MEMORY_WRITE_BIT;

class Orders {
    let code: int;
    // Ce dont elle se sert ne doit pas disparaître avant que la carte ait fini.
    private let tables: Table[] = [];
    private let stores: Store[] = [];
    private let handles: Handle[] = [];
    private let sheets: Sheet[] = [];

    // --- Ranger des images ---

    // Change le rangement de cette image, une fois fini ce qui s'en servait.
    method move(s: Sheet, layout: int) {
        sheets.push(s);
        moveLevels(s, s.layout, layout, 0, s.levels);
        s.layout = layout;
    }
    private method moveLevels(s: Sheet, from: int, to: int, first: int, count: int) {
        move(s.code, from, to, VkImageSubresourceRange { aspectMask: if (s.isDepth) VK_IMAGE_ASPECT_DEPTH_BIT else VK_IMAGE_ASPECT_COLOR_BIT,
            baseMipLevel: first, levelCount: count, layerCount: 1 });
    }

    // De même, pour une image qui n'est pas à nous, celle d'une fenêtre.
    method moveOther(image: int, from: int, to: int) {
        move(image, from, to, VkImageSubresourceRange { aspectMask: VK_IMAGE_ASPECT_COLOR_BIT, levelCount: 1, layerCount: 1 });
    }
    private method move(image: int, from: int, to: int, part: VkImageSubresourceRange) {
        vkCmdPipelineBarrier2(code, VkDependencyInfo { pImageMemoryBarriers: [VkImageMemoryBarrier2 {
            srcStageMask: ANYTHING, srcAccessMask: ANY_USE, dstStageMask: ANYTHING, dstAccessMask: ANY_USE, oldLayout: from, newLayout: to, image: image, subresourceRange: part
        }] });
    }

    // Ce que la carte vient d'écrire est prêt pour la suite, et pour le programme.
    method settle() {
        vkCmdPipelineBarrier2(code, VkDependencyInfo { pMemoryBarriers: [VkMemoryBarrier2 { srcStageMask: ANYTHING, srcAccessMask: ANY_USE,
            dstStageMask: ANYTHING | VK_PIPELINE_STAGE_2_HOST_BIT, dstAccessMask: ANY_USE | VK_ACCESS_2_HOST_READ_BIT }] });
    }

    // --- Copier ---

    private static method(VkImageSubresourceLayers) level(k: int) { return VkImageSubresourceLayers { aspectMask: VK_IMAGE_ASPECT_COLOR_BIT, mipLevel: k, layerCount: 1 }; }

    // Remplit une image avec ces pixels, puis en tire les plus petites.
    method fill(s: Sheet, from: Store) {
        stores.push(from);
        move(s, FILLED);
        vkCmdCopyBufferToImage(code, from.code, s.code, FILLED, [VkBufferImageCopy { imageSubresource: level(0), imageExtent: VkExtent3D { width: s.width, height: s.height, depth: 1 } }]);
        reduce(s);
    }

    // Change des morceaux d'une image : pour chacun, sa place dans la réserve, puis x, y, sa largeur et sa hauteur.
    method patch(s: Sheet, from: Store, parts: int[]) {
        stores.push(from);
        move(s, FILLED);
        vkCmdCopyBufferToImage(code, from.code, s.code, FILLED, (0..<parts.length / 5).map(i => VkBufferImageCopy {
            bufferOffset: parts[i * 5], imageSubresource: level(0), imageOffset: VkOffset3D { x: parts[i * 5 + 1], y: parts[i * 5 + 2] },
            imageExtent: VkExtent3D { width: parts[i * 5 + 3], height: parts[i * 5 + 4], depth: 1 }
        }));
        move(s, READY);
    }

    // Remplit une image avec une autre, puis en tire les plus petites.
    method fill(s: Sheet, from: Sheet) {
        move(from, TAKEN);
        move(s, FILLED);
        vkCmdBlitImage(code, from.code, TAKEN, s.code, FILLED, [VkImageBlit { srcSubresource: level(0), srcOffsets: whole(from, 0), dstSubresource: level(0), dstOffsets: whole(s, 0) }],
            VK_FILTER_LINEAR);
        reduce(s);
    }
    private static method(VkOffset3D[]) whole(s: Sheet, k: int) { return [VkOffset3D { }, VkOffset3D { x: max(s.width >> k, 1), y: max(s.height >> k, 1), z: 1 }]; }

    // Tire d'une image celles qui sont deux fois plus petites, quatre fois...
    method reduce(s: Sheet) {
        move(s, FILLED);
        for (let i in 1..<s.levels) {
            moveLevels(s, FILLED, TAKEN, i - 1, 1);
            vkCmdBlitImage(code, s.code, TAKEN, s.code, FILLED,
                [VkImageBlit { srcSubresource: level(i - 1), srcOffsets: whole(s, i - 1), dstSubresource: level(i), dstOffsets: whole(s, i) }], VK_FILTER_LINEAR);
        }
        if (s.levels > 1) { moveLevels(s, TAKEN, READY, 0, s.levels - 1); }
        moveLevels(s, FILLED, READY, s.levels - 1, 1);
        s.layout = READY;
    }

    // Copie une image dans une réserve.
    method copy(s: Sheet, to: Store) {
        move(s, TAKEN);
        copyOther(s.code, s.width, s.height, to);
        settle();
    }

    // Copie l'image d'une fenêtre, rangée pour cela, dans une réserve.
    method copyOther(image: int, width: int, height: int, to: Store) {
        stores.push(to);
        vkCmdCopyImageToBuffer(code, image, TAKEN, to.code, [VkBufferImageCopy { imageSubresource: level(0), imageExtent: VkExtent3D { width: width, height: height, depth: 1 } }]);
    }

    // --- Dessiner ---

    // Commence la scène sur ce fond. `colors` a plusieurs points par pixel, et `to` reçoit leur moyenne ; ou c'est la même image. `isNext` continue le dessin d'avant, et `isLast` dit
    // que rien ne suivra.
    method begin(colors: Sheet, to: Sheet, depths: Sheet, back: double[], isNext: bool, isLast: bool) {
        let start = if (isNext) VK_ATTACHMENT_LOAD_OP_LOAD else VK_ATTACHMENT_LOAD_OP_CLEAR;
        let finish = if (isLast) VK_ATTACHMENT_STORE_OP_DONT_CARE else VK_ATTACHMENT_STORE_OP_STORE;
        beginOn(depths.width, depths.height, painted(colors, to, start, finish, back), VkRenderingAttachmentInfo { imageView: depths.view, imageLayout: MEASURED, loadOp: start, storeOp: finish, clearValue: far(0) });
        hides(true);
    }

    private static method(VkRenderingAttachmentInfo) painted(colors: Sheet, to: Sheet, start: int, finish: int, back: double[]) {
        if (colors == to) { return VkRenderingAttachmentInfo { imageView: to.view, imageLayout: DRAWN, loadOp: start, storeOp: VK_ATTACHMENT_STORE_OP_STORE, clearValue: colored(back) }; }
        return VkRenderingAttachmentInfo { imageView: colors.view, imageLayout: DRAWN, resolveMode: VK_RESOLVE_MODE_AVERAGE_BIT, resolveImageView: to.view, resolveImageLayout: DRAWN,
            loadOp: start, storeOp: finish, clearValue: colored(back) };
    }

    // Continue par des particules : elles ne changent plus les distances, et peuvent les regarder.
    method beginSpecks(colors: Sheet, to: Sheet, depths: Sheet, isLast: bool) {
        beginOn(depths.width, depths.height, painted(colors, to, VK_ATTACHMENT_LOAD_OP_LOAD, if (isLast) VK_ATTACHMENT_STORE_OP_DONT_CARE else VK_ATTACHMENT_STORE_OP_STORE, [0.0; 4]), VkRenderingAttachmentInfo { imageView: depths.view, imageLayout: KNOWN, loadOp: VK_ATTACHMENT_LOAD_OP_LOAD, storeOp: VK_ATTACHMENT_STORE_OP_NONE });
    }

    // Commence à noter les distances que voit une lumière, dans ce coin de l'image.
    method beginShadows(depths: Sheet, width: int, height: int) {
        beginOn(width, height, null, VkRenderingAttachmentInfo {
            imageView: depths.view, imageLayout: MEASURED, loadOp: VK_ATTACHMENT_LOAD_OP_CLEAR, storeOp: VK_ATTACHMENT_STORE_OP_STORE, clearValue: far(1)
        });
        hides(true);
    }

    // Commence à dessiner à plat dans cette image, d'abord remplie de cette couleur.
    method beginFlat(view: int, width: int, height: int, back: double[]) {
        beginOn(width, height, VkRenderingAttachmentInfo {
            imageView: view, imageLayout: DRAWN, loadOp: VK_ATTACHMENT_LOAD_OP_CLEAR, storeOp: VK_ATTACHMENT_STORE_OP_STORE, clearValue: colored(back)
        }, null);
    }

    private method beginOn(width: int, height: int, colors: VkRenderingAttachmentInfo?, depths: VkRenderingAttachmentInfo?) {
        let area = VkRect2D { extent: VkExtent2D { width: width, height: height } };
        vkCmdBeginRendering(code, VkRenderingInfo { renderArea: area, layerCount: 1, pColorAttachments: if (colors == null) [] else [colors], pDepthAttachment: depths });
        this.area(0, 0, width, height);
    }

    // Ne dessine plus que dans ce rectangle, qui devient toute l'image.
    method area(x: int, y: int, width: int, height: int) {
        vkCmdSetViewport(code, 0, [VkViewport { x: x, y: y, width: width, height: height, maxDepth: 1 }]);
        vkCmdSetScissor(code, 0, [VkRect2D { offset: VkOffset2D { x: x, y: y }, extent: VkExtent2D { width: width, height: height } }]);
    }
    private static method(VkClearValue) colored(c: double[]) { return VkClearValue { color: VkClearColorValue { float32: c.map(x => float(x)) } }; }
    private static method(VkClearValue) far(depth: double) { return VkClearValue { depthStencil: VkClearDepthStencilValue { depth: depth } }; }

    method end() { vkCmdEndRendering(code); }

    // Ce qui est dessiné cache-t-il ce qui est derrière ?
    method hides(isOn: bool) { vkCmdSetDepthWriteEnable(code, isOn); }

    method use(kind: int, pipeline: Handle) { handles.push(pipeline); vkCmdBindPipeline(code, kind, pipeline.code); }
    method give(kind: int, forms: Handle, place: int, table: Table) {
        tables.push(table);
        vkCmdBindDescriptorSets(code, kind, forms.code, place, [table.code], []);
    }
    // Donne ces nombres à cette étape, à partir de l'octet `place`.
    method tell(forms: Handle, stage: int, place: int, values: float[]) {
        let m = Memory { };
        vkCmdPushConstants(code, forms.code, stage, place, values.length * 4, m.floats(values));
    }

    // Où sont les coins, les formes et les triangles ; puis les os.
    method corners(corners: Store, items: Store, faces: Store) {
        stores.pushAll([corners, items, faces]);
        vkCmdBindVertexBuffers(code, 0, [corners.code, items.code], [0, 0]);
        vkCmdBindIndexBuffer(code, faces.code, 0, VK_INDEX_TYPE_UINT32);
    }
    method list(place: int, store: Store) { stores.push(store); vkCmdBindVertexBuffers(code, place, [store.code], [0]); }

    // Dessine `times` formes à partir du numéro `firstTime`, chacune avec `count` coins à partir de `first`.
    method draw(first: int, count: int, firstTime: int, times: int) { vkCmdDrawIndexed(code, count, times, first, 0, firstTime); }

    // Sans modèle : le shader trouve lui-même la place de chaque coin.
    method scatter(count: int, times: int, firstTime: int) { vkCmdDraw(code, count, times, 0, firstTime); }

    // Calcule une image de cette taille, par carrés de 8 pixels.
    method compute(width: int, height: int) { vkCmdDispatch(code, (width + 7) / 8, (height + 7) / 8, 1); }

    // Lance ce calcul autant de fois.
    method count(times: int) { vkCmdDispatch(code, times, 1, 1); }
}
