// Dessiner une image avec la carte graphique : ses ombres, ses objets, ce que l'on voit à travers, puis ce qui éblouit.
import asset.model;
import core;
import maths.space;
import native.vulkan;
import render.frame;
import render.puffs;
import render.sight;
import render.sky;
import render.vulkan.device;
import render.vulkan.lighting;
import render.vulkan.memory;
import render.vulkan.orders;
import render.vulkan.pipelines;
import render.vulkan.things;

private let NEAREST = 0.02;                 // rien n'est dessiné plus près de la caméra
private let AROUND_SIDE = 512;              // la taille de ce qui entoure la scène, deux fois moins haute
private let SIMPLE = 16;                    // un objet dont le rayon fait moins de pixels se contente de sa version simple,
private let SIMPLEST = 5;                   // ou de la plus simple
private let CLOUD_SIZE = 128;               // ce que dit un nuage de particules, en octets : voir specks.glsl
private let IDLE = 600;                     // un modèle ou une image qui ne sert plus quitte la carte après autant de dessins

private let PLACING = VK_SHADER_STAGE_VERTEX_BIT;           // les étapes d'un shader : placer les coins, colorier, calculer
private let COLORING = VK_SHADER_STAGE_FRAGMENT_BIT;
private let COUNTING = VK_SHADER_STAGE_COMPUTE_BIT;

// Un objet se voit de près, ou petit, ou tout petit ; ou ne se voit pas, mais son ombre peut-être.
private enum Seen { Near, Small, Tiny, Hidden }

// Là où la carte dessine. Il en faut une autre quand la taille change.
private class Easel {
    let width: int;
    let height: int;
    let colors: Sheet;                      // en plusieurs points par pixel ; avec un seul, c'est la même que `drawn`
    let depths: Sheet;
    let drawn: Sheet;                       // puis leur moyenne
    let halo: Sheet;                        // ce qui y éblouit
    let shown: Sheet;                       // l'image finie,
    var smoothed: Sheet? = null;            // et la même, aux bords adoucis par FXAA
    var smoothedTable: Table? = null;
    let table: Table;
    let haloTable: Table;
    var behind: Sheet? = null;              // ce que l'on voit à travers un verre
    let specks: Table[int] = [];            // pour les particules : ces distances, et l'image que portent celles-là

    constructor(card: Card, form: Handle, haloForm: Handle, look: Handle, width: int, height: int, samples: int) {
        this.width = width;
        this.height = height;
        let d = Sheet(card, width, height, LIGHTS, TO_DRAW | TO_LOOK | TO_COPY, 1, 1);
        drawn = d;
        colors = if (samples == 1) d else Sheet(card, width, height, LIGHTS, TO_DRAW, samples, 1);
        depths = Sheet(card, width, height, DEPTHS, TO_MEASURE | TO_LOOK, samples, 1);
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
    let samples: int;                       // en combien de points il calcule chaque pixel
    private let card: Card;
    private var easel: Easel? = null;
    private let lighting: Lighting;
    private let around: Sheet;              // ce qui entoure la scène
    private var aroundNow: string = "";
    private let settings: Store;
    private var items: Store;
    private var bones: Store;
    private var frameTable: Table? = null;
    private var births: Store;              // les particules,
    private var clouds: Store;              // et leurs nuages
    private var smoke: Image? = null;       // des bouffées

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
    private let fxaa: Handle;
    private let surroundings: Handle;
    private let back: Handle;
    private let speckForm: Handle;
    private let speckForms: Handle;
    private let specks: Handle;

    private let solidPlace: Handle;         // les shaders du moteur
    private let bonesPlace: Handle;
    private let solidColor: Handle;
    private let holesColor: Handle;

    private let smooth: Handle;             // les façons de regarder une image
    private let rough: Handle;
    private let edge: Handle;
    private let circle: Handle;

    private let blank: Skin;
    private let dresses: Dress[int] = [];
    private let bare: Dress;                // sans aucune image, comme presque tous
    private let meshes: Mesh[ModelData] = [];
    private var lastModel: ModelData? = null; // le dernier demandé, et ce que la carte en sait : souvent le même que le suivant
    private var lastMesh: Mesh? = null;
    private let skins: Skin[Image] = [];
    private let paints: Paint[int] = [];
    private let shaders: int[Shader] = [];  // le numéro de chacun
    private var ids: int = 0;
    private var frames: int = 0;
    private var sentAt: int = -1;           // les ordres de l'image d'avant sont-ils partis ?
    private var poses: float[] = [];

    // `samples` : en combien de points calculer chaque pixel, de 1 à 8 ; moins si la carte ne sait pas.
    constructor(card: Card, samples: int) {
        let c = card;
        this.card = c;
        let n = c.samples(samples);
        this.samples = n;
        around = Sheet(c, AROUND_SIDE, AROUND_SIDE / 2, LIGHTS, TO_WRITE | TO_LOOK | TO_COPY, 1, levelsOf(AROUND_SIDE, AROUND_SIDE / 2) - 1);
        settings = Store(c, 72 * 4, VK_BUFFER_USAGE_UNIFORM_BUFFER_BIT, Home.Written);
        items = Store(c, 100 * ITEM_SIZE, FOR_CORNERS, Home.Written);
        bones = Store(c, 64 * 48, VK_BUFFER_USAGE_STORAGE_BUFFER_BIT, Home.Written);
        births = Store(c, 1000 * BIRTH * 4, FOR_CORNERS, Home.Written);
        clouds = Store(c, 16 * CLOUD_SIZE, VK_BUFFER_USAGE_STORAGE_BUFFER_BIT, Home.Written);

        let ff = c.form([FRAME, LOOK, LOOK, LOOK, NUMBERS, NUMBERS, NUMBERS, LOOK, NUMBERS], PLACING | COLORING | COUNTING);
        frameForm = ff;
        let sf = c.form([LOOK, LOOK, LOOK, LOOK], COLORING);
        skinForm = sf;
        // Un shader reçoit 16 nombres pour sa couleur, et 16 autres pour les ombres : ce que voit la lumière.
        let all = c.forms([ff, sf], [VkPushConstantRange { stageFlags: COLORING, size: 64 }, VkPushConstantRange { stageFlags: PLACING, offset: 64, size: 64 }]);
        forms = all;
        lighting = Lighting(c, all);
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
        fxaa = c.computing(c.shader(readBytes(inside("../../shaders/fxaa.comp.spv"))!), h);
        let af = c.form([WRITE, LOOK], COUNTING);
        aroundForm = af;
        let a = c.forms([af], COUNTING, 32);
        aroundForms = a;
        surroundings = c.computing(c.shader(readBytes(inside("../../shaders/around.comp.spv"))!), a);
        back = c.drawing(c.shader(readBytes(inside("../../shaders/back.vert.spv"))!), c.shader(readBytes(inside("../../shaders/back.frag.spv"))!), all, Corners.Nowhere, false, n);
        let pf = c.form([LOOK, LOOK, NUMBERS], PLACING | COLORING);
        speckForm = pf;
        let p = c.forms([ff, pf], PLACING, 4);
        speckForms = p;
        specks = c.specks(c.shader(readBytes(inside("../../shaders/specks.vert.spv"))!), c.shader((if (n == 1) readBytes(inside("../../shaders/specks.alone.frag.spv")) else readBytes(inside("../../shaders/specks.frag.spv")))!), p, BIRTH * 4, n);

        solidPlace = c.shader(readBytes(inside("../../shaders/solid.vert.spv"))!);
        bonesPlace = c.shader(readBytes(inside("../../shaders/bones.vert.spv"))!);
        solidColor = c.shader(readBytes(inside("../../shaders/solid.frag.spv"))!);
        holesColor = c.shader(readBytes(inside("../../shaders/holes.frag.spv"))!);

        let sm = c.look(true, Edge.Repeats);
        smooth = sm;
        rough = c.look(false, Edge.Repeats);
        edge = c.look(true, Edge.Stops);
        circle = c.look(true, Edge.GoesRound);
        let b = Skin(c, sm, 1, 1, [0xFFFFFFFF], 0);
        blank = b;
        bare = Dress { table: Table(c, sf, [0; 4].map(i => Given.Picture(b.sheet, b.look))), skins: [b, b, b, b], id: 0 };
    }

    private method(int) nextId() { ids++; return ids; }

    // --- Ce que la carte sait déjà ---

    private method(Paint) paintOf(s: Shader?, isPosed: bool) {
        var number = 0;                     // celui du moteur
        if (s != null) { number = shaders[s] ?? shaders.length + 1; shaders[s] = number; }
        let key = number * 2 + (if (isPosed) 1 else 0);
        if (let p = paints[key]) { return p; }
        let place = if (isPosed) bonesPlace else solidPlace;
        let color = if (s == null) solidColor else card.shader(s.code);
        let from = if (isPosed) Corners.Bones else Corners.Model;
        let p = Paint { pipeline: card.drawing(place, color, forms, from, false, samples), shadow: card.drawing(place, null, forms, from, true, 1),
            holes: card.drawing(place, holesColor, forms, from, true, 1), id: paints.length };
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

    private method(Dress) dressOf(color: Image?, relief: Image?, matter: Image?, lights: Image?) {
        if (color == null && relief == null && matter == null && lights == null) { return bare; }
        let a = skinOf(color); let b = skinOf(relief); let c = skinOf(matter); let d = skinOf(lights);
        var key = wrap(((a.id * 1000003 + b.id) * 1000003 + c.id) * 1000003 + d.id);
        while (true) {
            let k = dresses[key] ?? break;
            if (k.skins[0] == a && k.skins[1] == b && k.skins[2] == c && k.skins[3] == d) { return k; }
            key = wrap(key + 1);
        }
        let all = [a, b, c, d];
        let k = Dress { table: Table(card, skinForm, all.map(x => Given.Picture(x.sheet, x.look))), skins: all, id: nextId() };
        dresses[key] = k;
        return k;
    }

    private method(Mesh) meshOf(m: ModelData) {
        if (lastModel == m) { if (let x = lastMesh) { return x; } }
        let x = meshes[m] ?? {
            let made = Mesh(card, m, nextId());
            meshes[m] = made;
            give made;
        };
        x.last = frames;
        lastModel = m;
        lastMesh = x;
        return x;
    }

    // Oublie ce que la carte sait de cette image, qui a changé.
    method forget(i: Image) {
        if (let s = skins[i]) { dropDresses(s); }
        skins.remove(i);
        easel?.specks.clear();
        aroundNow = "";
    }
    private method dropDresses(s: Skin) { for (let key, d in dresses.copy()) { if (d.skins.any(x => x == s)) { dresses.remove(key); } } }

    // Rend ce qui ne sert plus.
    private method clean() {
        lastModel = null;
        lastMesh = null;
        for (let m, x in meshes.copy()) { if (frames - x.last > IDLE) { meshes.remove(m); } }
        for (let i, x in skins.copy()) { if (frames - x.last > IDLE) { dropDresses(x); skins.remove(i); } }
        easel?.specks.clear();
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

        let sight = sightOf(f.camera, width, height);
        let solid: Batch[] = [];
        let clear: Batch[] = [];
        sort(f, sight, height, solid, clear);
        send(solid + clear);
        let flying = f.clouds.filter(c => c.count() > 0);
        let puffs = sent(flying, to);
        lighting.prepare(f, sight, solid, width, height);
        if (lighting.isNew) { frameTable = null; lighting.isNew = false; }
        let hasBack = f.hasSky || f.panorama != null;
        settings.put(settingsOf(f, width, height), 0);
        let table = frameTable ?? Table(card, frameForm, [Given.Bytes(FRAME, settings), lighting.sunGiven(), Given.Picture(around, circle),
            Given.Picture(to.behind ?? blank.sheet, edge), lighting.lampsGiven(), Given.Bytes(NUMBERS, bones)] + lighting.lastGiven());
        frameTable = table;
        let c = f.background;
        let share = c.alpha() / 255.0;
        let fond = [c.red() / 255.0 * share, c.green() / 255.0 * share, c.blue() / 255.0 * share, share];
        // Rien ne dépasse le blanc dans une scène toute simple : le halo n'a alors rien à faire.
        let hasHalo = hasBack || f.lights.length > 0 || f.items.any(i => i.light > 1 || i.rough >= 0 || i.paint != null || i.model.isRich) || flying.any(c => c.emission > 0);
        let paper = dressOf(f.panorama, null, null, null);
        if (f.isSmoothed && to.smoothed == null) {
            let s = Sheet(card, width, height, LIGHTS, TO_WRITE | TO_LOOK, 1, 1);
            to.smoothed = s;
            to.smoothedTable = Table(card, haloForm, [Given.Picture(to.shown, edge), Given.Blank(s)]);
        }
        card.later(o => {
            surround(o, f, paper);
            lighting.draw(o, forms, table, solid);
            o.move(to.colors, DRAWN);
            o.move(to.drawn, DRAWN);
            o.move(to.depths, MEASURED);
            if (let b = to.behind) { if (b.layout == VK_IMAGE_LAYOUT_UNDEFINED) { o.fill(b, to.drawn); o.move(to.drawn, DRAWN); } }
            o.begin(to.colors, to.drawn, to.depths, fond, false, !hasGlass && flying.length == 0);
            o.give(PAINT, forms, 0, table);
            if (hasBack) {
                o.use(PAINT, back);
                o.hides(false);
                o.give(PAINT, forms, 1, paper.table);
                o.list(1, items);
                o.tell(forms, COLORING, 0, sixteen([if (f.panorama != null) 2 else 1]));
                o.scatter(3, 1, 0);
            }
            for (let b in solid) { b.color(o, forms); }
            // Les particules, avant ce qui est transparent : on voit ainsi la fumée à travers une vitre.
            if (flying.length > 0) {
                o.end();
                o.move(to.colors, DRAWN);
                o.move(to.drawn, DRAWN);
                o.move(to.depths, KNOWN);
                o.beginSpecks(to.colors, to.drawn, to.depths, clear.length == 0);
                o.use(PAINT, specks);
                o.give(PAINT, speckForms, 0, table);
                o.list(0, births);
                var from = 0;
                for (let i, c in flying) {
                    o.give(PAINT, speckForms, 1, puffs[i]);
                    o.tell(speckForms, PLACING, 0, [float(i)]);
                    o.scatter(4, c.count(), from + c.gone);
                    from += c.births.length / BIRTH;
                }
            }
            if (hasGlass || flying.length > 0 && clear.length > 0) {
                o.end();
                // Le verre montre ce qui vient d'être dessiné : il en faut une copie.
                if (hasGlass) { o.fill(to.behind!, to.drawn); }
                o.move(to.colors, DRAWN);
                o.move(to.drawn, DRAWN);
                o.move(to.depths, MEASURED);
                o.begin(to.colors, to.drawn, to.depths, fond, true, true);
                o.give(PAINT, forms, 0, table);
            }
            for (let b in clear) { b.color(o, forms); }
            o.end();
            finish(o, to, if (hasHalo) max(f.halo, 0) else 0, max(f.exposure, 0));
            if (f.isSmoothed) {
                let s = to.smoothed!;
                o.move(s, WRITTEN);
                o.use(COUNT, fxaa);
                o.give(COUNT, haloForms, 0, to.smoothedTable!);
                o.compute(width, height);
                o.move(s, READY);
            }
        });
        sentAt = card.sends;
        if (frames % IDLE == 0) { clean(); }
        return if (f.isSmoothed) to.smoothed! else to.shown;
    }

    private method(Easel) easelOf(width: int, height: int) {
        if (sentAt == card.sends) { card.run(o => { }); }        // la carte lit encore ce que l'on va changer
        frames++;
        if (let e = easel) { if (e.width == width && e.height == height) { return e; } }
        easel = null;                       // sa mémoire est rendue avant d'en prendre une autre
        frameTable = null;
        if (max(width, height) > card.largest) { throw EngineError { message: "la carte graphique ne dessine pas une image de ${width} x ${height}" }; }
        let e = Easel(card, showForm, haloForm, edge, width, height, samples);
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
        o.tell(aroundForms, COUNTING, 0, [sun.x, sun.y, sun.z, kind, c.red() / 255.0, c.green() / 255.0, c.blue() / 255.0, 0].map(x => float(x)));
        o.compute(around.width, around.height);
        o.reduce(around);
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
        o.tell(showForms, COUNTING, 0, [float(strength), float(exposure)]);
        o.compute(to.width, to.height);
        o.move(to.shown, READY);
    }

    // --- Ce que les shaders lisent ---

    // Les objets et les os de cette image. Une réserve trop petite est remplacée.
    private method send(all: Batch[]) {
        var count = 0;
        for (let b in all) { b.firstItem = count; count += b.count; }
        if (count * ITEM_SIZE > items.size) { items = Store(card, count * 2 * ITEM_SIZE, FOR_CORNERS, Home.Written); }
        for (let b in all) { items.put(b.data, b.firstItem * ITEM_SIZE); b.items = items; }
        if (poses.length * 4 > bones.size) { bones = Store(card, poses.length * 8, VK_BUFFER_USAGE_STORAGE_BUFFER_BIT, Home.Written); frameTable = null; }
        bones.put(poses, 0);
    }

    // Les particules de cette image, et ce que dit chaque nuage : voir specks.glsl. Rend la table de chacun.
    private method(Table[]) sent(all: Cloud[], to: Easel) {
        if (all.length == 0) { return []; }
        let size = all.map(c => c.births.length).sum() * 4;
        if (size > births.size) { births = Store(card, size * 2, FOR_CORNERS, Home.Written); }
        if (all.length * CLOUD_SIZE > clouds.size) { clouds = Store(card, all.length * 2 * CLOUD_SIZE, VK_BUFFER_USAGE_STORAGE_BUFFER_BIT, Home.Written); to.specks.clear(); }
        var at = 0;
        let said: float[] = [];
        for (let c in all) {
            births.put(c.births, at);
            at += c.births.length * 4;
            let p = c.pose ?? Pose { };
            four(said, p.right.x, p.up.x, p.back.x, p.place.x);
            four(said, p.right.y, p.up.y, p.back.y, p.place.y);
            four(said, p.right.z, p.up.z, p.back.z, p.place.z);
            four(said, c.pull.x, c.pull.y, c.pull.z, max(c.drag, 0));
            for (let x in [c.start, c.end]) { four(said, x.red() / 255.0, x.green() / 255.0, x.blue() / 255.0, x.alpha() / 255.0); }
            let form = if (c.picture != null) 4 else match (c.form) { Soft => 0; Smoke => 1; Spark => 2; Square => 3; };
            four(said, c.now, max(c.size, 0), max(c.endSize, 0), form);
            four(said, max(c.emission, 0), max(c.turbulence, 0), radians(c.spin), max(0, min(c.randomness, 1)));
        }
        clouds.put(said, 0);
        return all.map(c => {
            if (c.picture == null && c.form == Speck.Smoke && smoke == null) { smoke = puffs(); }
            let s = skinOf(c.picture ?? (if (c.form == Speck.Smoke) smoke else null));
            let t = to.specks[s.id] ?? Table(card, speckForm, [Given.Picture(s.sheet, s.look), Given.Depths(to.depths, rough), Given.Bytes(NUMBERS, clouds)]);
            to.specks[s.id] = t;
            return t;
        });
    }

    // Les objets pareils ensemble, d'abord ceux que l'on voit. Des autres, il ne reste que l'ombre. Ceux que l'on voit à travers viennent à la fin, du plus loin
    // au plus près.
    private method sort(f: Frame, sight: Sight, height: int, solid: Batch[], clear: Batch[]) {
        let groups: Batch[int] = [];
        let through: Piece[] = [];
        let small: Item[] = [];
        let tiny: Item[] = [];
        let hidden: Item[] = [];
        let front = f.camera.front();
        let pixel = halfOf(f.camera) * 2 / height;                  // sa taille, à un mètre
        for (let item in f.items) {
            item.reach = ballOf(item);
            if (!sight.sees(item.pose.place, item.reach)) { hidden.push(item); }
            else {
                let size = item.reach / pixel;
                let far = item.pose.place.minus(f.camera.position).dot(front);
                if (size >= SIMPLE * far) { sort(item, Seen.Near, groups, solid, through); } else if (size >= SIMPLEST * far) { small.push(item); } else { tiny.push(item); }
            }
        }
        for (let item in small) { sort(item, Seen.Small, groups, solid, through); }
        for (let item in tiny) { sort(item, Seen.Tiny, groups, solid, through); }
        if (f.hasShadows) { for (let item in hidden) { if (item.isLit && item.glassy < 0) { sort(item, Seen.Hidden, groups, solid, through); } } }
        through.sortDownBy(p => p.item.pose.place.minus(f.camera.position).dot(front));
        for (let p in through) { add(p.item, p.part, p.number, p.dress, p.bone, true, Seen.Near, [], clear); }
    }
    private method sort(item: Item, seen: Seen, groups: Batch[int], solid: Batch[], through: Piece[]) {
        // Un personnage prend la pose qu'on lui a demandée.
        var bone = -1;
        if (let k = item.model.skeleton) { bone = poses.length / 12; k.pose(item.plays, poses); }
        for (let i, part in item.model.parts) {
            let dress = dressOf(item.picture ?? part.picture, part.relief, part.matter, part.lights);
            let isClear = item.glassy >= 0 || part.glassy >= 0 || item.color.alpha() < 255 || part.color.alpha() < 255 || dress.isClear();
            if (!isClear) { add(item, part, i, dress, bone, false, seen, groups, solid); }
            else if (seen != Seen.Hidden) { through.push(Piece { item: item, part: part, number: i, dress: dress, bone: bone }); }
        }
    }

    // Le rayon d'une boule autour de sa place, qui le contient, même s'il est penché par celui qui le porte.
    private static method(double) ballOf(i: Item) {
        let m = i.pose;
        let a = abs(m.right.dot(m.up));
        let b = abs(m.up.dot(m.back));
        let c = abs(m.back.dot(m.right));
        return i.model.reach * sqrt(max(m.right.dot(m.right) + a + c, max(m.up.dot(m.up) + a + b, m.back.dot(m.back) + b + c)));
    }

    // `number` : le rang de cette partie dans son modèle.
    private method add(item: Item, part: Part, number: int, dress: Dress, bone: int, isClear: bool, seen: Seen, groups: Batch[int], order: Batch[]) {
        let isLit = item.isLit && part.isLit;
        let paint = paintOf(item.paint, bone >= 0);
        let mesh = meshOf(item.model);
        let key = (if (item.hasShadow) 0 else 1 << 62) | mesh.id << 40 | dress.id << 20 | paint.id << 8 | min(number, 127) << 1 | (if (isLit) 1 else 0);
        var b = groups[key];
        if (b == null || b.firsts[0] != part.first) {
            // On ne voit pas à travers un verre comme à travers une vitre teintée : il cache, et montre lui-même ce qui est derrière.
            let hides = item.color.alpha() == 255 && part.color.alpha() == 255;
            // Sans version plus simple, la précédente sert encore.
            let firsts = [part.first];
            let corners = [part.count];
            for (let k, s in mesh.less) {
                let n = s.counts[number];
                firsts.push(if (n > 0) mesh.starts[k] + s.firsts[number] else firsts.last());
                corners.push(if (n > 0) n else corners.last());
            }
            let one = Batch { mesh: mesh, dress: dress, paint: paint, firsts: firsts, corners: corners, values: sixteen(item.paint?.values ?? []),
                hides: hides, shades: !isClear && isLit && item.hasShadow };
            groups[key] = one;
            order.push(one);
            b = one;
        }
        write(b.data, item, part, dress, bone, isLit);
        let at = item.pose.place;
        b.balls.push(at.x);
        b.balls.push(at.y);
        b.balls.push(at.z);
        b.balls.push(item.reach);
        b.count++;
        match (seen) { Near => b.seen[0]++; Small => b.seen[1]++; Tiny => b.seen[2]++; Hidden => { } }
    }

    // Tout ce que corner.glsl attend de cet objet.
    private method write(to: float[], i: Item, part: Part, dress: Dress, bone: int, isLit: bool) {
        let m = i.pose;
        let isOwn = i.rough >= 0;           // sa matière à lui, ou celle du modèle
        let glassy = if (i.glassy >= 0) i.glassy else part.glassy;
        let thickness = if (glassy >= 0) max(i.model.thickness(sizeOf(m)), 0.001) else 0.0;
        // Ce que disent ses images : son relief, sa matière, sa lumière, et si elle a des trous.
        let says = (if (part.relief != null) 1 else 0) | (if (part.matter != null && !isOwn) 2 else 0) | (if (part.lights != null) 4 else 0) | (if (dress.isCut()) 8 else 0);
        four(to, m.right.x, m.up.x, m.back.x, m.place.x);
        four(to, m.right.y, m.up.y, m.back.y, m.place.y);
        four(to, m.right.z, m.up.z, m.back.z, m.place.z);
        four(to, i.color.red() * part.color.red() / 65025.0, i.color.green() * part.color.green() / 65025.0, i.color.blue() * part.color.blue() / 65025.0,
            i.color.alpha() * part.color.alpha() / 65025.0);
        four(to, i.tiles, i.tiles, if (isLit) 1 else 0, max(bone, 0));
        four(to, if (isOwn) i.metallic else part.metallic, if (i.glassy >= 0) i.glassy else if (isOwn) i.rough else part.rough, thickness, i.light);
        four(to, part.shine.x, part.shine.y, part.shine.z, says);
    }

    // Les réglages de cette image : voir frame.glsl.
    private method(float[]) settingsOf(f: Frame, width: int, height: int) {
        let e = f.camera.position;
        let front = f.camera.front();
        let right = f.camera.right();
        let top = f.camera.up();
        let zoom = 1 / halfOf(f.camera);
        let wide = zoom * height / width;
        let t: double[] = [
            right.x * wide, right.y * wide, right.z * wide, -right.dot(e) * wide,
            -top.x * zoom, -top.y * zoom, -top.z * zoom, top.dot(e) * zoom,
            0, 0, 0, NEAREST,
            front.x, front.y, front.z, -front.dot(e)];

        let sun = f.sun.unit(vec(0, 1, 0));
        let light = lighting.settings();
        t.pushAll(light.slice(0, 32));
        let hasBack = f.hasSky || f.panorama != null;
        let mist = if (f.hasSky) horizon(sun) else vec(f.background.red() / 255.0, f.background.green() / 255.0, f.background.blue() / 255.0);
        let sunColor = if (f.hasSky) sunThrough(sun) else vec(1, 1, 1);
        let ambient = max(0, min(f.ambient, 1));
        t.pushAll([e.x, e.y, e.z, f.time, sun.x, sun.y, sun.z, ambient, light[32], light[33], max(f.fog, 0), if (hasBack) 1 else 0,
            mist.x, mist.y, mist.z, lighting.lampCount(), width, height, around.levels, ambient / 0.35, sunColor.x, sunColor.y, sunColor.z, 0]);
        return t.map(x => float(x));
    }
}

private method four(to: float[], a: double, b: double, c: double, d: double) {
    to.push(float(a));
    to.push(float(b));
    to.push(float(c));
    to.push(float(d));
}

private method(Vec3) sizeOf(p: Pose) { return vec(p.right.length(), p.up.length(), p.back.length()); }

// Les nombres d'un shader ; ceux qui manquent sont à 0.
private method(float[]) sixteen(values: double[]) {
    if (values.length > 16) { throw EngineError { message: "un shader reçoit 16 nombres au plus dans « values », pas ${values.length}" }; }
    return (0..<16).map(i => if (i < values.length) float(values[i]) else float(0));
}
