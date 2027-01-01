// Dessiner pour de bon, dans une fenêtre que l'on ne voit pas, et relire les pixels.
import asset.files;
import asset.model;
import asset.shapes;
import core;
import maths.space;
import platform.screen;
import render.frame;
import render.front;
import render.vulkan.painter;
import render.vulkan.pipelines;

private let SIDE = 100;

// Un petit studio : la caméra est en (0, 0, 5), et un carré de 4 de côté remplit presque l'image.
private class Studio {
    private let screen: Screen = Screen("Essai", SIDE, SIDE, true);
    private let front: Front;
    private let painter: Painter;
    private let path: string = createTempFolder()! + "/vue.png";

    constructor(samples: int) {
        let s = screen;
        let f = Front(instance => s.surface(instance));
        front = f;
        painter = Painter(f.card, samples);
    }

    method(Canvas) see(action: (Frame) => void) {
        let f = Frame { camera: Viewpoint { position: vec(0, 0, 5), fieldOfView: 50 }, sun: vec(0, 0, 1) };
        action(f);
        front.begin(SIDE, SIDE);
        front.sheet(painter.draw(f, SIDE, SIDE), 0, 0);
        front.photo(path);
        front.show();
        let c = Canvas(SIDE, SIDE);
        c.image(loadImage(path), 0, 0);
        return c;
    }
}

private method(Pose) at(x: double, y: double, z: double, width: double, height: double, depth: double) { return posed(vec(x, y, z), Vec3 { }, vec(width, height, depth)); }
private method(Item) box(f: Frame, x: double, y: double, z: double, size: double, color: Color) { return f.add(cubeModel(), at(x, y, z, size, size, size), color); }
private method(Item) ball(f: Frame, color: Color) { return f.add(ballModel(), at(0, 0, 0, 1.6, 1.6, 1.6), color); }

// Les cartes n'arrondissent pas toutes pareil.
private method(bool) isNear(a: Color, b: Color, gap: int) { return abs(a.red() - b.red()) <= gap && abs(a.green() - b.green()) <= gap && abs(a.blue() - b.blue()) <= gap; }
private method(bool) isNear(a: Color, b: Color) { return isNear(a, b, 2); }
private method(int) light(c: Color) { return c.red() + c.green() + c.blue(); }

test "les bords se lissent en plusieurs points par pixel, ou par FXAA" {
    // Un carré penché, blanc sur noir : combien de pixels ne sont ni l'un ni l'autre ?
    let grays = (samples: int, isSmoothed: bool) => {
        let c = Studio(samples).see(f => {
            f.isSmoothed = isSmoothed;
            f.add(cubeModel(), posed(vec(0, 0, 0), vec(0, 0, 20), vec(2, 2, 2)), Color.White).glow(1);
        });
        check(isNear(c.colorAt(50, 50), Color.White) && isNear(c.colorAt(3, 3), Color.Black));
        var count = 0;
        for (let y in 0..<SIDE) { for (let x in 0..<SIDE) { let l = light(c.colorAt(x, y)); if (l > 30 && l < 735) { count++; } } }
        return count;
    };
    check(grays(1, false) == 0);
    check(grays(1, true) > 60);
    check(grays(2, false) > 40);
    check(grays(4, false) > 80);
    check(grays(8, false) > 80);
}

test "l'ombre du soleil tombe au même endroit, qu'elle soit simple ou fine" {
    let s = Studio(SAMPLES);
    for (let side in [1024, 2048, 4096, 1024]) {
        let c = s.see(f => {
            f.shadowSide = side;
            f.sun = vec(0, 1, 0.0001);
            f.camera = Viewpoint { position: vec(0, 5, 0.01), pitch: -90, fieldOfView: 50 };
            f.add(cubeModel(), at(0, -0.5, 0, 20, 1, 20), Color.White);
            f.add(cubeModel(), at(0, 8, 0, 1.5, 0.2, 1.5), Color.Red);          // au-dessus de la caméra : seule son ombre se voit
        });
        check(light(c.colorAt(50, 50)) < light(c.colorAt(5, 5)) - 100);
        check(isNear(c.colorAt(20, 50), c.colorAt(5, 5), 12));
    }
}

test "une forme est à sa place, et ce qui est devant cache ce qui est derrière" {
    let s = Studio(SAMPLES);
    let c = s.see(f => { box(f, 0, 0, 0, 2, Color.Red).glow(1); });
    check(isNear(c.colorAt(50, 50), Color.Red) && isNear(c.colorAt(5, 5), Color.Black));
    for (let isFirst in [true, false]) {
        let d = s.see(f => {
            if (isFirst) { box(f, 0, 0, 1, 1, Color.Green).glow(1); }
            box(f, 0, 0, 0, 2, Color.Red).glow(1);
            if (!isFirst) { box(f, 0, 0, 1, 1, Color.Green).glow(1); }
        });
        check(isNear(d.colorAt(50, 50), Color.Green) && isNear(d.colorAt(30, 50), Color.Red));
    }
}

test "chaque forme se dessine, et tourne" {
    let s = Studio(SAMPLES);
    let filled = (m: ModelData, turn: Vec3) => {
        let c = s.see(f => { f.add(m, posed(Vec3 { }, turn, vec(2, 2, 2)), Color.White).glow(1); });
        return c.pixels().filter(p => p & 0xFF > 128).length;
    };
    let square = filled(cubeModel(), Vec3 { });
    check(square is 2750..3050);            // une face de 2 de côté, à 4 de la caméra, qui voit là 3,73 de haut en bas
    check(filled(cubeModel(), vec(0, 45, 0)) != square);
    let shares = [ballModel(), tubeModel(), hornModel()].map(m => filled(m, Vec3 { }) * 100 / square);
    check(shares[0] is 48..55 && shares[1] is 73..80 && shares[2] is 34..41);
    check(filled(sheetModel(), Vec3 { }) == 0 && filled(sheetModel(), vec(90, 0, 0)) is 1650..1900);
}

test "une forme fait de l'ombre, sauf si elle brille ou si on ne veut pas" {
    let s = Studio(SAMPLES);
    let seen = (isLit: bool, hasShadows: bool, hasShadow: bool) => light(s.see(f => {
        f.camera = Viewpoint { position: vec(0, 6, 0.01), pitch: -89.9, fieldOfView: 50 };
        f.sun = vec(1, 1, 0);
        f.hasShadows = hasShadows;
        f.add(cubeModel(), at(0, -0.5, 0, 6, 1, 6), Color.White);
        let b = box(f, 1.5, 1.5, 0, 1, Color.White);
        if (!isLit) { b.glow(1); }
        b.hasShadow = hasShadow;
        box(f, -1.5, 1.5, 0, 1, Color.White);
    }).colorAt(50, 50));
    let under = (isLit: bool, hasShadows: bool) => seen(isLit, hasShadows, true);
    check(under(true, true) < under(false, true) - 100);
    check(abs(under(false, true) - under(true, false)) < 6);
    check(abs(seen(true, true, false) - under(true, false)) < 6);           // ni si on ne veut pas de la sienne
}

test "une image se colle dans le bon sens, se répète, et se change" {
    let s = Studio(SAMPLES);
    let i = Canvas(4, 4);
    i.clear(Color.Blue);
    i.rect(0, 0, 2, 2, Color.Red);
    i.isSmooth = false;
    let see = (tiles: double) => s.see(f => { let b = box(f, 0, 0, 0, 2, Color.White); b.glow(1); b.picture = i; b.tiles = tiles; });
    let c = see(1);
    check(isNear(c.colorAt(35, 35), Color.Red) && isNear(c.colorAt(65, 35), Color.Blue) && isNear(c.colorAt(35, 65), Color.Blue));
    check(isNear(see(2).colorAt(55, 55), Color.Red));
}

test "on voit à travers, du plus loin au plus près" {
    let s = Studio(SAMPLES);
    let c = s.see(f => {
        box(f, 0, 0, 1, 1, rgb(255, 0, 0, 128)).glow(1);
        box(f, 0, 0, -1, 2, rgb(0, 255, 0, 128)).glow(1);
        box(f, 0, 0, -5, 6, Color.White).glow(1);
    });
    let p = c.colorAt(50, 50);
    check(p.red() > p.green() + 30 && p.green() > p.blue() + 30);
}

test "le ciel, et le brouillard" {
    let s = Studio(SAMPLES);
    let sky = (height: double) => s.see(f => { f.hasSky = true; f.halo = 0.5; f.sun = vec(0, height, -1); });
    let noon = sky(2).colorAt(50, 5);
    check(noon.blue() > noon.red() + 30);
    let evening = sky(0.02).colorAt(50, 48);
    check(evening.red() > evening.blue() + 40);
    check(light(sky(-0.5).colorAt(50, 5)) < 150);           // la nuit
    let c = s.see(f => { f.fog = 0.5; f.background = rgb(100, 150, 200); box(f, 0, 0, -30, 5, Color.Red); box(f, -0.2, 0, 4, 0.3, Color.Red); });
    check(isNear(c.colorAt(50, 50), rgb(100, 150, 200), 3) && c.colorAt(26, 50).red() > 150);
}

test "une image entoure la scène, et le métal la reflète" {
    let s = Studio(SAMPLES);
    let around = Canvas(64, 32);
    around.clear(rgb(0, 0, 255));
    around.rect(16, 0, 32, 32, rgb(0, 200, 0));             // devant nous ; ce qui est derrière est bleu
    let c = s.see(f => { f.panorama = around; f.sun = vec(0, 1, 0); ball(f, Color.White).metal(0); });
    check(isNear(c.colorAt(5, 5), rgb(0, 200, 0), 8));
    check(c.colorAt(50, 50).blue() > 150 && c.colorAt(50, 50).green() < 100);
    check(s.see(f => { f.panorama = around; ball(f, Color.Red).metal(0); }).colorAt(50, 50).blue() < 90);       // le métal rouge ne renvoie que du rouge
    let polish = s.see(f => { f.panorama = around; f.sun = vec(0, 1, 0); ball(f, Color.Red).polish(0); }).colorAt(50, 36);
    check(polish.red() > polish.green() + 50);
}

test "le verre montre ce qui est derrière, teinté" {
    let s = Studio(SAMPLES);
    let c = s.see(f => {
        f.sun = vec(0, 1, 0);
        f.add(sheetModel(), posed(vec(0, 0, -1), vec(90, 0, 0), vec(6, 1, 6)), Color.White).glow(1);
        f.add(cubeModel(), at(0, 0, 0, 2, 2, 0.2), rgb(255, 0, 0)).glass(0);
    });
    let through = c.colorAt(50, 50);
    check(through.red() > 200 && through.green() < 90 && isNear(c.colorAt(15, 15), Color.White));
}

test "une lampe éclaire ce qui est près d'elle, de sa couleur" {
    let s = Studio(SAMPLES);
    let see = (isOn: bool) => s.see(f => {
        f.ambient = 0;
        f.sun = vec(0, 0, -1);
        f.add(cubeModel(), at(0, 0, 0, 3, 3, 0.1), Color.White);
        if (isOn) { f.lights.pushAll([FrameLight { place: vec(-1, 0, 0.6), power: 0.3, color: Color.Red }, FrameLight { place: vec(1, 0, 0.6), power: 0.3, color: Color.Green }]); }
    });
    let c = see(true);
    let left = c.colorAt(28, 50); let right = c.colorAt(72, 50);
    check(left.red() > left.green() + 80 && right.green() > right.red() + 80 && light(c.colorAt(50, 24)) < light(left));
    check(light(see(false).colorAt(28, 50)) == 0);
}

test "un projecteur n'éclaire que devant lui, et une lampe, pas plus loin que sa portée" {
    let s = Studio(SAMPLES);
    let see = (l: FrameLight) => s.see(f => {
        f.ambient = 0;
        f.sun = vec(0, 0, -1);
        f.add(cubeModel(), at(0, 0, 0, 3.6, 3.6, 0.1), Color.White);
        f.lights.push(l);
    });
    let beam = see(FrameLight { place: vec(0.9, 0, 2), power: 4, color: Color.White, way: vec(0, 0, -1), beam: 40 });
    check(light(beam.colorAt(70, 50)) > 400 && light(beam.colorAt(30, 50)) == 0 && light(beam.colorAt(70, 88)) == 0);
    let short = see(FrameLight { place: vec(0, 0, 0.5), power: 1, color: Color.White, reach: 1 });
    check(light(short.colorAt(50, 50)) > 500 && light(short.colorAt(80, 50)) == 0);
    check(light(see(FrameLight { place: vec(0, 0, 0.5), power: 1, color: Color.White }).colorAt(80, 50)) > 100);
}

test "des centaines de lampes éclairent chacune sa place" {
    let s = Studio(SAMPLES);
    let c = s.see(f => {
        f.ambient = 0;
        f.sun = vec(0, 0, -1);
        f.add(cubeModel(), at(0, 0, 0, 3.6, 3.6, 0.1), Color.White);
        for (let i in 0..<900) {
            let x = i % 30; let y = i / 30;
            f.lights.push(FrameLight { place: vec(-1.74 + x * 0.12, -1.74 + y * 0.12, 0.1), power: 0.004, color: if (x < 15) Color.Red else Color.Blue, reach: 0.3 });
        }
    });
    for (let y in 14..86 by 8) {
        for (let x in 14..86 by 8) {
            let p = c.colorAt(x, y);
            if (abs(x - 50) > 9) { check(if (x < 50) p.red() > 80 && p.red() > p.blue() * 2 else p.blue() > 80 && p.blue() > p.red() * 2); }
        }
    }
}

test "une lampe et un projecteur font de l'ombre, sauf si on ne veut pas" {
    let s = Studio(SAMPLES);
    // Une plaque cache le milieu du mur.
    let see = (l: FrameLight) => s.see(f => {
        f.camera = Viewpoint { position: vec(0, 3, 4), pitch: -37, fieldOfView: 50 };
        f.ambient = 0;
        f.sun = vec(0, 0, -1);
        f.add(cubeModel(), at(0, 0, 0, 6, 6, 0.1), Color.White);
        f.add(cubeModel(), at(0, 0, 1, 1, 1, 0.1), Color.White);
        f.lights.push(l);
    });
    let c = Viewpoint { position: vec(0, 3, 4), pitch: -37, fieldOfView: 50 };
    let lightAt = (from: Canvas, p: Vec3) => { let a = c.onImage(p, SIDE, SIDE)!; return light(from.colorAt(round(a.x), round(a.y))); };
    for (let beam in [0.0, 60.0]) {
        var l = FrameLight { place: vec(0, 0, 3), power: 6, color: Color.White, way: vec(0, 0, -1), beam: beam };
        let shot = see(l);
        check(lightAt(shot, vec(0, 0.6, 0.05)) == 0 && lightAt(shot, vec(0, 1.1, 0.05)) > 300);
        l.hasShadows = false;
        check(lightAt(see(l), vec(0, 0.6, 0.05)) > 300);
    }
}

test "une grande scène a des ombres de près comme de loin, même faites par ce que l'on ne voit pas" {
    let s = Studio(SAMPLES);
    for (let far in [3.0, 12.0, 40.0, 90.0]) {
        // Le même mur et la même plaque, de plus en plus loin et de plus en plus grands : l'image ne change pas.
        let k = far / 5;
        let c = s.see(f => {
            f.sun = vec(1, 0, 1);
            f.ambient = 0;
            f.add(cubeModel(), at(0, 0, 5 - far, 3.6 * k, 3.6 * k, 0.01 * k), Color.White);
            f.add(cubeModel(), at(3 * k, 0, 5 - far + 3 * k, 1 * k, 1 * k, 0.01), Color.White);       // sur le côté : la caméra ne la voit pas
            f.add(cubeModel(), at(0, -100, 0, 300, 1, 300), Color.White);
        });
        check(light(c.colorAt(50, 50)) == 0 && light(c.colorAt(50, 30)) > 500 && light(c.colorAt(25, 50)) > 500 && light(c.colorAt(78, 50)) > 500);
    }
}

test "ce qui est tout petit se dessine à sa place et de sa couleur" {
    let s = Studio(SAMPLES);
    let c = s.see(f => {
        for (let i in 0..<100) { f.add(ballModel(), at(-1.8 + i % 10 * 0.4, -1.8 + i / 10 * 0.4, 0, 0.3, 0.3, 0.3), if (i % 2 == 0) Color.Red else Color.Blue).glow(1); }
        f.add(ballModel(), at(0, 0, 60, 1, 1, 1), Color.Green);             // derrière nous
    });
    for (let i in 0..<100) {
        let p = c.colorAt(round(50 + (-1.8 + i % 10 * 0.4) * 21.4), round(50 - (-1.8 + i / 10 * 0.4) * 21.4));
        check(isNear(p, if (i % 2 == 0) Color.Red else Color.Blue, 40));
    }
}

test "l'exposition, et ce qui éblouit" {
    let s = Studio(SAMPLES);
    let at = (exposure: double) => s.see(f => { f.exposure = exposure; box(f, 0, 0, 0, 2, rgb(120, 60, 0)).glow(1); }).colorAt(50, 50);
    check(isNear(at(1), rgb(120, 60, 0)));
    check(isNear(at(0.5), rgb(88, 44, 0)));             // deux fois moins de lumière, et non un nombre deux fois plus petit
    check(at(3).red() > 150 && at(3).green() > 80 && at(3).blue() == 0 && at(20).red() > at(3).red() && at(20).red() < 255);
    let halo = (strength: double) => s.see(f => { f.halo = strength; box(f, 0, 0, 0, 1, Color.White).glow(10); });
    check(light(halo(1).colorAt(30, 50)) > 30 && isNear(halo(0).colorAt(30, 50), Color.Black) && isNear(halo(1).colorAt(50, 50), Color.White));
}

test "une image trouée fait une ombre trouée" {
    let s = Studio(SAMPLES);
    let i = Canvas(8, 8);
    i.rect(0, 0, 4, 8, Color.White);
    i.isSmooth = false;
    let c = s.see(f => {
        f.camera = Viewpoint { position: vec(0, 5, 0.01), pitch: -89.9, fieldOfView: 50 };
        f.sun = vec(1, 1, 0);
        f.add(sheetModel(), at(0, 0, 0, 4, 1, 4), Color.White);
        f.add(sheetModel(), at(1.5, 1, 0, 1.6, 1, 1.6), Color.White).picture = i;
    });
    check(light(c.colorAt(52, 50)) < 600 && light(c.colorAt(64, 50)) > 650);
}

test "un personnage prend la pose de ses mouvements" {
    let s = Studio(SAMPLES);
    let r = loadModel(inside("files/robot.glb"));
    check(r.animations() == ["Idle", "Walk", "Run", "Jump", "Wave"]);
    check(r.duration("Walk") == 1 && abs(r.duration("Run") - 0.6) < 0.0001 && abs(r.height - 1.85) < 0.01);
    let see = (act: (Item) => void) => s.see(f => { f.camera = Viewpoint { position: vec(0, 1, 4), fieldOfView: 50 }; f.background = Color.White; act(f.add(r, Pose { }, Color.White)); }).pixels();
    let still = see(i => { });
    check(see(i => i.play("Wave", 0)) != still && see(i => i.play("Walk", 0.25)) == see(i => i.play("Walk", 5.25)));
    var message = "";
    try { see(i => i.play("Fly", 0)); } catch (e: EngineError) { message = e.message; }
    check(message == "ce modèle n'a pas de mouvement « Fly » ; il a : Idle, Walk, Run, Jump, Wave");
}

test "un objet étiré, porté par un objet tourné, se penche comme il faut" {
    let s = Studio(SAMPLES);
    let parent = posed(Vec3 { }, vec(0, 0, 45), vec(3, 0.5, 1));
    let c = s.see(f => { f.add(cubeModel(), parent.of(posed(Vec3 { }, vec(0, 0, 45), vec(1, 1, 1))), Color.White).glow(1); });
    // Un losange, dont les deux pointes les plus éloignées sont en bas à gauche et en haut à droite.
    check(light(c.colorAt(62, 38)) > 700 && light(c.colorAt(38, 62)) > 700 && light(c.colorAt(62, 62)) == 0 && light(c.colorAt(38, 38)) == 0);
}

// Une particule, née au milieu, qui ne bouge pas.
private method(Cloud) speck(form: Speck, size: double, color: Color) {
    let c = Cloud { form: form, start: color, end: color, size: size, endSize: size, now: 0.5 };
    for (let v in [0.0, 0, 0, 0, 0, 0, 0, 1]) { c.births.push(float(v)); }
    return c;
}

test "une particule est à sa place, douce au bord, et ce qui est devant la cache" {
    let s = Studio(SAMPLES);
    for (let form in [Speck.Soft, Speck.Smoke, Speck.Square]) {
        let c = s.see(f => { f.clouds.push(speck(form, 2, Color.Red)); });
        check(c.colorAt(50, 50).red() > 60 && c.colorAt(50, 50).blue() < 60 && isNear(c.colorAt(8, 50), Color.Black));
    }
    let round = s.see(f => { f.clouds.push(speck(Speck.Soft, 2, Color.White)); });
    check(light(round.colorAt(50, 50)) > light(round.colorAt(62, 50)) && light(round.colorAt(62, 50)) > light(round.colorAt(70, 50)));
    let hidden = s.see(f => { box(f, 0, 0, 2, 1, Color.Green).glow(1); f.clouds.push(speck(Speck.Soft, 2, Color.Red)); });
    check(isNear(hidden.colorAt(50, 50), Color.Green));
    // Devant une boîte : elle s'y ajoute.
    let front = s.see(f => { box(f, 0, 0, -3, 3, rgb(0, 200, 0)).glow(1); f.clouds.push(speck(Speck.Soft, 2, Color.Red)); });
    check(front.colorAt(50, 50).red() > 60 && front.colorAt(50, 50).green() > 60);
}

test "une particule avance, tombe, et disparaît à son heure" {
    let s = Studio(SAMPLES);
    let where = (action: (Cloud) => void) => {
        let c = s.see(f => { let p = speck(Speck.Soft, 0.5, Color.White); action(p); f.clouds.push(p); });
        var x = 0.0;
        var y = 0.0;
        var sum = 0.0;
        for (let j in 0..<SIDE) { for (let i in 0..<SIDE) { let v = light(c.colorAt(i, j)) + 0.0; x += v * i; y += v * j; sum += v; } }
        return vec(x / max(1, sum), y / max(1, sum), sum);
    };
    let still = where(p => { });
    check(abs(still.x - 49.5) < 1 && abs(still.y - 49.5) < 1 && still.z > 1000);
    // Deux mètres par seconde vers la droite, pendant une demi-seconde : un mètre, soit 21 pixels.
    check(abs(where(p => { p.births[4] = 2; }).x - 70.9) < 1.5);
    check(abs(where(p => { p.births[4] = 2; p.drag = 3; }).x - (49.5 + 21.4 * (1 - exp(-1.5)) / 1.5)) < 1.5);
    check(abs(where(p => { p.pull = vec(0, -8, 0); }).y - 70.9) < 1.5);
    // Portée par un objet tourné, elle part du côté où il est tourné.
    check(abs(where(p => { p.births[5] = 2; p.pose = posed(vec(0, 0, 0), vec(0, 0, 90), vec(1, 1, 1)); }).x - 28.1) < 1.5);
    check(where(p => { p.now = 1.01; }).z == 0 && where(p => { p.births[3] = 0.6; }).z == 0);
}

test "une fumée prend la lumière de la scène et reste sombre à l'ombre, une flamme brille dans le noir" {
    let s = Studio(SAMPLES);
    let seen = (emission: double, action: (Frame) => void) => light(s.see(f => {
        f.ambient = 0;
        f.sun = vec(0, 1, 0);
        action(f);
        let p = speck(Speck.Smoke, 3, Color.White);
        p.emission = emission;
        f.clouds.push(p);
    }).colorAt(50, 50));
    // Une boîte juste au-dessus de l'image la met à l'ombre.
    let shade = (f: Frame) => { f.add(cubeModel(), at(0, 4, 0, 6, 1, 6), Color.White); };
    let lit = seen(0, f => { });
    check(lit > 200 && seen(0, shade) < 20 && abs(seen(1, shade) - seen(1, f => { })) < 3 && seen(1, shade) > 300);
    // Une lampe rouge la rougit, même dans l'ombre.
    let red = s.see(f => {
        f.ambient = 0;
        f.sun = vec(0, 1, 0);
        shade(f);
        f.lights.push(FrameLight { place: vec(0, 0, 1), power: 3, color: rgb(255, 0, 0) });
        let p = speck(Speck.Smoke, 3, Color.White);
        p.emission = 0;
        f.clouds.push(p);
    }).colorAt(50, 50);
    check(red.red() > 60 && red.green() < 20);
}

test "une image remplace la forme des particules" {
    let s = Studio(SAMPLES);
    let c = Canvas(8, 8);
    c.clear(Color.Green);
    let green = s.see(f => { let p = speck(Speck.Soft, 2, Color.White); p.picture = c; f.clouds.push(p); });
    check(green.colorAt(50, 50).green() > 60 && green.colorAt(50, 50).red() < 20 && green.colorAt(40, 40).green() > 60);
}
