// Dessiner avec la carte graphique, directement dans la fenêtre, par Vulkan. Un jeu n'a pas besoin de ce fichier : voir engine.gp.
//
// Vulkan reçoit ses demandes dans des struct du C pleines d'adresses. Notes les écrit en mémoire, et les y laisse le temps de l'appel : `form` donne
// la taille de chaque champ, 4 ou 8 octets, et `values` ce qu'il contient. Les numéros viennent de vulkan_core.h.
import screen;
import vectors;

extern "libvulkan.so.1" {
    private method(int32) vkCreateInstance(about: int, none: int, to: int64[]);
    private method vkDestroyInstance(instance: int, none: int);
    private method vkDestroySurfaceKHR(instance: int, surface: int, none: int);
    private method(int32) vkEnumeratePhysicalDevices(instance: int, count: uint32[], to: int64[]);
    private method vkGetPhysicalDeviceProperties(card: int, to: uint8[]);
    private method vkGetPhysicalDeviceQueueFamilyProperties(card: int, count: uint32[], to: uint32[]);
    private method vkGetPhysicalDeviceMemoryProperties(card: int, to: uint32[]);
    private method(int32) vkGetPhysicalDeviceSurfaceSupportKHR(card: int, family: int, surface: int, to: uint32[]);
    private method(int32) vkGetPhysicalDeviceSurfaceCapabilitiesKHR(card: int, surface: int, to: uint32[]);
    private method(int32) vkGetPhysicalDeviceSurfaceFormatsKHR(card: int, surface: int, count: uint32[], to: uint32[]);
    private method(int32) vkGetPhysicalDeviceSurfacePresentModesKHR(card: int, surface: int, count: uint32[], to: uint32[]);
    private method(int32) vkCreateDevice(card: int, about: int, none: int, to: int64[]);
    private method vkDestroyDevice(d: int, none: int);
    private method(int32) vkDeviceWaitIdle(d: int);
    private method vkGetDeviceQueue(d: int, family: int, i: int, to: int64[]);

    private method(int32) vkCreateSwapchainKHR(d: int, about: int, none: int, to: int64[]);
    private method vkDestroySwapchainKHR(d: int, chain: int, none: int);
    private method(int32) vkGetSwapchainImagesKHR(d: int, chain: int, count: uint32[], to: int64[]);
    private method(int32) vkAcquireNextImageKHR(d: int, chain: int, patience: int, semaphore: int, fence: int, to: uint32[]);
    private method(int32) vkQueuePresentKHR(queue: int, about: int);

    private method(int32) vkAllocateMemory(d: int, about: int, none: int, to: int64[]);
    private method vkFreeMemory(d: int, memory: int, none: int);
    private method(int32) vkMapMemory(d: int, memory: int, from: int, size: int, flags: int, to: int64[]);
    private method(int32) vkCreateBuffer(d: int, about: int, none: int, to: int64[]);
    private method vkDestroyBuffer(d: int, buffer: int, none: int);
    private method vkGetBufferMemoryRequirements(d: int, buffer: int, to: int64[]);
    private method(int32) vkBindBufferMemory(d: int, buffer: int, memory: int, at: int);
    private method(int32) vkCreateImage(d: int, about: int, none: int, to: int64[]);
    private method vkDestroyImage(d: int, image: int, none: int);
    private method vkGetImageMemoryRequirements(d: int, image: int, to: int64[]);
    private method(int32) vkBindImageMemory(d: int, image: int, memory: int, at: int);
    private method(int32) vkCreateImageView(d: int, about: int, none: int, to: int64[]);
    private method vkDestroyImageView(d: int, view: int, none: int);

    private method(int32) vkCreateShaderModule(d: int, about: int, none: int, to: int64[]);
    private method vkDestroyShaderModule(d: int, shader: int, none: int);
    private method(int32) vkCreatePipelineLayout(d: int, about: int, none: int, to: int64[]);
    private method vkDestroyPipelineLayout(d: int, form: int, none: int);
    private method(int32) vkCreateGraphicsPipelines(d: int, cache: int, count: int, about: int, none: int, to: int64[]);
    private method vkDestroyPipeline(d: int, pipeline: int, none: int);

    private method(int32) vkCreateSemaphore(d: int, about: int, none: int, to: int64[]);
    private method vkDestroySemaphore(d: int, semaphore: int, none: int);
    private method(int32) vkCreateFence(d: int, about: int, none: int, to: int64[]);
    private method vkDestroyFence(d: int, fence: int, none: int);
    private method(int32) vkWaitForFences(d: int, count: int, fences: int64[], all: int, patience: int);
    private method(int32) vkResetFences(d: int, count: int, fences: int64[]);
    private method(int32) vkCreateCommandPool(d: int, about: int, none: int, to: int64[]);
    private method vkDestroyCommandPool(d: int, pool: int, none: int);
    private method(int32) vkResetCommandPool(d: int, pool: int, flags: int);
    private method(int32) vkAllocateCommandBuffers(d: int, about: int, to: int64[]);
    private method(int32) vkBeginCommandBuffer(orders: int, about: int);
    private method(int32) vkEndCommandBuffer(orders: int);
    private method(int32) vkQueueSubmit2(queue: int, count: int, about: int, fence: int);

    private method vkCmdPipelineBarrier2(orders: int, about: int);
    private method vkCmdBeginRendering(orders: int, about: int);
    private method vkCmdEndRendering(orders: int);
    private method vkCmdSetViewport(orders: int, first: int, count: int, about: int);
    private method vkCmdSetScissor(orders: int, first: int, count: int, about: int);
    private method vkCmdBindPipeline(orders: int, point: int, pipeline: int);
    private method vkCmdPushConstants(orders: int, form: int, stages: int, at: int, size: int, values: float[]);
    private method vkCmdBindVertexBuffers(orders: int, first: int, count: int, buffers: int64[], places: int64[]);
    private method vkCmdDraw(orders: int, count: int, times: int, first: int, firstTime: int);
    private method vkCmdCopyImageToBuffer(orders: int, image: int, layout: int, buffer: int, count: int, about: int);
}

extern "libc.so.6" {
    private method(int64) malloc(size: int);
    private method free(at: int);
    private method memcpy(to: int, from: uint8[], size: int);
    private method memcpy(to: int, from: float[], size: int);
    private method memcpy(to: uint32[], from: int, size: int);
}

// --- Ce que Vulkan lit ---

private class Notes {
    private let places: int[] = [];

    destructor() { for (let p in places) { free(p); } }

    // Laisse ces octets en mémoire, et donne leur adresse.
    method(int) keep(bytes: int[]) {
        let at = malloc(max(bytes.length, 1));
        memcpy(at, bytes, bytes.length);
        places.push(at);
        return at;
    }

    method(int) text(s: string) { return keep((s + "\0").toBytes()); }

    // Plusieurs struct de cette forme, l'une derrière l'autre.
    method(int) pack(form: string, values: int[]) {
        if (values.length % form.length != 0) { throw EngineError { message: "forme « ${form} », ${values.length} valeurs" }; }
        let bytes: int[] = [];
        for (let i, v in values) {
            let size = if (form[i % form.length] == '8') 8 else 4;
            while (bytes.length % size != 0) { bytes.push(0); }
            bytes.pushLittleInt(v, size);
            if (i % form.length == form.length - 1 && form.contains("8")) { while (bytes.length % 8 != 0) { bytes.push(0); } }
        }
        return keep(bytes);
    }

    // Une demande : son numéro, l'adresse de ce qui la complète ou 0, puis ses champs.
    method(int) ask(kind: int, form: string, values: int[]) { return ask(kind, 0, form, values); }
    method(int) ask(kind: int, next: int, form: string, values: int[]) { return pack("48" + form, [kind, next] + values); }
}

// Un nombre à virgule, tel qu'il s'écrit dans un champ de 4 octets.
private method(int) bits(x: double) {
    let b: int[] = [];
    b.pushLittleDouble(x, 4);
    return b.littleIntAt(0, 4);
}

private method sure(code: int) {
    if (code >= 0) { return; }
    throw EngineError { message: match (code) {
        -1, -2 => "la carte graphique n'a plus assez de mémoire";
        -4 => "la carte graphique ne répond plus";
        else => "la carte graphique refuse une demande (erreur ${code} de Vulkan)";
    } };
}

private method(int) made(call: (int[]) => int) {
    let to = [0];
    sure(call(to));
    return to[0];
}

// --- La carte ---

private let NEEDED = 1 << 22 | 3 << 12;     // Vulkan 1.3
private let MOST = 16;                      // combien de cartes sont regardées, et combien de files d'ordres pour chacune
private let IS_NEAR = 1;                    // des sortes de mémoire : la plus rapide pour la carte,
private let IS_VISIBLE = 6;                 // celle où le programme écrit directement,
private let IS_CACHED = 8;                  // et celle qu'il relit vite

private struct Pick { card: int; family: int; rank: int; }

// Tout ce qui est rangé sur la carte la désigne : elle ne disparaît donc qu'après le reste, et la fenêtre après elle.
private class Device {
    let screen: Screen;
    let instance: int;
    let surface: int;
    let card: int;
    let code: int;
    let queue: int;
    let family: int;
    let name: string;
    private let kinds: int[];               // les sortes de mémoire

    constructor(screen: Screen) {
        this.screen = screen;
        let n = Notes { };
        let app = n.ask(0, "84844", [n.text("jeu"), 1, n.text("Gallop Engine"), 1, NEEDED]);
        let names = screen.needs();
        let i = made(to => vkCreateInstance(n.ask(1, "484848", [0, app, 0, 0, names[1], names[0]]), 0, to));
        instance = i;
        let s = screen.surface(i);
        surface = s;
        let best = choose(i, s);
        card = best.card;
        family = best.family;

        let about = [0; 1000];
        vkGetPhysicalDeviceProperties(best.card, about);
        name = about.slice(20, 20 + about.slice(20).indexOf(0)!).toText() ?? "";
        let modern = n.ask(53, "444444444444444", [0, 0, 0, 0, 0, 0, 0, 0, 0, 1, 0, 0, 1, 0, 0]);       // synchronization2 et dynamicRendering
        let line = n.ask(2, "4448", [0, best.family, 1, n.pack("4", [bits(1)])]);
        let extras = n.pack("8", [n.text("VK_KHR_swapchain")]);
        let d = made(to => vkCreateDevice(best.card, n.ask(3, modern, "44848488", [0, 1, line, 0, 0, 1, extras, 0]), 0, to));
        code = d;
        kinds = [0; 130];
        vkGetPhysicalDeviceMemoryProperties(best.card, kinds);
        queue = made(to => { vkGetDeviceQueue(d, best.family, 0, to); return 0; });
    }

    destructor() {
        vkDestroyDevice(code, 0);
        vkDestroySurfaceKHR(instance, surface, 0);
        vkDestroyInstance(instance, 0);
    }

    // La meilleure carte qui sache dessiner dans cette fenêtre, et sa file d'ordres.
    private static method(Pick) choose(instance: int, surface: int) {
        let count = [MOST];
        let cards = [0; MOST];
        vkEnumeratePhysicalDevices(instance, count, cards);
        var best = Pick { card: 0, family: 0, rank: 0 };
        for (let c in cards.slice(0, count[0])) {
            let about = [0; 1000];
            vkGetPhysicalDeviceProperties(c, about);
            if (about.littleIntAt(0, 4) < NEEDED) { continue; }
            // Une vraie carte passe devant celle du processeur, puis devant un logiciel qui l'imite.
            let rank = match (about.littleIntAt(16, 4)) { 2 => 5; 1 => 4; 3 => 3; 4 => 2; else => 1; };
            if (rank <= best.rank) { continue; }
            let lines = [MOST];
            let all = [0; MOST * 6];
            vkGetPhysicalDeviceQueueFamilyProperties(c, lines, all);
            for (let f in 0..<lines[0]) {
                let can = [0];
                vkGetPhysicalDeviceSurfaceSupportKHR(c, f, surface, can);
                if (all[f * 6] & 1 == 1 && can[0] == 1) { best = Pick { card: c, family: f, rank: rank }; break; }
            }
        }
        if (best.rank == 0) { throw EngineError { message: "aucune carte graphique ne convient : il faut Vulkan 1.3, et son pilote, « mesa-vulkan-drivers » sur Ubuntu et Debian" }; }
        return best;
    }

    // De la mémoire où ranger ce que Vulkan décrit dans `wants` : sa taille, et les sortes qui conviennent.
    method(int) memory(wants: int[], wanted: int, liked: int) {
        for (let flags in [wanted | liked, wanted]) {
            for (let i in 0..<kinds[0]) {
                if (wants[2] >> i & 1 == 0 || kinds[1 + i * 2] & flags != flags) { continue; }
                return made(to => vkAllocateMemory(code, Notes { }.ask(5, "84", [wants[0], i]), 0, to));
            }
        }
        throw EngineError { message: "la carte graphique n'a pas la mémoire qu'il faut" };
    }

    method rest() { vkDeviceWaitIdle(code); }
}

private let FOR_CORNERS = 0x80;             // à quoi sert une réserve
private let FOR_PHOTO = 2;

// Une réserve d'octets, que le programme et la carte voient tous les deux.
private class Store {
    private let device: Device;
    private let memory: int;
    private let at: int;
    let code: int;
    let size: int;

    constructor(device: Device, size: int, use: int, liked: int) {
        this.device = device;
        this.size = size;
        let d = device.code;
        let b = made(to => vkCreateBuffer(d, Notes { }.ask(12, "484448", [0, size, use, 0, 0, 0]), 0, to));
        code = b;
        let wants = [0, 0, 0];
        vkGetBufferMemoryRequirements(d, b, wants);
        let m = device.memory(wants, IS_VISIBLE, liked);
        memory = m;
        sure(vkBindBufferMemory(d, b, m, 0));
        at = made(to => vkMapMemory(d, m, 0, size, 0, to));
    }

    destructor() {
        vkDestroyBuffer(device.code, code, 0);
        vkFreeMemory(device.code, memory, 0);
    }

    method put(from: float[], count: int, place: int) {
        if (count > from.length || place + count * 4 > size) { throw EngineError { message: "${count} nombres ne tiennent pas dans cette réserve" }; }
        memcpy(at + place, from, count * 4);
    }
    method take(to: int[]) { memcpy(to, at, min(to.length * 4, size)); }
}

private let DEPTHS = 126;                   // une distance, dans un nombre à virgule
private let TO_DRAW = 0x10;
private let TO_MEASURE = 0x20;
private let SAMPLES = 4;                    // chaque pixel est calculé en 4 points, pour des bords lisses

private method(int) viewed(device: Device, image: int, format: int) {
    let aspect = if (format == DEPTHS) 2 else 1;
    return made(to => vkCreateImageView(device.code, Notes { }.ask(15, "4844444444444", [0, image, 1, format, 0, 0, 0, 0, aspect, 0, 1, 0, 1]), 0, to));
}

// Une image où la carte travaille.
private class Sheet {
    private let device: Device;
    private let memory: int;
    let code: int;
    let view: int;

    constructor(device: Device, width: int, height: int, format: int, use: int) {
        this.device = device;
        let d = device.code;
        let i = made(to => vkCreateImage(d, Notes { }.ask(14, "444444444444484", [0, 1, format, width, height, 1, 1, 1, SAMPLES, 0, use, 0, 0, 0, 0]), 0, to));
        code = i;
        let wants = [0, 0, 0];
        vkGetImageMemoryRequirements(d, i, wants);
        let m = device.memory(wants, 0, IS_NEAR);
        memory = m;
        sure(vkBindImageMemory(d, i, m, 0));
        view = viewed(device, i, format);
    }

    destructor() {
        vkDestroyImageView(device.code, view, 0);
        vkDestroyImage(device.code, code, 0);
        vkFreeMemory(device.code, memory, 0);
    }
}

// Les images que la fenêtre montre tour à tour. Il en faut d'autres quand elle change de taille.
private class Chain {
    private let device: Device;
    let code: int;
    let format: int;
    let width: int;
    let height: int;
    let images: int[];
    let views: int[] = [];
    let ready: int[] = [];                  // pour chacune, le signal qu'elle est dessinée
    let colors: Sheet;
    let depths: Sheet;

    constructor(device: Device, old: int, isUncapped: bool) {
        this.device = device;
        let d = device.code;
        let can = [0; 13];
        sure(vkGetPhysicalDeviceSurfaceCapabilitiesKHR(device.card, device.surface, can));
        let asked = device.screen.size();
        let w = if (can[2] == 0xFFFFFFFF) max(can[4], min(asked[0], can[6])) else can[2];
        let h = if (can[3] == 0xFFFFFFFF) max(can[5], min(asked[1], can[7])) else can[3];
        width = w;
        height = h;
        let f = bestFormat(device);
        format = f[0];
        let count = if (can[1] == 0) max(can[0], 3) else min(max(can[0], 3), can[1]);
        let alpha = if (can[11] & 1 == 1) 1 else 8;         // opaque, si la fenêtre le permet
        let c = made(to => vkCreateSwapchainKHR(d, Notes { }.ask(1000001000, "48444444444844448", [0, device.surface, count, f[0], f[1], w, h, 1, TO_DRAW | 1, 0, 0, 0,
            can[10], alpha, mode(device, isUncapped), 1, old]), 0, to));
        code = c;
        let many = [MOST];
        let all = [0; MOST];
        sure(vkGetSwapchainImagesKHR(d, c, many, all));
        images = all.slice(0, many[0]);
        for (let i in all.slice(0, many[0])) {
            views.push(viewed(device, i, f[0]));
            ready.push(made(to => vkCreateSemaphore(d, Notes { }.ask(9, "4", [0]), 0, to)));
        }
        colors = Sheet(device, w, h, f[0], TO_DRAW);
        depths = Sheet(device, w, h, DEPTHS, TO_MEASURE);
    }

    destructor() {
        for (let v in views) { vkDestroyImageView(device.code, v, 0); }
        for (let s in ready) { vkDestroySemaphore(device.code, s, 0); }
        vkDestroySwapchainKHR(device.code, code, 0);
    }

    // Une couleur par octet, bleu, vert puis rouge, que la carte éclaircit elle-même comme le veut un écran.
    private static method(int[2]) bestFormat(device: Device) {
        let count = [100];
        let all = [0; 200];
        vkGetPhysicalDeviceSurfaceFormatsKHR(device.card, device.surface, count, all);
        for (let i in 0..<count[0]) { if (all[i * 2] == 50 && all[i * 2 + 1] == 0) { return [50, 0]; } }
        throw EngineError { message: "la fenêtre n'accepte pas les couleurs du moteur" };
    }

    // Une image à chaque passage de l'écran, ou, pour mesurer la vitesse, autant que possible.
    private static method(int) mode(device: Device, isUncapped: bool) {
        if (!isUncapped) { return 2; }
        let count = [MOST];
        let all = [0; MOST];
        vkGetPhysicalDeviceSurfacePresentModesKHR(device.card, device.surface, count, all);
        let known = all.slice(0, count[0]);
        return if (known.contains(0)) 0 else if (known.contains(1)) 1 else 2;
    }
}

// --- Les formes ---

let CORNER = 6;                             // un coin : sa place, puis vers où il regarde
let COPY = 16;                              // une forme posée dans le monde : voir solid.vert

// Des triangles, trois coins chacun, rangés dans le sens inverse d'une montre vus de dehors.
class Mesh {
    let corners: float[];
    method(int) count() { return corners.length / CORNER; }
}

// Un cube d'un mètre de côté, autour de (0, 0, 0).
method(Mesh) boxMesh() {
    let t: float[] = [];
    for (let axis in 0..2) {
        for (let way in [-1.0, 1.0]) {
            let n = onAxis(axis, way);
            let u = onAxis((axis + 1) % 3, 0.5);
            let v = onAxis((axis + 2) % 3, 0.5 * way);
            let c = n.times(0.5);
            let square = [c.minus(u).minus(v), c.plus(u).minus(v), c.plus(u).plus(v), c.minus(u).plus(v)];
            for (let i in [0, 1, 2, 0, 2, 3]) { addCorner(t, square[i], n); }
        }
    }
    return Mesh { corners: t };
}

// Une boule d'un mètre de large.
method(Mesh) ballMesh() {
    let rows = 16;
    let columns = 32;
    let at = (row: int, column: int) => {
        let a = PI * row / rows;
        let b = 2 * PI * column / columns;
        return vec(sin(a) * sin(b), cos(a), sin(a) * cos(b));
    };
    let t: float[] = [];
    for (let r in 0..<rows) {
        for (let c in 0..<columns) {
            let square = [at(r, c), at(r + 1, c), at(r + 1, c + 1), at(r, c + 1)];
            for (let i in [0, 1, 2, 0, 2, 3]) { addCorner(t, square[i].times(0.5), square[i]); }
        }
    }
    return Mesh { corners: t };
}

private method(Vec3) onAxis(axis: int, x: double) { return vec(if (axis == 0) x else 0, if (axis == 1) x else 0, if (axis == 2) x else 0); }

private method addCorner(t: float[], p: Vec3, n: Vec3) {
    for (let x in [p.x, p.y, p.z, n.x, n.y, n.z]) { t.push(float(x)); }
}

// Toutes les copies d'une même forme, dessinées d'un seul ordre.
class Batch {
    let mesh: Mesh;
    let data: float[] = [];
    var count: int = 0;

    // La place des 16 nombres d'une copie de plus.
    method(int) next() {
        let at = count * COPY;
        count++;
        while (data.length < at + COPY) { data.push(0); }
        return at;
    }
}

// Ce qu'il faut savoir pour dessiner une image.
struct Look {
    eye: Vec3;
    yaw: double;
    pitch: double;
    angle: double;                          // ce que l'œil voit de haut en bas, en degrés
    sun: Vec3;                              // de quel côté est le soleil
    light: Color;
    sky: Color;
    ambient: double;                        // la part de lumière qui reste à l'ombre
    fog: double;                            // 0.02 en met un peu
}

private method(float[]) linear(c: Color) { return [c.red(), c.green(), c.blue()].map(x => float(pow(x / 255.0, 2.2))); }

// --- Dessiner ---

private let AT_ONCE = 2;                    // pendant que la carte dessine une image, le jeu prépare la suivante

// Ce qui sert à préparer une image, et que la carte lit encore un moment.
private class Turn {
    private let device: Device;
    private let pool: int;
    let orders: int;
    let fence: int;                         // la carte a fini
    let came: int;                          // une image de la fenêtre est libre
    var copies: Store;

    constructor(device: Device) {
        this.device = device;
        let d = device.code;
        let n = Notes { };
        let p = made(to => vkCreateCommandPool(d, n.ask(39, "44", [0, device.family]), 0, to));
        pool = p;
        orders = made(to => vkAllocateCommandBuffers(d, n.ask(40, "844", [p, 0, 1]), to));
        fence = made(to => vkCreateFence(d, n.ask(8, "4", [1]), 0, to));
        came = made(to => vkCreateSemaphore(d, n.ask(9, "4", [0]), 0, to));
        copies = Store(device, 256 * COPY * 4, FOR_CORNERS, IS_NEAR);
    }

    destructor() {
        vkDestroySemaphore(device.code, came, 0);
        vkDestroyFence(device.code, fence, 0);
        vkDestroyCommandPool(device.code, pool, 0);
    }

    method wait() { sure(vkWaitForFences(device.code, 1, [fence], 1, -1)); }

    method begin() {
        sure(vkResetFences(device.code, 1, [fence]));
        sure(vkResetCommandPool(device.code, pool, 0));
        sure(vkBeginCommandBuffer(orders, Notes { }.ask(42, "48", [1, 0])));
    }
}

private let OUT_OF_DATE = -1000001004;      // la fenêtre a changé de taille
private let SUBOPTIMAL = 1000001003;

private let NOTHING = 0;                    // les rangements d'une image : Vulkan veut les savoir à chaque usage
private let DRAWN = 2;
private let MEASURED = 3;
private let TAKEN = 6;
private let SHOWN = 1000001002;

private let DRAWING = 0x400;                // les étapes : écrire des couleurs, comparer des distances, copier
private let MEASURING = 0x300;
private let COPYING = 0x1000;
private let READING = 0x4000;

class Painter {
    var isUncapped: bool = false;           // plus vite que l'écran, pour mesurer
    var photo: string? = null;              // la prochaine image ira aussi dans ce fichier .png
    private let device: Device;
    private var chain: Chain? = null;
    private let turns: Turn[] = [];
    private var turn: int = 0;
    private let form: int;
    private let solid: int;
    private let sky: int;
    private let meshes: Store[Mesh] = [];

    constructor(screen: Screen) {
        let d = Device(screen);
        device = d;
        for (let i in 1..AT_ONCE) { turns.push(Turn(d)); }
        let n = Notes { };
        let f = made(to => vkCreatePipelineLayout(d.code, n.ask(30, "44848", [0, 0, 0, 1, n.pack("444", [0x11, 0, 128])]), 0, to));
        form = f;
        solid = drawing(d, f, readBytes(inside("shaders/solid.vert.spv"))!, readBytes(inside("shaders/solid.frag.spv"))!, false);
        sky = drawing(d, f, readBytes(inside("shaders/sky.vert.spv"))!, readBytes(inside("shaders/sky.frag.spv"))!, true);
    }

    destructor() {
        device.rest();
        vkDestroyPipeline(device.code, solid, 0);
        vkDestroyPipeline(device.code, sky, 0);
        vkDestroyPipelineLayout(device.code, form, 0);
    }

    method(string) cardName() { return device.name; }

    private method(Chain) current() {
        if (let c = chain) { return c; }
        let c = Chain(device, 0, isUncapped);
        chain = c;
        return c;
    }

    // La fenêtre a changé : il lui faut d'autres images.
    private method renew() {
        device.rest();
        chain = Chain(device, chain?.code ?? 0, isUncapped);
    }

    // Dessine tout, et le montre.
    method draw(look: Look, batches: Batch[]) {
        let size = device.screen.size();
        if (size[0] == 0 || size[1] == 0) { return; }
        var c = current();
        if (c.width != size[0] || c.height != size[1]) { renew(); c = current(); }
        let t = turns[turn];
        t.wait();
        let which = [0];
        let got = vkAcquireNextImageKHR(device.code, c.code, -1, t.came, 0, which);
        if (got == OUT_OF_DATE) { renew(); return; }
        sure(got);
        turn = (turn + 1) % AT_ONCE;

        var total = 0;
        for (let b in batches) { total += b.count; }
        if (total * COPY * 4 > t.copies.size) { t.copies = Store(device, total * 2 * COPY * 4, FOR_CORNERS, IS_NEAR); }
        t.begin();
        let i = which[0];
        write(t, c, i, look, batches);
        var album: Store? = null;
        if (photo != null) {
            let s = Store(device, c.width * c.height * 4, FOR_PHOTO, IS_CACHED);
            album = s;
            move(t.orders, c.images[i], DRAWN, TAKEN, DRAWING, 0x100, COPYING, 0x800, 1);
            vkCmdCopyImageToBuffer(t.orders, c.images[i], TAKEN, s.code, 1, Notes { }.pack("84444444444444", [0, 0, 0, 1, 0, 0, 1, 0, 0, 0, c.width, c.height, 1, 0]));
            let n = Notes { };
            vkCmdPipelineBarrier2(t.orders, n.ask(1000314003, "4484848", [0, 1, n.ask(1000314000, "8888", [COPYING, 0x1000, READING, 0x2000]), 0, 0, 0, 0]));
            move(t.orders, c.images[i], TAKEN, SHOWN, COPYING, 0x800, 0, 0, 1);
        } else {
            move(t.orders, c.images[i], DRAWN, SHOWN, DRAWING, 0x100, 0, 0, 1);
        }
        sure(vkEndCommandBuffer(t.orders));
        let n = Notes { };
        let after = n.ask(1000314005, "8884", [t.came, 0, DRAWING, 0]);
        let done = n.ask(1000314005, "8884", [c.ready[i], 0, 0x10000, 0]);
        sure(vkQueueSubmit2(device.queue, 1, n.ask(1000314004, "4484848", [0, 1, after, 1, n.ask(1000314006, "84", [t.orders, 0]), 1, done]), t.fence));
        if (let s = album) { develop(s, c); }
        let shown = vkQueuePresentKHR(device.queue, n.ask(1000001001, "484888", [1, n.pack("8", [c.ready[i]]), 1, n.pack("8", [c.code]), n.pack("4", [i]), 0]));
        if (shown == OUT_OF_DATE || shown == SUBOPTIMAL) { renew(); } else { sure(shown); }
    }

    private method develop(s: Store, c: Chain) {
        device.rest();
        let pixels = [0; c.width * c.height];
        s.take(pixels);
        let picture = Canvas(c.width, c.height);
        picture.setPixels(pixels.map(p => p | 0xFF000000));
        picture.save(photo ?? "photo.png");
        photo = null;
    }

    // Les ordres qui dessinent cette image.
    private method write(t: Turn, c: Chain, i: int, look: Look, batches: Batch[]) {
        let n = Notes { };
        let o = t.orders;
        move(o, c.images[i], NOTHING, DRAWN, DRAWING, 0, DRAWING, 0x100, 1);
        move(o, c.colors.code, NOTHING, DRAWN, DRAWING, 0x100, DRAWING, 0x100, 1);
        move(o, c.depths.code, NOTHING, MEASURED, MEASURING, 0x400, MEASURING, 0x600, 2);
        // Les 4 points de chaque pixel donnent ensemble l'image de la fenêtre, puis s'oublient : la carte n'a pas à les ranger.
        let colors = n.ask(1000044001, "84484444444", [c.colors.view, DRAWN, 2, c.views[i], DRAWN, 2, 1, 0, 0, 0, 0]);
        let depths = n.ask(1000044001, "84484444444", [c.depths.view, MEASURED, 0, 0, 0, 1, 1, 0, 0, 0, 0]);
        vkCmdBeginRendering(o, n.ask(1000044000, "44444444888", [0, 0, 0, c.width, c.height, 1, 0, 1, colors, depths, 0]));
        vkCmdSetViewport(o, 0, 1, n.pack("4", [0, 0, bits(c.width), bits(c.height), 0, bits(1)]));
        vkCmdSetScissor(o, 0, 1, n.pack("4", [0, 0, c.width, c.height]));

        let sun = look.sun.unit();
        let values = viewOf(look.eye, look.yaw, look.pitch, look.angle, c.width / double(c.height));
        values.pushAll([float(look.eye.x), float(look.eye.y), float(look.eye.z), float(look.fog)]);
        values.pushAll([float(sun.x), float(sun.y), float(sun.z), float(look.ambient)]);
        values.pushAll(linear(look.sky) + [float(0)] + linear(look.light) + [float(0)]);
        vkCmdPushConstants(o, form, 0x11, 0, 128, values);

        vkCmdBindPipeline(o, 0, solid);
        var first = 0;
        for (let b in batches) {
            if (b.count == 0) { continue; }
            t.copies.put(b.data, b.count * COPY, first * COPY * 4);
            vkCmdBindVertexBuffers(o, 0, 2, [stored(b.mesh).code, t.copies.code], [0, 0]);
            vkCmdDraw(o, b.mesh.count(), b.count, 0, first);
            first += b.count;
        }
        vkCmdBindPipeline(o, 0, sky);
        vkCmdDraw(o, 3, 1, 0, 0);
        vkCmdEndRendering(o);
    }

    // Les coins de cette forme, donnés à la carte la première fois.
    private method(Store) stored(m: Mesh) {
        if (let s = meshes[m]) { return s; }
        let s = Store(device, m.corners.length * 4, FOR_CORNERS, IS_NEAR);
        s.put(m.corners, m.corners.length, 0);
        meshes[m] = s;
        return s;
    }

    // Change le rangement d'une image, une fois finie l'étape d'avant.
    private static method move(orders: int, image: int, from: int, to: int, stage: int, access: int, nextStage: int, nextAccess: int, aspect: int) {
        let n = Notes { };
        let about = n.ask(1000314002, "88884444844444", [stage, access, nextStage, nextAccess, from, to, 0, 0, image, aspect, 0, 1, 0, 1]);
        vkCmdPipelineBarrier2(orders, n.ask(1000314003, "4484848", [0, 0, 0, 0, 0, 1, about]));
    }

    // Une façon de dessiner : les formes, ou le ciel derrière elles.
    private static method(int) drawing(device: Device, form: int, vertex: int[], fragment: int[], isSky: bool) {
        let d = device.code;
        let n = Notes { };
        let shader = (code: int[]) => made(to => vkCreateShaderModule(d, n.ask(16, "488", [0, code.length, n.keep(code)]), 0, to));
        let v = shader(vertex);
        let f = shader(fragment);
        let name = n.text("main");
        let format = n.ask(1000044002, "44844", [0, 1, n.pack("4", [50]), DEPTHS, 0]);
        let bindings = [0, CORNER * 4, 0, 1, COPY * 4, 1];
        let fields = [0, 0, 106, 0, 1, 0, 106, 12];
        for (let i in 0..3) { fields.pushAll([2 + i, 1, 109, i * 16]); }
        let input = if (isSky) n.ask(19, "44848", [0, 0, 0, 0, 0]) else n.ask(19, "44848", [0, 2, n.pack("444", bindings), 6, n.pack("4444", fields)]);
        let about = n.ask(28, format, "44" + "8888888888" + "88484", [0, 2, n.pack("4844888", [18, 0, 0, 1, v, name, 0, 18, 0, 0, 16, f, name, 0]),
            input,
            n.ask(20, "444", [0, 3, 0]), 0,
            n.ask(22, "44848", [0, 1, 0, 1, 0]),
            n.ask(23, "44444444444", [0, 0, 0, 0, if (isSky) 0 else 2, 0, 0, 0, 0, 0, bits(1)]),
            n.ask(24, "4444844", [0, SAMPLES, 0, 0, 0, 0, 0]),
            n.ask(25, "4444444444444444444444", [0, 1, if (isSky) 0 else 1, if (isSky) 6 else 4, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, bits(1)]),
            n.ask(26, "444484444", [0, 0, 0, 1, n.pack("44444444", [0, 0, 0, 0, 0, 0, 0, 15]), 0, 0, 0, 0]),
            n.ask(27, "448", [0, 2, n.pack("4", [0, 1])]),
            form, 0, 0, 0, 0]);
        let made = made(to => vkCreateGraphicsPipelines(d, 0, 1, about, 0, to));
        vkDestroyShaderModule(d, v, 0);
        vkDestroyShaderModule(d, f, 0);
        return made;
    }
}

test "les formes regardent vers le dehors" {
    for (let m in [boxMesh(), ballMesh()]) {
        check(m.count() % 3 == 0);
        let at = (i: int, k: int) => vec(m.corners[i * CORNER + k], m.corners[i * CORNER + k + 1], m.corners[i * CORNER + k + 2]);
        for (let i in 0..<m.count() by 3) {
            let side = at(i + 1, 0).minus(at(i, 0)).cross(at(i + 2, 0).minus(at(i, 0)));
            if (side.length() > 1e-9) { check(side.dot(at(i, 3)) > 0); }        // aux pôles d'une boule, un triangle sur deux est vide
        }
    }
}
