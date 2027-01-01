// Le soleil et les lampes : ce qu'ils éclairent, et les ombres qu'ils font.
import maths.space;
import native.vulkan;
import render.frame;
import render.shadows;
import render.sight;
import render.sky;
import render.vulkan.device;
import render.vulkan.memory;
import render.vulkan.orders;
import render.vulkan.pipelines;
import render.vulkan.things;

private let CELLS = 16 * 9 * 24;            // les boîtes de lamps.glsl, et ce que chacune retient
private let MOST = 128;
private let SIMPLE = 24;                    // une forme de moins de pixels que cela fait son ombre avec moins de triangles
private let ACROSS = 8;                     // les images d'ombres des lampes, huit par huit

// L'image d'une lampe, et ce qu'elle peut montrer : pour chaque lot, les numéros des formes assez proches.
private class Tile {
    let view: LampView;
    let near: int[][];
}

class Lighting {
    private let card: Card;
    private let compare: Handle;
    private let sort: Handle;               // range les lampes par boîtes
    private let nothing: Sheet;             // à la place des ombres qui ne servent pas
    private let near: Store;
    private var lamps: Store;
    private var views: Store;
    private var sunSheet: Sheet? = null;
    private var lampSheet: Sheet? = null;
    private var sun: SunView? = null;
    private var tiles: Tile[] = [];
    private var sunSide: int = SUN_SIDE;    // la taille de chaque image du soleil,
    private var lampSide: int = SUN_SIDE / 4;       // et de celles d'une lampe
    private var count: int = 0;             // combien de lampes comptent dans cette image
    var isNew: bool = true;                 // une réserve ou une image a été remplacée : il faut une autre table

    constructor(card: Card, forms: Handle) {
        this.card = card;
        compare = card.shadowLook();
        sort = card.computing(card.shader(readBytes(inside("../../shaders/lamps.comp.spv"))!), forms);
        nothing = Sheet(card, 1, 1, SHADOWS, TO_MEASURE | TO_LOOK, 1, 1);
        near = Store(card, CELLS * MOST * 4, VK_BUFFER_USAGE_STORAGE_BUFFER_BIT, Home.Card);
        lamps = Store(card, 16 * 48, VK_BUFFER_USAGE_STORAGE_BUFFER_BIT, Home.Written);
        views = Store(card, LAMP_TILES * 64, VK_BUFFER_USAGE_STORAGE_BUFFER_BIT, Home.Written);
    }

    // Ce que les shaders y trouvent, aux numéros 1, 4, 6, 7 et 8.
    method(Given) sunGiven() { return Given.Picture(sunSheet ?? nothing, compare); }
    method(Given) lampsGiven() { return Given.Bytes(NUMBERS, lamps); }
    method(Given[]) lastGiven() { return [Given.Bytes(NUMBERS, near), Given.Picture(lampSheet ?? nothing, compare), Given.Bytes(NUMBERS, views)]; }

    // --- Préparer ---

    // Choisit ce qui éclaire cette image, et ce qui y fait de l'ombre.
    method prepare(f: Frame, sight: Sight, solid: Batch[], width: int, height: int) {
        let shading = solid.filter(b => b.shades);
        let side = max(256, min(f.shadowSide, card.largest / 2));
        if (side != sunSide) {
            sunSide = side;
            lampSide = side / 4;
            sunSheet = null;
            lampSheet = null;
            isNew = true;
        }
        sun = if (f.hasShadows && shading.length > 0 && !(f.hasSky && sunThrough(f.sun.unit()).length() == 0)) sunOver(f, shading, width, height, side) else null;
        if (sun != null && sunSheet == null) { sunSheet = shadowSheet(sunSide * 2); }

        let all = f.lights.filter(l => l.power > 0 && sight.sees(l.place, l.end()));
        count = all.length;
        tiles = [];
        let firsts = if (f.hasShadows) shadowed(f, all, shading) else [-1; all.length];
        if (tiles.length > 0 && lampSheet == null) { lampSheet = shadowSheet(lampSide * ACROSS); }
        send(all, firsts);
    }
    private method(Sheet) shadowSheet(side: int) {
        isNew = true;
        return Sheet(card, side, side, SHADOWS, TO_MEASURE | TO_LOOK, 1, 1);
    }

    private static method(SunView) sunOver(f: Frame, shading: Batch[], width: int, height: int, side: int) {
        var low = vec(1e30, 1e30, 1e30);
        var high = low.times(-1);
        for (let b in shading) {
            for (let k in 0..<b.balls.length by 4) {
                let x = b.balls[k]; let y = b.balls[k + 1]; let z = b.balls[k + 2]; let r = b.balls[k + 3];
                low = vec(min(low.x, x - r), min(low.y, y - r), min(low.z, z - r));
                high = vec(max(high.x, x + r), max(high.y, y + r), max(high.z, z + r));
            }
        }
        return sunView(f.sun.unit(vec(0, 1, 0)), f.camera, width, height, low.plus(high).times(0.5), high.minus(low).length() / 2, side);
    }

    // Les lampes qui font de l'ombre : les plus grandes à l'écran d'abord, tant qu'il reste des images. Le numéro de la première image de chacune, ou -1.
    private method(int[]) shadowed(f: Frame, all: FrameLight[], shading: Batch[]) {
        let firsts = [-1; all.length];
        if (shading.length == 0) { return firsts; }
        let order = (0..<all.length).filter(i => all[i].hasShadows);
        order.sortDownBy(i => all[i].end() / max(all[i].place.minus(f.camera.position).length(), 1));
        for (let i in order) {
            let l = all[i];
            let sides = lampViews(l.place, l.way, l.opening(), l.end());
            if (tiles.length + sides.length > LAMP_TILES) { continue; }
            firsts[i] = tiles.length;
            // Ce qui est trop loin d'elle ne peut rien cacher.
            let around = shading.map(b => {
                let own: int[] = [];
                let far = l.end();
                for (let n in 0..<b.count) {
                    let k = n * 4;
                    let x = b.balls[k] - l.place.x; let y = b.balls[k + 1] - l.place.y; let z = b.balls[k + 2] - l.place.z;
                    let most = far + b.balls[k + 3];
                    if (x * x + y * y + z * z < most * most) { own.push(n); }
                }
                return own;
            });
            for (let s in sides) { tiles.push(Tile { view: s, near: around }); }
        }
        return firsts;
    }

    // Une réserve trop petite est remplacée.
    private method send(all: FrameLight[], firsts: int[]) {
        let numbers: float[] = [];
        for (let i, l in all) {
            let c = lightOf(l.color).times(l.power);
            let w = l.way.unit(vec(0, -1, 0));
            for (let x in [l.place.x, l.place.y, l.place.z, l.end(), c.x, c.y, c.z, firsts[i], w.x, w.y, w.z, if (l.opening() > 0) cos(radians(l.opening() / 2)) else -2]) {
                numbers.push(float(x));
            }
        }
        if (numbers.length * 4 > lamps.size) { lamps = Store(card, numbers.length * 8, VK_BUFFER_USAGE_STORAGE_BUFFER_BIT, Home.Written); isNew = true; }
        lamps.put(numbers, 0);
        for (let i, t in tiles) { views.put(t.view.lines().map(x => float(x)), i * 64); }
    }

    // Ce que frame.glsl en attend : le monde vu du soleil, ses quatre images, combien il y en a, et sa profondeur.
    method(double[]) settings() {
        let v = sun ?? return [0.0; 34];
        let all = v.lines();
        for (let i in 0..<SUN_PARTS) {
            if (i < v.parts.length) { let p = v.parts[i]; all.pushAll([p.x, p.y, p.reach, stepOf(p)]); } else { all.pushAll([0, 0, 1, 0]); }
        }
        all.pushAll([v.parts.length, v.depth]);
        return all;
    }
    method(int) lampCount() { return count; }

    // --- Dessiner ---

    // Note ce que voient le soleil et les lampes, puis quelles lampes éclairent chaque boîte.
    method draw(o: Orders, forms: Handle, table: Table, solid: Batch[]) {
        let shading = solid.filter(b => b.shades);
        if (let v = sun) {
            let s = sunSheet!;
            o.move(s, MEASURED);
            let isAlone = v.parts.length == 1;
            o.beginShadows(s, if (isAlone) sunSide else s.width, if (isAlone) sunSide else s.height);
            o.give(PAINT, forms, 0, table);
            for (let i, p in v.parts) {
                look(o, forms, i % 2 * sunSide, i / 2 * sunSide, sunSide, v.lines(p));
                let sight = v.sight(p);
                // Ce qui est plus petit qu'un pixel n'y ferait rien.
                for (let b in shading) { b.shade(o, forms, b.runs(sight, (0..<b.count).toArray(), stepOf(p) / 2, stepOf(p) * SIMPLE)); }
            }
            o.end();
        }
        if (tiles.length > 0) {
            let s = lampSheet!;
            o.move(s, MEASURED);
            o.beginShadows(s, s.width, (tiles.length + ACROSS - 1) / ACROSS * lampSide);
            o.give(PAINT, forms, 0, table);
            for (let i, t in tiles) {
                look(o, forms, i % ACROSS * lampSide, i / ACROSS * lampSide, lampSide, t.view.lines());
                let sight = t.view.sight();
                for (let k, b in shading) { b.shade(o, forms, b.runs(sight, t.near[k], 0, 0)); }
            }
            o.end();
        }
        for (let s in [nothing, sunSheet, lampSheet]) { if (s != null) { o.move(s, READY); } }
        if (count > 0) {
            o.use(COUNT, sort);
            o.give(COUNT, forms, 0, table);
            o.count(CELLS / 64);
            o.settle();
        }
    }
    private static method look(o: Orders, forms: Handle, x: int, y: int, side: int, lines: double[]) {
        o.area(x, y, side, side);
        o.tell(forms, VK_SHADER_STAGE_VERTEX_BIT, 64, lines.map(n => float(n)));
    }
}
