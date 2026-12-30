// Dessiner une image avec la carte graphique : ses ombres, ses objets, ce que l'on voit à travers, puis ce qui éblouit.
import asset.model;
import core;
import native.vulkan;
import render.frame;
import render.sky;
import render.vulkan.device;
import render.vulkan.memory;
import render.vulkan.orders;
import render.vulkan.pipelines;

private let NEAREST = 0.02;                 // rien n'est dessiné plus près de la caméra
private let SHADOW_SIDE = 2048;             // la taille de l'image des ombres
private let SHADOW_REACH = 25;              // dans une plus grande scène, il n'y a d'ombres qu'à cette distance : elles restent nettes
private let AROUND_SIDE = 512;              // la taille de ce qui entoure la scène, deux fois moins haute
private let IDLE = 600;                     // un modèle ou une image qui ne sert plus quitte la carte après autant de dessins

private let FOR_CORNERS = VK_BUFFER_USAGE_VERTEX_BUFFER_BIT;
private let FOR_FACES = VK_BUFFER_USAGE_INDEX_BUFFER_BIT;
private let FOR_NUMBERS = VK_BUFFER_USAGE_STORAGE_BUFFER_BIT;
private let FOR_FRAME = VK_BUFFER_USAGE_UNIFORM_BUFFER_BIT;
private let FOR_COPY = VK_BUFFER_USAGE_TRANSFER_SRC_BIT;

private let TO_DRAW = VK_IMAGE_USAGE_COLOR_ATTACHMENT_BIT;
private let TO_MEASURE = VK_IMAGE_USAGE_DEPTH_STENCIL_ATTACHMENT_BIT;
private let TO_LOOK = VK_IMAGE_USAGE_SAMPLED_BIT;
private let TO_WRITE = VK_IMAGE_USAGE_STORAGE_BIT;
private let TO_COPY = VK_IMAGE_USAGE_TRANSFER_SRC_BIT | VK_IMAGE_USAGE_TRANSFER_DST_BIT;

private let PLACING = VK_SHADER_STAGE_VERTEX_BIT;           // les étapes d'un shader : placer les coins, colorier, calculer
private let COLORING = VK_SHADER_STAGE_FRAGMENT_BIT;
private let COUNTING = VK_SHADER_STAGE_COMPUTE_BIT;

// Un modèle dans la mémoire de la carte.
private class Mesh {
    let corners: Store;
    let faces: Store;
    let bones: Store?;
    let id: int;
    var last: int = 0;                      // la dernière image où il a servi

    constructor(card: Card, m: Model, id: int) {
        this.id = id;
        corners = stored(card, m.corners, FOR_CORNERS);
        let f = Store(card, max(m.faces.length, 1) * 4, FOR_FACES, Home.Written);
        f.putInts(m.faces, 0);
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
private class Skin {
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
private class Dress {
    let table: Table;
    let skins: Skin[];
    let id: int;
    method(bool) isClear() { return skins[0].isClear; }
    method(bool) isCut() { return skins[0].isCut; }
}

// Une façon de dessiner : pour de bon, puis pour les ombres.
private class Paint {
    let pipeline: Handle;
    let shadow: Handle;
    let holes: Handle;                      // l'ombre d'une image trouée
    let id: int;
}

// Une partie d'un objet, à dessiner.
private class Piece {
    let item: Item;
    let part: Part;
    let number: int;                        // le sien, dans le modèle
    let dress: Dress;
    let bone: int;                          // le premier de ses os dans cette image, ou -1
    let isClear: bool;
}

// Des parties pareilles, dessinées d'un seul ordre.
private class Batch {
    let mesh: Mesh;
    let dress: Dress;
    let paint: Paint;
    let first: int;                         // ses coins
    let corners: int;
    let values: float[];                    // les nombres de son shader
    let hides: bool;                        // sinon, on voit à travers
    let shades: bool;                       // il fait de l'ombre
    let data: float[] = [];
    var count: int = 0;
    var firstItem: int = 0;
}

// Là où la carte dessine. Il en faut une autre quand la taille change.
private class Easel {
    let width: int;
    let height: int;
    let colors: Sheet;                      // en plusieurs points par pixel,
    let depths: Sheet;
    let drawn: Sheet;                       // puis leur moyenne
    let halo: Sheet;                        // ce qui y éblouit
    let shown: Sheet;                       // l'image finie
    let table: Table;
    let haloTable: Table;
    var behind: Sheet? = null;              // ce que l'on voit à travers un verre

    constructor(card: Card, form: Handle, haloForm: Handle, look: Handle, width: int, height: int) {
        this.width = width;
        this.height = height;
        colors = Sheet(card, width, height, LIGHTS, TO_DRAW, SAMPLES, 1);
        depths = Sheet(card, width, height, DEPTHS, TO_MEASURE, SAMPLES, 1);
        let d = Sheet(card, width, height, LIGHTS, TO_DRAW | TO_LOOK | TO_COPY, 1, 1);
        drawn = d;
        let levels = max(1, min(levelsOf(min(width, height), 1) - 4, 7));       // les plus petites images d'un halo ne se verraient pas
        let h = Sheet(card, (width + 3) / 4, (height + 3) / 4, LIGHTS, TO_WRITE | TO_LOOK | TO_COPY, 1, levels);
        halo = h;
        let s = Sheet(card, width, height, LIGHTS, TO_WRITE | TO_LOOK, 1, 1);
        shown = s;
        table = Table(card, form, [Given.Picture(d, look), Given.Blank(s), Given.Picture(h, look)]);
        haloTable = Table(card, haloForm, [Given.Picture(d, look), Given.Blank(h)]);
    }
}

class Painter {
    private let card: Card;
    private var easel: Easel? = null;
    private let shadows: Sheet;
    private let around: Sheet;              // ce qui entoure la scène
    private var aroundNow: string = "";
    private let settings: Store;
    private var items: Store;
    private var lamps: Store;
    private var bones: Store;
    private var frameTable: Table? = null;

    private let frameForm: Handle;
    private let skinForm: Handle;
    private let forms: Handle;
    private let showForm: Handle;
    private let showForms: Handle;
    private let haloForm: Handle;
    private let haloForms: Handle;
    private let aroundForm: Handle;
    private let aroundForms: Handle;
    private let show: Handle;
    private let halo: Handle;
    private let surroundings: Handle;
    private let back: Handle;

    private let solidPlace: Handle;         // les shaders du moteur
    private let bonesPlace: Handle;
    private let solidColor: Handle;
    private let holesColor: Handle;

    private let smooth: Handle;             // les façons de regarder une image
    private let rough: Handle;
    private let edge: Handle;
    private let circle: Handle;
    private let compare: Handle;

    private let blank: Skin;
    private let dresses: Dress[string] = [];
    private let meshes: Mesh[Model] = [];
    private let skins: Skin[Image] = [];
    private let paints: Paint[int] = [];
    private let shaders: int[Shader] = [];  // le numéro de chacun
    private var ids: int = 0;
    private var frames: int = 0;
    private var sentAt: int = -1;           // les ordres de l'image d'avant sont-ils partis ?
    private var poses: float[] = [];

    constructor(card: Card) {
        let c = card;
        this.card = c;
        shadows = Sheet(c, SHADOW_SIDE, SHADOW_SIDE, DEPTHS, TO_MEASURE | TO_LOOK, 1, 1);
        around = Sheet(c, AROUND_SIDE, AROUND_SIDE / 2, LIGHTS, TO_WRITE | TO_LOOK | TO_COPY, 1, levelsOf(AROUND_SIDE, AROUND_SIDE / 2) - 1);
        settings = Store(c, 56 * 4, FOR_FRAME, Home.Written);
        items = Store(c, 100 * ITEM_SIZE, FOR_CORNERS, Home.Written);
        lamps = Store(c, 16 * 32, FOR_NUMBERS, Home.Written);
        bones = Store(c, 64 * 48, FOR_NUMBERS, Home.Written);

        let ff = c.form([FRAME, LOOK, LOOK, LOOK, NUMBERS, NUMBERS], PLACING | COLORING);
        frameForm = ff;
        let sf = c.form([LOOK, LOOK, LOOK, LOOK], COLORING);
        skinForm = sf;
        let all = c.forms([ff, sf], COLORING, 64);
        forms = all;
        let shown = c.form([LOOK, WRITE, LOOK], COUNTING);
        showForm = shown;
        let s = c.forms([shown], COUNTING, 8);
        showForms = s;
        show = c.computing(c.shader(readBytes(inside("../../shaders/show.comp.spv"))!), s);
        let hf = c.form([LOOK, WRITE], COUNTING);
        haloForm = hf;
        let h = c.forms([hf], COUNTING, 0);
        haloForms = h;
        halo = c.computing(c.shader(readBytes(inside("../../shaders/halo.comp.spv"))!), h);
        let af = c.form([WRITE, LOOK], COUNTING);
        aroundForm = af;
        let a = c.forms([af], COUNTING, 32);
        aroundForms = a;
        surroundings = c.computing(c.shader(readBytes(inside("../../shaders/around.comp.spv"))!), a);
        back = c.drawing(c.shader(readBytes(inside("../../shaders/back.vert.spv"))!), c.shader(readBytes(inside("../../shaders/back.frag.spv"))!), all, Corners.Nowhere, false);

        solidPlace = c.shader(readBytes(inside("../../shaders/solid.vert.spv"))!);
        bonesPlace = c.shader(readBytes(inside("../../shaders/bones.vert.spv"))!);
        solidColor = c.shader(readBytes(inside("../../shaders/solid.frag.spv"))!);
        holesColor = c.shader(readBytes(inside("../../shaders/holes.frag.spv"))!);

        let sm = c.look(true, Edge.Repeats);
        smooth = sm;
        rough = c.look(false, Edge.Repeats);
        edge = c.look(true, Edge.Stops);
        circle = c.look(true, Edge.GoesRound);
        compare = c.shadowLook();
        blank = Skin(c, sm, 1, 1, [0xFFFFFFFF], 0);
    }

    private method(int) nextId() { ids++; return ids; }

    // --- Ce que la carte sait déjà ---

    private method(Paint) paintOf(s: Shader?, isPosed: bool) {
        var number = 0;                     // celui du moteur
        if (s != null) { number = shaders[s] ?? nextId(); shaders[s] = number; }
        let key = number * 2 + (if (isPosed) 1 else 0);
        if (let p = paints[key]) { return p; }
        let place = if (isPosed) bonesPlace else solidPlace;
        let color = if (s == null) solidColor else card.shader(s.code);
        let from = if (isPosed) Corners.Bones else Corners.Model;
        let p = Paint { pipeline: card.drawing(place, color, forms, from, false), shadow: card.drawing(place, null, forms, from, true),
            holes: card.drawing(place, holesColor, forms, from, true), id: nextId() };
        paints[key] = p;
        return p;
    }

    private method(Skin) skinOf(i: Image?) {
        if (i == null) { return blank; }
        if (let s = skins[i]) { s.last = frames; return s; }
        if (max(i.width, i.height) > card.largest) {
            throw EngineError { message: "une image de ${i.width} x ${i.height} est trop grande pour la carte graphique : ${card.largest} au plus" };
        }
        let s = Skin(card, if (i.isSmooth) smooth else rough, i.width, i.height, i.pixels(), nextId());
        s.last = frames;
        skins[i] = s;
        return s;
    }

    private method(Dress) dressOf(images: Image?[]) {
        let all = images.map(i => skinOf(i));
        let key = all.map(x => string(x.id)).join(" ");
        if (let d = dresses[key]) { return d; }
        let d = Dress { table: Table(card, skinForm, all.map(x => Given.Picture(x.sheet, x.look))), skins: all, id: nextId() };
        dresses[key] = d;
        return d;
    }

    private method(Mesh) meshOf(m: Model) {
        let x = meshes[m] ?? Mesh(card, m, nextId());
        meshes[m] = x;
        x.last = frames;
        return x;
    }

    // Oublie ce que la carte sait de cette image, qui a changé.
    method forget(i: Image) {
        if (let s = skins[i]) { dropDresses(s); }
        skins.remove(i);
        aroundNow = "";
    }
    private method dropDresses(s: Skin) { for (let key, d in dresses.copy()) { if (d.skins.any(x => x == s)) { dresses.remove(key); } } }

    // Rend ce qui ne sert plus.
    private method clean() {
        for (let m, x in meshes.copy()) { if (frames - x.last > IDLE) { meshes.remove(m); } }
        for (let i, x in skins.copy()) { if (frames - x.last > IDLE) { dropDresses(x); skins.remove(i); } }
    }

    // --- Dessiner ---

    // Dessine tout cela dans une image de cette taille. Rien n'est fait avant le prochain ordre de la carte.
    method(Sheet) draw(f: Frame, width: int, height: int) {
        let to = easelOf(width, height);
        poses = [];
        let hasGlass = f.items.any(i => i.glassy >= 0 || i.model.parts.any(p => p.glassy >= 0));
        if (hasGlass && to.behind == null) {
            to.behind = Sheet(card, width, height, LIGHTS, TO_LOOK | TO_COPY, 1, min(levelsOf(width, height), 8));
            frameTable = null;
        }

        let solid: Batch[] = [];
        let clear: Batch[] = [];
        sort(f, solid, clear);
        send(f, solid + clear);
        let hasShadows = f.hasShadows && solid.any(b => b.shades);
        let hasBack = f.hasSky || f.panorama != null;
        settings.put(settingsOf(f, hasShadows, width, height), 0);
        let table = frameTable ?? Table(card, frameForm, [Given.Bytes(FRAME, settings), Given.Picture(shadows, compare), Given.Picture(around, circle),
            Given.Picture(to.behind ?? blank.sheet, edge), Given.Bytes(NUMBERS, lamps), Given.Bytes(NUMBERS, bones)]);
        frameTable = table;
        let c = f.background;
        let share = c.alpha() / 255.0;
        let fond = [c.red() / 255.0 * share, c.green() / 255.0 * share, c.blue() / 255.0 * share, share];
        // Rien ne dépasse le blanc dans une scène toute simple : le halo n'a alors rien à faire.
        let hasHalo = hasBack || f.lights.length > 0 || f.items.any(i => i.light > 1 || i.rough >= 0 || i.paint != null || i.model.isRich);
        let paper = dressOf([f.panorama, null, null, null]);
        card.later(o => {
            surround(o, f, paper);
            o.move(shadows, MEASURED);
            if (hasShadows) {
                o.beginShadows(shadows);
                o.give(PAINT, forms, 0, table);
                for (let b in solid) { if (b.shades) { shade(o, b); } }
                o.end();
            }
            o.move(shadows, READY);
            o.move(to.colors, DRAWN);
            o.move(to.drawn, DRAWN);
            o.move(to.depths, MEASURED);
            if (let b = to.behind) { if (b.layout == VK_IMAGE_LAYOUT_UNDEFINED) { o.fill(b, to.drawn); o.move(to.drawn, DRAWN); } }
            o.begin(to.colors, to.drawn, to.depths, fond, false, !hasGlass);
            o.give(PAINT, forms, 0, table);
            if (hasBack) {
                o.use(PAINT, back);
                o.hides(false);
                o.give(PAINT, forms, 1, paper.table);
                o.list(1, items);
                o.tell(forms, COLORING, sixteen([if (f.panorama != null) 2 else 1]));
                o.scatter(3, 1, 0);
            }
            for (let b in solid) { color(o, b); }
            if (hasGlass) {
                // Le verre montre ce qui vient d'être dessiné : il en faut une copie.
                o.end();
                o.fill(to.behind!, to.drawn);
                o.move(to.drawn, DRAWN);
                o.begin(to.colors, to.drawn, to.depths, fond, true, true);
                o.give(PAINT, forms, 0, table);
            }
            for (let b in clear) { color(o, b); }
            o.end();
            finish(o, to, if (hasHalo) max(f.halo, 0) else 0, max(f.exposure, 0));
        });
        sentAt = card.sends;
        if (frames % IDLE == 0) { clean(); }
        return to.shown;
    }

    private method(Easel) easelOf(width: int, height: int) {
        if (sentAt == card.sends) { card.run(o => { }); }        // la carte lit encore ce que l'on va changer
        frames++;
        if (let e = easel) { if (e.width == width && e.height == height) { return e; } }
        easel = null;                       // sa mémoire est rendue avant d'en prendre une autre
        frameTable = null;
        if (max(width, height) > card.largest) { throw EngineError { message: "la carte graphique ne dessine pas une image de ${width} x ${height}" }; }
        let e = Easel(card, showForm, haloForm, edge, width, height);
        easel = e;
        return e;
    }

    // Prépare ce qui entoure la scène, si ce n'est pas déjà fait.
    private method surround(o: Orders, f: Frame, paper: Dress) {
        let c = f.background;
        let kind = if (f.panorama != null) 2 else if (f.hasSky) 1 else 0;
        let sun = f.sun.unit(vec(0, 1, 0));
        let now = "${kind} ${paper.id} ${sun} ${if (kind != 0) "" else string(c)}";
        if (now == aroundNow) { return; }
        aroundNow = now;
        o.move(around, WRITTEN);
        o.use(COUNT, surroundings);
        o.give(COUNT, aroundForms, 0, Table(card, aroundForm, [Given.Blank(around), Given.Picture(paper.skins[0].sheet, circle)]));
        o.tell(aroundForms, COUNTING, [sun.x, sun.y, sun.z, kind, c.red() / 255.0, c.green() / 255.0, c.blue() / 255.0, 0].map(x => float(x)));
        o.compute(around.width, around.height);
        o.reduce(around);
    }

    private method shade(o: Orders, b: Batch) {
        if (b.dress.isCut()) {
            o.use(PAINT, b.paint.holes);
            o.give(PAINT, forms, 1, b.dress.table);
        } else { o.use(PAINT, b.paint.shadow); }
        put(o, b);
    }

    private method color(o: Orders, b: Batch) {
        o.use(PAINT, b.paint.pipeline);
        o.hides(b.hides);
        o.give(PAINT, forms, 1, b.dress.table);
        o.tell(forms, COLORING, b.values);
        put(o, b);
    }

    private method put(o: Orders, b: Batch) {
        o.corners(b.mesh.corners, items, b.mesh.faces);
        if (let x = b.mesh.bones) { o.list(2, x); }
        o.draw(b.first, b.corners, b.firstItem, b.count);
    }

    // Ajoute le halo à ce qui est dessiné, et règle sa lumière.
    private method finish(o: Orders, to: Easel, strength: double, exposure: double) {
        o.move(to.drawn, READY);
        if (strength > 0) {
            o.move(to.halo, WRITTEN);
            o.use(COUNT, halo);
            o.give(COUNT, haloForms, 0, to.haloTable);
            o.compute(to.halo.width, to.halo.height);
            o.reduce(to.halo);
        } else { o.move(to.halo, READY); }
        o.move(to.shown, WRITTEN);
        o.use(COUNT, show);
        o.give(COUNT, showForms, 0, to.table);
        o.tell(showForms, COUNTING, [float(strength), float(exposure)]);
        o.compute(to.width, to.height);
        o.move(to.shown, READY);
    }

    // --- Ce que les shaders lisent ---

    // Les objets, les lampes et les os de cette image. Une réserve trop petite est remplacée.
    private method send(f: Frame, all: Batch[]) {
        var count = 0;
        for (let b in all) { b.firstItem = count; count += b.count; }
        if (count * ITEM_SIZE > items.size) { items = Store(card, count * 2 * ITEM_SIZE, FOR_CORNERS, Home.Written); }
        for (let b in all) { items.put(b.data, b.firstItem * ITEM_SIZE); }

        let lights: float[] = [];
        for (let l in f.lights) {
            let c = lightOf(l.color).times(l.power);
            for (let x in [l.place.x, l.place.y, l.place.z, 1, c.x, c.y, c.z, 0]) { lights.push(float(x)); }
        }
        if (lights.length * 4 > lamps.size) { lamps = Store(card, lights.length * 8, FOR_NUMBERS, Home.Written); frameTable = null; }
        lamps.put(lights, 0);
        if (poses.length * 4 > bones.size) { bones = Store(card, poses.length * 8, FOR_NUMBERS, Home.Written); frameTable = null; }
        bones.put(poses, 0);
    }

    // Les objets pareils ensemble. Ceux que l'on voit à travers viennent à la fin, du plus loin au plus près.
    private method sort(f: Frame, solid: Batch[], clear: Batch[]) {
        let groups: Batch[int] = [];
        let through: Piece[] = [];
        for (let item in f.items) {
            // Un personnage prend la pose qu'on lui a demandée.
            var bone = -1;
            if (let k = item.model.skeleton) { bone = poses.length / 12; k.pose(item.plays, poses); }
            for (let i, part in item.model.parts) {
                let dress = dressOf([item.picture ?? part.picture, part.relief, part.matter, part.lights]);
                let isClear = item.glassy >= 0 || part.glassy >= 0 || item.color.alpha() < 255 || part.color.alpha() < 255 || dress.isClear();
                let p = Piece { item: item, part: part, number: i, dress: dress, bone: bone, isClear: isClear };
                if (isClear) { through.push(p); } else { add(p, groups, solid); }
            }
        }
        let front = f.camera.front();
        through.sortDownBy(p => p.item.pose.place.minus(f.camera.place).dot(front));
        for (let p in through) { add(p, [], clear); }
    }

    private method add(p: Piece, groups: Batch[int], order: Batch[]) {
        let item = p.item;
        let part = p.part;
        let isLit = item.isLit && part.isLit;
        let paint = paintOf(item.paint, p.bone >= 0);
        let mesh = meshOf(item.model);
        let key = mesh.id << 40 | p.dress.id << 20 | paint.id << 8 | min(p.number, 127) << 1 | (if (isLit) 1 else 0);
        var b = groups[key];
        if (b == null || b.first != part.first) {
            // On ne voit pas à travers un verre comme à travers une vitre teintée : il cache, et montre lui-même ce qui est derrière.
            let hides = item.color.alpha() == 255 && part.color.alpha() == 255;
            let one = Batch { mesh: mesh, dress: p.dress, paint: paint, first: part.first, corners: part.count, values: sixteen(item.paint?.values ?? []),
                hides: hides, shades: !p.isClear && isLit };
            groups[key] = one;
            order.push(one);
            b = one;
        }
        write(b!.data, p, isLit);
        b!.count++;
    }

    // Tout ce que corner.glsl attend de cet objet.
    private method write(to: float[], p: Piece, isLit: bool) {
        let i = p.item;
        let part = p.part;
        let m = i.pose;
        let isOwn = i.rough >= 0;           // sa matière à lui, ou celle du modèle
        let glassy = if (i.glassy >= 0) i.glassy else part.glassy;
        let thickness = if (glassy >= 0) max(i.model.thickness(sizeOf(m)), 0.001) else 0.0;
        // Ce que disent ses images : son relief, sa matière, sa lumière, et si elle a des trous.
        let says = (if (part.relief != null) 1 else 0) | (if (part.matter != null && !isOwn) 2 else 0) | (if (part.lights != null) 4 else 0) | (if (p.dress.isCut()) 8 else 0);
        for (let x in [m.right.x, m.up.x, m.back.x, m.place.x, m.right.y, m.up.y, m.back.y, m.place.y, m.right.z, m.up.z, m.back.z, m.place.z,
            i.color.red() * part.color.red() / 65025.0, i.color.green() * part.color.green() / 65025.0, i.color.blue() * part.color.blue() / 65025.0,
            i.color.alpha() * part.color.alpha() / 65025.0, i.tiles, i.tiles, if (isLit) 1 else 0, max(p.bone, 0),
            if (isOwn) i.metallic else part.metallic, if (i.glassy >= 0) i.glassy else if (isOwn) i.rough else part.rough, thickness, i.light,
            part.shine.x, part.shine.y, part.shine.z, says]) { to.push(float(x)); }
    }

    // Les réglages de cette image : voir frame.glsl.
    private method(float[]) settingsOf(f: Frame, hasShadows: bool, width: int, height: int) {
        let e = f.camera.place;
        let front = f.camera.front();
        let right = f.camera.right();
        let top = f.camera.up();
        let zoom = 1 / tan(radians(max(1, min(f.camera.angle, 170)) / 2));
        let wide = zoom * height / width;
        let t: double[] = [
            right.x * wide, right.y * wide, right.z * wide, -right.dot(e) * wide,
            -top.x * zoom, -top.y * zoom, -top.z * zoom, top.dot(e) * zoom,
            0, 0, 0, NEAREST,
            front.x, front.y, front.z, -front.dot(e)];

        let sun = f.sun.unit(vec(0, 1, 0));
        let shade = if (hasShadows) shadowsOf(f, sun) else Shade { };
        t.pushAll(shade.lines);
        let hasBack = f.hasSky || f.panorama != null;
        let mist = if (f.hasSky) horizon(sun) else vec(f.background.red() / 255.0, f.background.green() / 255.0, f.background.blue() / 255.0);
        let sunColor = if (f.hasSky) sunThrough(sun) else vec(1, 1, 1);
        let ambient = max(0, min(f.ambient, 1));
        t.pushAll([e.x, e.y, e.z, f.time, sun.x, sun.y, sun.z, ambient, shade.step, shade.depth, max(f.fog, 0), if (hasBack) 1 else 0,
            mist.x, mist.y, mist.z, f.lights.length, width, height, around.levels, ambient / 0.35, sunColor.x, sunColor.y, sunColor.z, 0]);
        return t.map(x => float(x));
    }

    // Ce que voit la lumière : une boule autour de tout ce qui compte, ou seulement de ce qui est assez près pour que ses ombres restent nettes.
    private static method(Shade) shadowsOf(f: Frame, sun: Vec3) {
        var low = vec(1e30, 1e30, 1e30);
        var high = low.times(-1);
        for (let i in f.items) {
            if (!i.isLit) { continue; }
            let size = sizeOf(i.pose);
            let r = i.model.reach * max(size.x, max(size.y, size.z));
            let p = i.pose.place;
            low = vec(min(low.x, p.x - r), min(low.y, p.y - r), min(low.z, p.z - r));
            high = vec(max(high.x, p.x + r), max(high.y, p.y + r), max(high.z, p.z + r));
        }
        let whole = high.minus(low).length() / 2;
        let center = low.plus(high).times(0.5);
        let isWide = whole > SHADOW_REACH;
        let reach = if (isWide) double(SHADOW_REACH) else whole;
        let middle = if (isWide) f.camera.place.plus(f.camera.front().times(SHADOW_REACH * 0.75)) else center;

        let side = sun.cross(if (abs(sun.y) > 0.99) vec(1, 0, 0) else vec(0, 1, 0)).unit(vec(1, 0, 0)).times(1 / reach);
        let over = side.cross(sun);
        let depth = 2 * (whole + middle.minus(center).length());
        // Par pas entiers : sinon, le bord des ombres tremble quand la caméra bouge.
        let step = 2.0 / SHADOW_SIDE;
        let u = round(side.dot(middle) / step) * step;
        let v = round(over.dot(middle) / step) * step;
        return Shade { step: step * reach, depth: depth, lines: [side.x, side.y, side.z, -u, over.x, over.y, over.z, -v,
            -sun.x / depth, -sun.y / depth, -sun.z / depth, 0.5 + sun.dot(middle) / depth, 0, 0, 0, 1] };
    }
}

private struct Shade { step: double = 0; depth: double = 1; lines: double[] = [0.0; 16]; }

private method(Vec3) sizeOf(p: Pose) { return vec(p.right.length(), p.up.length(), p.back.length()); }

// Les nombres d'un shader ; ceux qui manquent sont à 0.
private method(float[]) sixteen(values: double[]) {
    if (values.length > 16) { throw EngineError { message: "un shader reçoit 16 nombres au plus dans « values », pas ${values.length}" }; }
    return (0..<16).map(i => if (i < values.length) float(values[i]) else float(0));
}
