// Une fenêtre vue de la carte graphique : où elle dessine, et les images que l'écran montre tour à tour.
import core;
import native.vulkan;
import render.vulkan.device;
import render.vulkan.memory;

let SHOWN = VK_IMAGE_LAYOUT_PRESENT_SRC_KHR;        // le rangement d'une image que l'écran montre

private let FORMATS = [VK_FORMAT_B8G8R8A8_UNORM, VK_FORMAT_R8G8B8A8_UNORM];         // un octet par couleur, déjà prêtes pour l'écran
private let IS_FREE = 0xFFFFFFFF;                   // la fenêtre laisse choisir la taille de ses images
private let FOR_EVER = -1;

// Ce que la fenêtre montre. Elle ne disparaît qu'après ses images.
class Surface {
    let card: Card;
    let code: int;

    // `open` reçoit l'instance de Vulkan, et donne la surface de la fenêtre.
    constructor(card: Card, open: (int) => int) {
        this.card = card;
        if (!card.canShow) { throw EngineError { message: "cette carte graphique ne sait pas dessiner dans une fenêtre" }; }
        let s = open(card.device.instance);
        code = s;
        if (vkGetPhysicalDeviceSurfaceSupportKHR(card.device.card, card.family, s) == 0) {
            throw EngineError { message: "cette carte graphique ne sait pas dessiner dans cette fenêtre" };
        }
    }

    destructor() { vkDestroySurfaceKHR(card.device.instance, code, null); }
}

// Ses images. Il en faut d'autres quand elle change de taille.
class Chain {
    private let surface: Surface;
    let code: int;
    let format: int;
    let width: int;
    let height: int;
    let isUncapped: bool;                   // elle n'attend pas l'écran
    let images: int[];
    let views: int[];
    let ready: int[];                       // pour chacune, le signal qu'elle est dessinée

    // `isUncapped` montre autant d'images que possible, pour mesurer la vitesse, au lieu d'une à chaque passage de l'écran. `old` : le code de la chaîne
    // que celle-ci remplace, ou 0.
    constructor(surface: Surface, old: int, width: int, height: int, isUncapped: bool) {
        this.surface = surface;
        this.isUncapped = isUncapped;
        let d = surface.card.device;
        let can = vkGetPhysicalDeviceSurfaceCapabilitiesKHR(d.card, surface.code);
        let now = can.currentExtent;
        let w = if (now.width == IS_FREE) max(can.minImageExtent.width, min(width, can.maxImageExtent.width)) else now.width;
        let h = if (now.height == IS_FREE) max(can.minImageExtent.height, min(height, can.maxImageExtent.height)) else now.height;
        this.width = w;
        this.height = h;
        let f = formatOf(surface);
        format = f;
        let count = max(can.minImageCount, 3);
        let c = vkCreateSwapchainKHR(d.code, VkSwapchainCreateInfoKHR {
            surface: surface.code, minImageCount: if (can.maxImageCount == 0) count else min(count, can.maxImageCount),
            imageFormat: f, imageColorSpace: VK_COLOR_SPACE_SRGB_NONLINEAR_KHR, imageExtent: VkExtent2D { width: w, height: h }, imageArrayLayers: 1,
            imageUsage: VK_IMAGE_USAGE_COLOR_ATTACHMENT_BIT | VK_IMAGE_USAGE_TRANSFER_SRC_BIT, preTransform: can.currentTransform,
            compositeAlpha: if (can.supportedCompositeAlpha & VK_COMPOSITE_ALPHA_OPAQUE_BIT_KHR != 0) VK_COMPOSITE_ALPHA_OPAQUE_BIT_KHR else VK_COMPOSITE_ALPHA_INHERIT_BIT_KHR,
            presentMode: modeOf(surface, isUncapped), clipped: true, oldSwapchain: old
        });
        code = c;
        let all = vkGetSwapchainImagesKHR(d.code, c);
        images = all;
        views = all.map(i => viewOf(d, i, f, 1));
        ready = all.map(i => vkCreateSemaphore(d.code, VkSemaphoreCreateInfo { }));
    }

    destructor() {
        let d = surface.card.device.code;
        for (let v in views) { vkDestroyImageView(d, v, null); }
        for (let s in ready) { vkDestroySemaphore(d, s, null); }
        vkDestroySwapchainKHR(d, code, null);
    }

    private static method(int) formatOf(s: Surface) {
        let known = vkGetPhysicalDeviceSurfaceFormatsKHR(s.card.device.card, s.code);
        return FORMATS.copy().find(f => known.any(k => k.format == f && k.colorSpace == VK_COLOR_SPACE_SRGB_NONLINEAR_KHR))
            ?? throw EngineError { message: "la fenêtre n'accepte pas les couleurs de la carte graphique" };
    }

    private static method(int) modeOf(s: Surface, isUncapped: bool) {
        if (!isUncapped) { return VK_PRESENT_MODE_FIFO_KHR; }
        let known = vkGetPhysicalDeviceSurfacePresentModesKHR(s.card.device.card, s.code);
        return [VK_PRESENT_MODE_IMMEDIATE_KHR, VK_PRESENT_MODE_MAILBOX_KHR].find(m => known.contains(m)) ?? VK_PRESENT_MODE_FIFO_KHR;
    }

    // Le numéro de l'image où dessiner maintenant, prête quand le signal `came` arrive ; null si la fenêtre a changé de taille.
    method(int?) next(came: int) {
        let which = [0];
        let got = vkAcquireNextImageKHR(surface.card.device.code, code, FOR_EVER, came, 0, which);
        if (got == VK_ERROR_OUT_OF_DATE_KHR) { return null; }
        vkCheck(got, "vkAcquireNextImageKHR");
        return which[0];
    }

    // Montre cette image, une fois dessinée. Donne false si la fenêtre a changé de taille.
    method(bool) show(i: int) {
        let got = vkQueuePresentKHR(surface.card.queue, VkPresentInfoKHR { pWaitSemaphores: [ready[i]], pSwapchains: [code], pImageIndices: [i] });
        if (got is VK_ERROR_OUT_OF_DATE_KHR or VK_SUBOPTIMAL_KHR) { return false; }
        vkCheck(got, "vkQueuePresentKHR");
        return true;
    }
}
