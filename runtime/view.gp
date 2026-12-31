// Montrer un monde : ses formes, ses modèles, ses lampes et son ciel, vus par une caméra.
import asset.files;
import asset.model;
import asset.shapes;
import core;
import maths.space;
import render.frame;
import render.front;
import render.vulkan.painter;
import scene;

class View {
    let files: Files = Files { };
    var isEditing: bool = false;            // avec le sol quadrillé de l'éditeur
    private let front: Front;
    private let painter: Painter;
    private let start: double = clock();
    private let grid: Shader = Shader { code: readBytes(inside("../shaders/grid.frag.spv"))! };
    private let floor: Shader = Shader { code: readBytes(inside("../shaders/floor.frag.spv"))! };
    private let cube: Model = cubeModel();
    private let ball: Model = ballModel();
    private let tube: Model = tubeModel();
    private let horn: Model = hornModel();
    private let sheet: Model = sheetModel();
    private var before: Item[] = [];        // ce que montrait l'image d'avant

    constructor(front: Front) {
        this.front = front;
        painter = Painter(front.card);
    }

    // Dessine ce que voit cette caméra, dans ce cadre de la fenêtre, en vrais pixels.
    method draw(world: World, camera: Camera, x: double, y: double, width: double, height: double) {
        if (width < 1 || height < 1) { return; }
        let sky = world.sky;
        let f = Frame { camera: camera, time: clock() - start, hasSky: sky.isReal, background: sky.color, sun: sky.sun(), hasShadows: sky.hasShadows,
            ambient: sky.ambient, fog: sky.fog, halo: sky.halo, exposure: sky.exposure, spare: before };
        before = f.items;
        for (let s in world.group<Shape>()) { if (s.isPlaying()) { add(f, s.entity(), s); } }
        for (let m in world.group<Figure>()) { if (m.isPlaying()) { add(f, m.entity(), m); } }
        for (let l in world.group<Lamp>()) {
            if (!l.isPlaying()) { continue; }
            f.lights.push(Light { place: l.entity().worldPlace(), power: l.power, color: l.color, reach: l.reach, way: l.way(), beam: l.beam, hasShadows: l.hasShadows });
        }
        if (isEditing) {
            let size = 300;
            let i = f.add(sheet, posed(vec(camera.place.x, 0.002, camera.place.z), Vec3 { }, vec(size, 1, size)), rgb(255, 255, 255, 254));
            i.glow(1);
            i.paint = floor;
        }
        front.sheet(painter.draw(f, round(width), round(height)), x, y);
    }

    private method add(f: Frame, e: Entity, shape: Shape) {
        let i = f.add(match (shape.form) { Box => cube; Ball => ball; Tube => tube; Cone => horn; Plane => sheet; }, e.pose(), shape.color);
        match (shape.matter) {
            Plain => { }
            Polished => i.polish(shape.rough);
            Metal => i.metal(shape.rough);
            Glass => i.glass(shape.rough);
            Light => i.glow(shape.power);
        }
        if (shape.picture != "") { i.picture = files.image(shape.picture); }
        i.tiles = shape.tiles;
        if (shape.hasGrid) { i.paint = grid; }
    }

    private method add(f: Frame, e: Entity, figure: Figure) {
        if (figure.file == "") { return; }
        let m = files.model(figure.file) ?? return;
        let i = f.add(m, e.pose(), Color.White);
        if (m.animations().contains(figure.motion)) { i.play(figure.motion, figure.moment()); }
    }
}
