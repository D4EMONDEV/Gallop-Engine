// Montrer un monde : ses formes, ses modèles, ses lampes et son ciel, dessinés par le paquet scene dans une fenêtre directe.
import engine;
import panels.screen;
import scene;
import scene.front;

class View {
    let scene: Scene = Scene();
    var isEditing: bool = false;            // avec le sol quadrillé de l'éditeur
    var folder: string = "";                // celui du projet, d'où partent les chemins des images et des modèles
    let problems: string[] = [];            // ce qui n'a pas pu se lire
    private let grid: Shader = shaderOf(readBytes(inside("shaders/grid.frag.spv"))!);
    private let floor: Shader = shaderOf(readBytes(inside("shaders/floor.frag.spv"))!);
    private let images: Kept<Image>[string] = [];
    private let models: Kept<Model>[string] = [];

    // Dessine ce que voit cette caméra, dans ce cadre de la fenêtre, en vrais pixels.
    method draw(world: World, camera: Camera, front: Front, x: double, y: double, width: double, height: double) {
        let s = scene;
        let e = camera.place;
        let to = e.plus(camera.front().times(10));
        s.camera(e.x, e.y, e.z, to.x, to.y, to.z);
        s.viewAngle = camera.angle;
        let sky = world.sky;
        let sun = sky.sun();
        s.light(sun.x, sun.y, sun.z);
        s.hasSky = sky.isReal;
        s.background = sky.color;
        s.hasShadows = sky.hasShadows;
        s.ambient = sky.ambient;
        s.fog = sky.fog;
        s.halo = sky.halo;
        s.exposure = sky.exposure;
        for (let e in world.all()) {
            if (e.isGone) { continue; }
            for (let p in e.all()) {
                if (!p.isActive) { continue; }
                match (p) {
                    Shape(shape) => add(e, shape);
                    Figure(f) => add(e, f);
                    engine.Lamp(l) => { let at = e.worldPlace(); s.lamp(at.x, at.y, at.z, l.power, l.color); }
                    else => { }
                }
            }
        }
        if (isEditing) { s.plane(e.x, 0.002, e.z, 300, 300, rgb(255, 255, 255, 254)).glow().shader(floor); }
        front.scene(s, x, y, width, height);
    }

    private method add(e: Entity, shape: Shape) {
        let half = 0.5;
        let solid = match (shape.form) {
            Box => scene.box(0, 0, 0, 1, shape.color);
            Ball => scene.sphere(0, 0, 0, half, shape.color);
            Tube => scene.cylinder(0, 0, 0, half, 1, shape.color);
            Cone => scene.cone(0, 0, 0, half, 1, shape.color);
            Plane => scene.plane(0, 0, 0, 1, 1, shape.color);
        };
        pose(e, solid);
        match (shape.matter) {
            Plain => { }
            Polished => { solid.polish(shape.rough); }
            Metal => { solid.metal(shape.rough); }
            Glass => { solid.glass(shape.rough); }
            Light => { solid.glow(shape.power); }
        }
        if (shape.picture != "") { if (let i = image(shape.picture)) { solid.cover(i, shape.tiles, shape.tiles); } }
        if (shape.hasGrid) { solid.shader(grid); }
    }

    private method add(e: Entity, f: Figure) {
        if (f.file == "") { return; }
        let m = model(f.file) ?? return;
        let solid = scene.model(m, 0, 0, 0);
        pose(e, solid);
        if (m.animations().contains(f.motion)) { solid.play(f.motion, f.moment()); }
    }

    // Pose cette forme où est l'objet. Un objet porté par un autre, lui-même étiré et tourné, ne se penche pas tout à fait comme il le devrait.
    private static method pose(e: Entity, s: scene.Solid) {
        var place = e.place;
        var turn = e.turn;
        var size = e.size;
        if (e.parent() != null) {
            let p = e.pose();
            place = p.place;
            size = vec(p.right.length(), p.up.length(), p.back.length());
            turn = turnOf(p.right.unit(), p.up.unit(), p.back.unit());
        }
        s.x = place.x;
        s.y = place.y;
        s.z = place.z;
        s.width *= size.x;
        s.height *= size.y;
        s.depth *= size.z;
        s.turn(turn.x, turn.y, turn.z);
    }

    // L'image, ou le modèle, de ce fichier du projet. Il n'est lu qu'une fois, et relu quand il change.
    method(Image?) image(path: string) {
        return known(images, path, whole => loadImage(whole));
    }
    method(Model?) model(path: string) {
        return known(models, path, whole => loadModel(whole));
    }

    private method(T?) known<T>(all: Kept<T>[string], path: string, load: (string) => T) {
        let k = all[path] ?? Kept<T> { };
        all[path] = k;
        if (clock() < k.next) { return k.value; }
        k.next = clock() + 1;
        let whole = if (path.startsWith("/")) path else folder + path;
        let date = if (let d = fileDate(whole)) string(d) else "";
        if (date == k.date) { return k.value; }
        k.date = date;
        k.value = null;
        try {
            if (date == "") { throw EngineError { message: "« ${path} » n'existe pas" }; }
            k.value = load(whole);
        } catch (e: SceneError) { problems.push(e.message);
        } catch (e: MediaError) { problems.push(e.message);
        } catch (e: EngineError) { problems.push(e.message); }
        return k.value;
    }
}

// Ce qui vient d'un fichier, et quand on l'a lu.
private class Kept<T> {
    var value: T? = null;
    var date: string = "-";
    var next: double = 0;                   // quand regarder s'il a changé
}

private method(Shader) shaderOf(code: int[]) { return Shader { code: code }; }

// --- Viser ---

// À quelle distance ce rayon touche un objet ; null s'il passe à côté.
method(double?) hit(e: Entity, from: Vec3, way: Vec3, view: View) {
    let pose = e.pose();
    var nearest: double? = null;
    for (let p in e.all()) {
        var low = vec(-0.5, -0.5, -0.5);
        var high = vec(0.5, 0.5, 0.5);
        var isRound = false;
        if (p is Shape(s)) {
            if (s.form == Form.Plane) { low.y = -0.01; high.y = 0.01; }
            isRound = s.form == Form.Ball;
        } else if (p is Figure(f)) {
            let m = view.model(f.file) ?? continue;
            low = vec(-m.width / 2, 0, -m.depth / 2);
            high = vec(m.width / 2, m.height, m.depth / 2);
        } else { continue; }
        let at = pose.within(from) ?? continue;
        let d = pose.backward(way) ?? continue;
        let t = (if (isRound) toBall(at, d) else toBox(at, d, low, high)) ?? continue;
        if (nearest == null || t < nearest) { nearest = t; }
    }
    return nearest;
}

private method(double?) toBall(at: Vec3, way: Vec3) {
    let a = way.dot(way);
    let b = at.dot(way);
    let c = at.dot(at) - 0.25;
    let d = b * b - a * c;
    if (d < 0) { return null; }
    let t = (-b - sqrt(d)) / a;
    return if (t > 0) t else null;
}

private method(double?) toBox(at: Vec3, way: Vec3, low: Vec3, high: Vec3) {
    var first = -1e30;
    var last = 1e30;
    for (let i in 0..2) {
        if (abs(way.at(i)) < 1e-12) { if (at.at(i) < low.at(i) || at.at(i) > high.at(i)) { return null; } continue; }
        let a = (low.at(i) - at.at(i)) / way.at(i);
        let b = (high.at(i) - at.at(i)) / way.at(i);
        first = max(first, min(a, b));
        last = min(last, max(a, b));
    }
    return if (first > last || last < 0 || first < 0) null else first;
}

test "un rayon touche ce qui est devant lui" {
    let w = World(Input { });
    let v = View { };
    let e = w.add("Cube", vec(0, 0, -5));
    e.add(Shape { });
    check(abs(hit(e, vec(0, 0, 0), vec(0, 0, -1), v)! - 4.5) < 1e-9);
    check(hit(e, vec(0, 0, 0), vec(0, 0, 1), v) == null);
    check(hit(e, vec(0.6, 0, 0), vec(0, 0, -1), v) == null);
    e.size = vec(2, 1, 1);
    check(abs(hit(e, vec(0.6, 0, 0), vec(0, 0, -1), v)! - 4.5) < 1e-9);
    e.get<Shape>()!.form = Form.Ball;
    e.size = vec(1, 1, 1);
    check(hit(e, vec(0.49, 0.49, 0), vec(0, 0, -1), v) == null);
}
