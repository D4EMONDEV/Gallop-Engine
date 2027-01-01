// La carte graphique : laquelle prendre, sa mémoire, et comment lui envoyer des ordres.
import core;
import native.vulkan;
import render.vulkan.orders;

// Ce que Vulkan ouvre en premier et ferme en dernier : tout ce que la carte contient s'en souvient, et disparaît donc avant.
class Device {
    let instance: int;
    let card: int;                          // la carte, parmi celles de l'ordinateur
    let code: int;                          // ce qui sert à lui parler

    destructor() {
        vkDestroyDevice(code, null);
        vkDestroyInstance(instance, null);
    }
}

// Un petit objet de Vulkan, rendu quand plus rien ne s'en sert.
class Handle {
    private let device: Device;
    let code: int;
    private let give: (int, int) => void;

    constructor(device: Device, code: int, give: (int, int) => void) {
        this.device = device;
        this.code = code;
        this.give = give;
    }

    destructor() { give(device.code, code); }
}

private let MOST_WAITING = 100;             // au-delà, les ordres partent sans attendre la fin

class Card {
    let device: Device;
    let family: int;                        // sa file d'ordres
    let queue: int;
    let canShow: bool;                      // elle sait montrer ses images dans une fenêtre
    let canSmooth: bool;                    // une image vue de biais reste nette
    let name: string;
    let largest: int;                       // le plus grand côté d'une image
    private let counts: int;                // en combien de points elle sait calculer un pixel
    var sends: int = 0;                     // combien de fois elle a reçu des ordres
    private let kinds: VkMemoryType[];
    private let pool: Handle;
    private let orders: int;
    private var open: Orders? = null;       // les ordres déjà écrits, qu'elle n'a pas encore
    private var waiting: int = 0;

    constructor() {
        let windows = namesOf(() => vkEnumerateInstanceExtensionProperties(null)).filter(x => FOR_WINDOWS.contains(x));
        let instance = opened(windows);
        let best = bestOf(instance) ?? { vkDestroyInstance(instance, null); throw EngineError { message: NO_CARD }; };
        let line = familyOf(best) ?? { vkDestroyInstance(instance, null); throw EngineError { message: TOO_OLD }; };
        family = line;
        let shows = namesOf(() => vkEnumerateDeviceExtensionProperties(best, null)).filter(x => x == VK_KHR_SWAPCHAIN_EXTENSION_NAME);
        canShow = shows.length > 0 && windows.contains(VK_KHR_SURFACE_EXTENSION_NAME);

        let about = vkGetPhysicalDeviceProperties(best);
        name = about.deviceName;
        largest = about.limits.maxImageDimension2D;
        counts = about.limits.framebufferColorSampleCounts & about.limits.framebufferDepthSampleCounts & about.limits.sampledImageDepthSampleCounts;
        let can = vkGetPhysicalDeviceFeatures(best);
        can.robustBufferAccess = false;     // surveiller chaque lecture serait plus lent
        canSmooth = can.samplerAnisotropy;
        let d = Device { instance: instance, card: best, code: vkCreateDevice(best, VkDeviceCreateInfo {
            pNext: VkPhysicalDeviceVulkan13Features { synchronization2: true, dynamicRendering: true, maintenance4: true, shaderDemoteToHelperInvocation: true,
                shaderTerminateInvocation: true, shaderZeroInitializeWorkgroupMemory: true },
            pQueueCreateInfos: [VkDeviceQueueCreateInfo { queueFamilyIndex: line, pQueuePriorities: [1] }],
            ppEnabledExtensionNames: shows, pEnabledFeatures: can
        }) };
        device = d;
        let memory = vkGetPhysicalDeviceMemoryProperties(best);
        kinds = memory.memoryTypes.slice(0, memory.memoryTypeCount);
        queue = vkGetDeviceQueue(d.code, line, 0);
        let p = Handle(d, vkCreateCommandPool(d.code, VkCommandPoolCreateInfo { queueFamilyIndex: line }), (d, c) => vkDestroyCommandPool(d, c, null));
        pool = p;
        orders = vkAllocateCommandBuffers(d.code, VkCommandBufferAllocateInfo { commandPool: p.code, commandBufferCount: 1 })[0];
    }

    // De la mémoire pour ce besoin, de la sorte qu'il faut absolument, et si possible de celle que l'on préfère.
    method(int) memory(need: VkMemoryRequirements, wanted: int, liked: int) {
        for (let flags in [wanted | liked, wanted]) {
            for (let i, kind in kinds) {
                if ((need.memoryTypeBits >> i & 1) == 0 || (kind.propertyFlags & flags) != flags) { continue; }
                return vkAllocateMemory(device.code, VkMemoryAllocateInfo { allocationSize: need.size, memoryTypeIndex: i });
            }
        }
        throw EngineError { message: "la carte graphique n'a pas la mémoire qu'il faut" };
    }

    // Autant de points par pixel, ou moins si elle ne sait pas : 1, 2, 4 ou 8.
    method(int) samples(wanted: int) {
        var n = wanted;
        while (n > 1 && (counts & n) == 0) { n /= 2; }
        return max(n, 1);
    }

    // Attend qu'elle n'ait plus rien à faire.
    method rest() { vkCheck(vkDeviceWaitIdle(device.code), "vkDeviceWaitIdle"); }

    // --- Ses ordres ---

    // Ajoute ces ordres à ceux qu'elle recevra au prochain run : elle n'est ainsi réveillée qu'une fois.
    method later(write: (Orders) => void) {
        let o = current();
        write(o);
        o.settle();
        waiting++;
        if (waiting >= MOST_WAITING) { run(o => { }); }
    }

    private method(Orders) current() {
        if (let o = open) { return o; }
        vkCheck(vkResetCommandPool(device.code, pool.code, 0), "vkResetCommandPool");
        vkCheck(vkBeginCommandBuffer(orders, VkCommandBufferBeginInfo { flags: VK_COMMAND_BUFFER_USAGE_ONE_TIME_SUBMIT_BIT }), "vkBeginCommandBuffer");
        let o = Orders { code: orders };
        open = o;
        return o;
    }

    // Ajoute ces ordres, envoie le tout, et attend la fin.
    method run(write: (Orders) => void) { run(write, 0, 0); }

    // De même, mais pas avant le signal `after` ; et `done` est donné à la fin. 0 : aucun signal.
    method run(write: (Orders) => void, after: int, done: int) {
        let o = current();
        open = null;
        waiting = 0;
        write(o);
        vkCheck(vkEndCommandBuffer(orders), "vkEndCommandBuffer");
        vkCheck(vkQueueSubmit2(queue, [VkSubmitInfo2 {
            pWaitSemaphoreInfos: signal(after), pCommandBufferInfos: [VkCommandBufferSubmitInfo { commandBuffer: orders }], pSignalSemaphoreInfos: signal(done)
        }], 0), "vkQueueSubmit2");
        vkCheck(vkQueueWaitIdle(queue), "vkQueueWaitIdle");
        sends++;
    }
    private static method(VkSemaphoreSubmitInfo[]) signal(code: int) {
        return if (code == 0) [] else [VkSemaphoreSubmitInfo { semaphore: code, stageMask: VK_PIPELINE_STAGE_2_ALL_COMMANDS_BIT }];
    }
}

// --- Choisir la carte ---

private let FOR_WINDOWS = [VK_KHR_SURFACE_EXTENSION_NAME, "VK_KHR_xlib_surface", "VK_KHR_xcb_surface", "VK_KHR_wayland_surface", "VK_KHR_win32_surface", VK_EXT_HEADLESS_SURFACE_EXTENSION_NAME];
private let NO_CARD = "aucune carte graphique ne répond à Vulkan : il manque sans doute son pilote, « mesa-vulkan-drivers » sur Ubuntu et Debian";
private let TOO_OLD = "la carte graphique, ou son pilote, est trop ancienne : il faut Vulkan 1.3";

private method(string[]) namesOf(ask: () => VkExtensionProperties[]) {
    try { return ask().map(e => e.extensionName); } catch (e: VulkanError) { return []; }
}

private method(int) opened(extensions: string[]) {
    try {
        return vkCreateInstance(VkInstanceCreateInfo {
            pApplicationInfo: VkApplicationInfo { pApplicationName: "Gallop Engine", pEngineName: "Gallop Engine", apiVersion: VK_API_VERSION_1_3 },
            ppEnabledExtensionNames: extensions
        });
    } catch (e: VulkanError) { throw EngineError { message: NO_CARD }; }
}

// Une vraie carte passe devant celle du processeur, puis devant un logiciel qui l'imite.
private method(int?) bestOf(instance: int) {
    var best: int? = null;
    var rank = -1;
    for (let card in vkEnumeratePhysicalDevices(instance)) {
        let r = rankOf(card);
        if (r > rank) { best = card; rank = r; }
    }
    return best;
}

private method(int) rankOf(card: int) {
    let about = vkGetPhysicalDeviceProperties(card);
    if (about.apiVersion < VK_API_VERSION_1_3) { return 0; }
    return match (about.deviceType) {
        VK_PHYSICAL_DEVICE_TYPE_DISCRETE_GPU => 5;
        VK_PHYSICAL_DEVICE_TYPE_INTEGRATED_GPU => 4;
        VK_PHYSICAL_DEVICE_TYPE_VIRTUAL_GPU => 3;
        VK_PHYSICAL_DEVICE_TYPE_CPU => 2;
        else => 1;
    };
}

// Parmi ses files d'ordres, une qui sait dessiner et calculer ; null si cette carte est trop ancienne.
private method(int?) familyOf(card: int) {
    if (rankOf(card) == 0) { return null; }
    let both = VK_QUEUE_GRAPHICS_BIT | VK_QUEUE_COMPUTE_BIT;
    for (let i, f in vkGetPhysicalDeviceQueueFamilyProperties(card)) { if ((f.queueFlags & both) == both) { return i; } }
    return null;
}

// Ce que dit un refus de Vulkan à quelqu'un qui ne le connaît pas.
method(string) reasonOf(e: VulkanError) {
    return match (e.code) {
        VK_ERROR_OUT_OF_HOST_MEMORY, VK_ERROR_OUT_OF_DEVICE_MEMORY => "la carte graphique n'a plus assez de mémoire";
        VK_ERROR_DEVICE_LOST => "la carte graphique ne répond plus : un shader tourne peut-être sans fin";
        else => "la carte graphique refuse une demande (${e.message})";
    };
}
