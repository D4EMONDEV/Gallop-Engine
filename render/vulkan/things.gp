// Ce que la carte sait déjà des modèles et des images, et ce qu'elle dessine d'un seul ordre.
import asset.model;
import asset.simpler;
import maths.space;
import native.vulkan;
import render.frame;
import render.sight;
import render.vulkan.device;
import render.vulkan.memory;
import render.vulkan.orders;
import render.vulkan.pipelines;

let FOR_CORNERS = VK_BUFFER_USAGE_VERTEX_BUFFER_BIT;
private let FOR_FACES = VK_BUFFER_USAGE_INDEX_BUFFER_BIT;
private let FOR_COPY = VK_BUFFER_USAGE_TRANSFER_SRC_BIT;

let TO_DRAW = VK_IMAGE_USAGE_COLOR_ATTACHMENT_BIT;
let TO_MEASURE = VK_IMAGE_USAGE_DEPTH_STENCIL_ATTACHMENT_BIT;
let TO_LOOK = VK_IMAGE_USAGE_SAMPLED_BIT;
let TO_WRITE = VK_IMAGE_USAGE_STORAGE_BIT;
let TO_COPY = VK_IMAGE_USAGE_TRANSFER_SRC_BIT | VK_IMAGE_USAGE_TRANSFER_DST_BIT;

// Un modèle dans la mémoire de la carte.
class Mesh {
    let corners: Store;
    let faces: Store;
    let bones: Store?;
    let less: Simpler[];                    // le même en plus simple, puis en bien plus simple : leurs triangles suivent les vrais
    let starts: int[];
    let id: int;
    var last: int = 0;                      // la dernière image où il a servi

    constructor(card: Card, m: ModelData, id: int) {
        this.id = id;
        corners = stored(card, m.corners, FOR_CORNERS);
        let s = simpler(m, 8);
        let t = simpler(m, 4);
        less = [s, t];
        starts = [m.faces.length, m.faces.length + s.faces.length];
        let all = m.faces + s.faces + t.faces;
        let f = Store(card, max(all.length, 1) * 4, FOR_FACES, Home.Written);
        f.putInts(all, 0);
        faces = f;
        bones = if (m.bones.length == 0) null else stored(card, m.bones, FOR_CORNERS);
    }

    private static method(Store) stored(card: Card, numbers: float[], use: int) {
        let s = Store(card, max(numbers.length, 1) * 4, use, Home.Written);
        s.put(numbers, 0);
        return s;
    }
}

// Une image dans la mémoire de la carte.
class Skin {
    let sheet: Sheet;
    let look: Handle;
    let id: int;
    let isClear: bool;                      // on voit à travers par endroits
    let isCut: bool;                        // elle a des trous bien nets : chaque pixel y est, ou n'y est pas
    var last: int = 0;

    constructor(card: Card, look: Handle, width: int, height: int, pixels: int[], id: int) {
        this.look = look;
        this.id = id;
        let s = Sheet(card, width, height, COLORS, TO_LOOK | TO_COPY, 1, levelsOf(width, height));
        sheet = s;
        let from = Store(card, pixels.length * 4, FOR_COPY, Home.Written);
        from.putInts(pixels, 0);
        card.run(o => o.fill(s, from));
        let hasHoles = pixels.any(p => p >>> 24 < 255);
        let isNet = hasHoles && pixels.all(p => p >>> 24 is 0 or 255);
        isCut = isNet;
        isClear = hasHoles && !isNet;
    }
}

// Ce qui habille une partie d'un modèle : son image, son relief, sa matière et ce qui y brille.
class Dress {
    let table: Table;
    let skins: Skin[];
    let id: int;
    method(bool) isClear() { return skins[0].isClear; }
    method(bool) isCut() { return skins[0].isCut; }
}

// Une façon de dessiner : pour de bon, puis pour les ombres.
class Paint {
    let pipeline: Handle;
    let shadow: Handle;
    let holes: Handle;                      // l'ombre d'une image trouée
    let id: int;
}

// Une partie d'un objet, à dessiner.
class Piece {
    let item: Item;
    let part: Part;
    let number: int;                        // le sien, dans le modèle
    let dress: Dress;
    let bone: int;                          // le premier de ses os dans cette image, ou -1
}

// De près, un modèle garde tous ses triangles ; il en a une version simple, et une autre pour quelques pixels.
let LEVELS = 3;

// Des parties pareilles, dessinées d'un seul ordre.
class Batch {
    let mesh: Mesh;
    let dress: Dress;
    let paint: Paint;
    let firsts: int[];                      // ses coins, dans chacune de ses versions,
    let corners: int[];                     // et combien
    let values: float[];                    // les nombres de son shader
    let hides: bool;                        // sinon, on voit à travers
    let shades: bool;                       // il fait de l'ombre
    let data: float[] = [];                 // ce que corner.glsl attend de chacune
    let balls: double[] = [];               // et une boule qui la contient : son milieu, puis son rayon
    var count: int = 0;
    let seen: int[] = [0; LEVELS];          // combien se voient dans chaque version, les plus proches d'abord ; les dernières ne font que de l'ombre
    var firstItem: int = 0;

    // Celles que voit cette lumière, parmi `among`, par suites : le premier numéro de chacune, combien, et leur version. Celles de moins de
    // `least` mètres de rayon ne comptent pas ; une version simple suffit sous `small` mètres, et la plus simple sous le tiers.
    method(int[]) runs(sight: Sight, among: int[], least: double, small: double) {
        let found: int[] = [];
        var last = -2;
        for (let i in among) {
            let k = i * 4;
            let r = balls[k + 3];
            if (r < least || !sight.sees(vec(balls[k], balls[k + 1], balls[k + 2]), r)) { continue; }
            let level = if (r >= small) 0 else if (r * 3 >= small) 1 else 2;
            if (i == last + 1 && found.last() == level) { found[found.length - 2] += 1; } else { found.pushAll([i, 1, level]); }
            last = i;
        }
        return found;
    }

    // Dessine l'ombre de ces suites.
    method shade(o: Orders, forms: Handle, runs: int[]) {
        if (runs.length == 0) { return; }
        if (dress.isCut()) {
            o.use(PAINT, paint.holes);
            o.give(PAINT, forms, 1, dress.table);
        } else { o.use(PAINT, paint.shadow); }
        place(o);
        for (let k in 0..<runs.length by 3) { draw(o, runs[k], runs[k + 1], runs[k + 2]); }
    }

    // Dessine celles que voit la caméra.
    method color(o: Orders, forms: Handle) {
        if (seen.sum() == 0) { return; }
        o.use(PAINT, paint.pipeline);
        o.hides(hides);
        o.give(PAINT, forms, 1, dress.table);
        o.tell(forms, VK_SHADER_STAGE_FRAGMENT_BIT, 0, values);
        place(o);
        var from = 0;
        for (let level, n in seen) { if (n > 0) { draw(o, from, n, level); from += n; } }
    }

    private method draw(o: Orders, from: int, count: int, level: int) { o.draw(firsts[level], corners[level], firstItem + from, count); }
    private method place(o: Orders) {
        o.corners(mesh.corners, items!, mesh.faces);
        if (let x = mesh.bones) { o.list(2, x); }
    }
    var items: Store? = null;               // où est `data`, dans la mémoire de la carte
}
