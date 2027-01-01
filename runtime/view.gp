// Montrer un monde : ses formes, ses modèles, ses lampes et son ciel, vus par une caméra.
import asset.files;
import asset.model;
import asset.shapes;
import core;
import maths.space;
import particles;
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
    private let cube: ModelData = cubeModel();
    private let ball: ModelData = ballModel();
    private let tube: ModelData = tubeModel();
    private let horn: ModelData = hornModel();
    private let sheet: ModelData = sheetModel();
    private var before: Item[] = [];        // ce que montrait l'image d'avant

    constructor(front: Front) {
        this.front = front;
        painter = Painter(front.card);
    }

    // Dessine ce que voit cette caméra, dans ce cadre de la fenêtre, en vrais pixels.
    method draw(world: World, camera: Viewpoint, x: double, y: double, width: double, height: double) {
        if (width < 1 || height < 1) { return; }
        let sky = world.sky;
        let f = Frame { camera: camera, time: clock() - start, hasSky: sky.isReal, background: sky.color, sun: sky.sun(), hasShadows: sky.hasShadows,
            ambient: sky.ambient, fog: sky.fog, halo: sky.halo, exposure: sky.exposure, spare: before };
        before = f.items;
        for (let s in world.group<Shape>()) { if (s.isPlaying()) { add(f, s.entity(), s); } }
        for (let m in world.group<Model>()) { if (m.isPlaying()) { add(f, m.entity(), m); } }
        for (let l in world.group<Light>()) {
            if (!l.isPlaying()) { continue; }
            f.lights.push(FrameLight { place: l.entity().worldPosition(), power: l.intensity, color: l.color, reach: l.range, way: l.way(), beam: l.spotAngle, hasShadows: l.hasShadows });
        }
        // Les plus lointaines d'abord.
        let flying = world.group<ParticleSystem>().filter(p => p.isPlaying());
        flying.sortDownBy(p => p.entity().worldPosition().minus(camera.position).dot(camera.front()));
        for (let p in flying) { f.clouds.push(p.shape(files)); }
        if (isEditing) {
            let size = 300;
            let i = f.add(sheet, posed(vec(camera.position.x, 0.002, camera.position.z), Vec3 { }, vec(size, 1, size)), rgb(255, 255, 255, 254));
            i.glow(1);
            i.paint = floor;
        }
        front.sheet(painter.draw(f, round(width), round(height)), x, y);
    }

    private method add(f: Frame, e: Entity, shape: Shape) {
        let i = f.add(match (shape.form) { Box => cube; Sphere => ball; Cylinder => tube; Cone => horn; Plane => sheet; }, e.pose(), shape.color);
        match (shape.material) {
            Plain => { }
            Polished => i.polish(shape.roughness);
            Metal => i.metal(shape.roughness);
            Glass => i.glass(shape.roughness);
            Light => i.glow(shape.emission);
        }
        if (shape.texture != "") { i.picture = files.image(shape.texture); }
        i.tiles = shape.tiling;
        if (shape.hasGrid) { i.paint = grid; }
    }

    private method add(f: Frame, e: Entity, figure: Model) {
        if (figure.file == "") { return; }
        let m = files.model(figure.file) ?? return;
        let i = f.add(m, e.pose(), Color.White);
        if (m.animations().contains(figure.animation)) { i.play(figure.animation, figure.moment()); }
    }
}
