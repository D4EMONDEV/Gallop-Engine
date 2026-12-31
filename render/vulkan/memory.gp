// Ce que la carte garde dans sa mémoire : des réserves d'octets, et des images.
import native;
import native.vulkan;
import render.vulkan.device;

let LIGHTS = VK_FORMAT_R16G16B16A16_SFLOAT;         // une lumière, qui peut dépasser 1
let COLORS = VK_FORMAT_B8G8R8A8_UNORM;              // les pixels d'une image
let DEPTHS = VK_FORMAT_D32_SFLOAT;                  // des distances,
let SHADOWS = VK_FORMAT_D16_UNORM;                  // et celles que voit une lumière : deux fois moins de mémoire

private let IS_VISIBLE = VK_MEMORY_PROPERTY_HOST_VISIBLE_BIT | VK_MEMORY_PROPERTY_HOST_COHERENT_BIT;

// Qui se sert surtout d'une réserve : le programme y écrit, il la relit, ou la carte la garde pour elle.
enum Home { Written, Read, Card }

class Store {
    private let device: Device;
    private let memory: int;
    private let at: int;                    // où le programme la voit ; 0 si elle n'est que pour la carte
    let code: int;
    let size: int;

    // `use` : VK_BUFFER_USAGE_...
    constructor(card: Card, size: int, use: int, home: Home) {
        let d = card.device;
        device = d;
        this.size = size;
        let b = vkCreateBuffer(d.code, VkBufferCreateInfo { size: size, usage: use });
        code = b;
        let isSeen = home != Home.Card;
        let m = card.memory(vkGetBufferMemoryRequirements(d.code, b), if (isSeen) IS_VISIBLE else VK_MEMORY_PROPERTY_DEVICE_LOCAL_BIT,
            match (home) { Written => VK_MEMORY_PROPERTY_DEVICE_LOCAL_BIT; Read => VK_MEMORY_PROPERTY_HOST_CACHED_BIT; Card => 0; });
        memory = m;
        vkCheck(vkBindBufferMemory(d.code, b, m, 0), "vkBindBufferMemory");
        at = if (isSeen) vkMapMemory(d.code, m, 0, VK_WHOLE_SIZE, 0) else 0;
    }

    destructor() {
        vkDestroyBuffer(device.code, code, null);
        vkFreeMemory(device.code, memory, null);
    }

    // Y range ces nombres, à partir de l'octet `place`.
    method put(from: float[], place: int) { setFloats(at + place, from, from.length); }
    method put(from: float[], place: int, count: int) { setFloats(at + place, from, count); }
    method putInts(from: int[], place: int) { setInts(at + place, from, from.length); }

    // Où le programme la voit, pour y copier beaucoup d'octets à la fois.
    method(int) place() { return at; }

    // Les pixels que la carte y a copiés.
    method(int[]) pixels() { return intsAt(at, size / 4); }
}

// Une image, puis la même deux fois plus petite, quatre fois...
class Sheet {
    private let device: Device;
    private let memory: int;
    let code: int;
    let view: int;
    let width: int;
    let height: int;
    let levels: int;
    let isDepth: bool;
    var layout: int = VK_IMAGE_LAYOUT_UNDEFINED;        // comment elle est rangée : Vulkan veut le savoir à chaque usage

    // `use` : VK_IMAGE_USAGE_...
    constructor(card: Card, width: int, height: int, format: int, use: int, samples: int, levels: int) {
        let d = card.device;
        device = d;
        this.width = width;
        this.height = height;
        this.levels = levels;
        isDepth = format is DEPTHS or SHADOWS;
        let i = vkCreateImage(d.code, VkImageCreateInfo {
            imageType: VK_IMAGE_TYPE_2D, format: format, extent: VkExtent3D { width: width, height: height, depth: 1 }, mipLevels: levels, arrayLayers: 1, samples: samples, usage: use
        });
        code = i;
        let m = card.memory(vkGetImageMemoryRequirements(d.code, i), 0, VK_MEMORY_PROPERTY_DEVICE_LOCAL_BIT);
        memory = m;
        vkCheck(vkBindImageMemory(d.code, i, m, 0), "vkBindImageMemory");
        view = viewOf(d, i, format, levels);
    }

    destructor() {
        vkDestroyImageView(device.code, view, null);
        vkDestroyImage(device.code, code, null);
        vkFreeMemory(device.code, memory, null);
    }
}

// De quoi regarder cette image, ou y dessiner.
method(int) viewOf(d: Device, image: int, format: int, levels: int) {
    return vkCreateImageView(d.code, VkImageViewCreateInfo { image: image, viewType: VK_IMAGE_VIEW_TYPE_2D, format: format, subresourceRange: VkImageSubresourceRange {
        aspectMask: if (format is DEPTHS or SHADOWS) VK_IMAGE_ASPECT_DEPTH_BIT else VK_IMAGE_ASPECT_COLOR_BIT, levelCount: levels, layerCount: 1
    } });
}

// Combien de fois une image de cette taille se réduit de moitié avant de n'avoir qu'un pixel.
method(int) levelsOf(width: int, height: int) {
    var levels = 1;
    while (max(width, height) >> levels > 0) { levels++; }
    return levels;
}
