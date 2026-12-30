// Dessiner pour de bon, dans une fenêtre que l'on ne voit pas, et relire les pixels :
import asset.files;
import asset.model;
import asset.shapes;
import core;
import platform.screen;
import render.frame;
import render.front;
import render.vulkan.painter;

private let SIDE = 100;

// Un petit studio : la caméra est en (0, 0, 5), et un carré de 4 de côté remplit presque l'image.
private class Studio {
    private let screen: Screen = Screen("Essai", SIDE, SIDE, true);
    private let front: Front;
    private let painter: Painter;
    private let path: string = createTempFolder()! + "/vue.png";

    constructor() {
        let s = screen;
        let f = Front(instance => s.surface(instance));
        front = f;
        painter = Painter(f.card);
    }

    method(Canvas) see(action: (Frame) => void) {
        let f = Frame { camera: Camera { place: vec(0, 0, 5), angle: 50 }, sun: vec(0, 0, 1) };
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

test "une forme est à sa place, et ce qui est devant cache ce qui est derrière" {
    let s = Studio();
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
    let s = Studio();
    let filled = (m: Model, turn: Vec3) => {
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

test "une forme fait de l'ombre, sauf si elle brille" {
    let s = Studio();
    let under = (isLit: bool, hasShadows: bool) => light(s.see(f => {
        f.camera = Camera { place: vec(0, 6, 0.01), pitch: -89.9, angle: 50 };
        f.sun = vec(1, 1, 0);
        f.hasShadows = hasShadows;
        f.add(cubeModel(), at(0, -0.5, 0, 6, 1, 6), Color.White);
        let b = box(f, 1.5, 1.5, 0, 1, Color.White);
        if (!isLit) { b.glow(1); }
    }).colorAt(50, 50));
    check(under(true, true) < under(false, true) - 100);
    check(abs(under(false, true) - under(true, false)) < 6);
}

test "une image se colle dans le bon sens, se répète, et se change" {
    let s = Studio();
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
    let s = Studio();
    let c = s.see(f => {
        box(f, 0, 0, 1, 1, rgb(255, 0, 0, 128)).glow(1);
        box(f, 0, 0, -1, 2, rgb(0, 255, 0, 128)).glow(1);
        box(f, 0, 0, -5, 6, Color.White).glow(1);
    });
    let p = c.colorAt(50, 50);
    check(p.red() > p.green() + 30 && p.green() > p.blue() + 30);
}

test "le ciel, et le brouillard" {
    let s = Studio();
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
    let s = Studio();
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
    let s = Studio();
    let c = s.see(f => {
        f.sun = vec(0, 1, 0);
        f.add(sheetModel(), posed(vec(0, 0, -1), vec(90, 0, 0), vec(6, 1, 6)), Color.White).glow(1);
        f.add(cubeModel(), at(0, 0, 0, 2, 2, 0.2), rgb(255, 0, 0)).glass(0);
    });
    let through = c.colorAt(50, 50);
    check(through.red() > 200 && through.green() < 90 && isNear(c.colorAt(15, 15), Color.White));
}

test "une lampe éclaire ce qui est près d'elle, de sa couleur" {
    let s = Studio();
    let see = (isOn: bool) => s.see(f => {
        f.ambient = 0;
        f.sun = vec(0, 0, -1);
        f.add(cubeModel(), at(0, 0, 0, 3, 3, 0.1), Color.White);
        if (isOn) { f.lights.pushAll([Light { place: vec(-1, 0, 0.6), power: 0.3, color: Color.Red }, Light { place: vec(1, 0, 0.6), power: 0.3, color: Color.Green }]); }
    });
    let c = see(true);
    let left = c.colorAt(28, 50); let right = c.colorAt(72, 50);
    check(left.red() > left.green() + 80 && right.green() > right.red() + 80 && light(c.colorAt(50, 24)) < light(left));
    check(light(see(false).colorAt(28, 50)) == 0);
}

test "l'exposition, et ce qui éblouit" {
    let s = Studio();
    let at = (exposure: double) => s.see(f => { f.exposure = exposure; box(f, 0, 0, 0, 2, rgb(120, 60, 0)).glow(1); }).colorAt(50, 50);
    check(isNear(at(1), rgb(120, 60, 0)));
    check(isNear(at(0.5), rgb(88, 44, 0)));             // deux fois moins de lumière, et non un nombre deux fois plus petit
    check(at(3).red() > 150 && at(3).green() > 80 && at(3).blue() == 0 && at(20).red() > at(3).red() && at(20).red() < 255);
    let halo = (strength: double) => s.see(f => { f.halo = strength; box(f, 0, 0, 0, 1, Color.White).glow(10); });
    check(light(halo(1).colorAt(30, 50)) > 30 && isNear(halo(0).colorAt(30, 50), Color.Black) && isNear(halo(1).colorAt(50, 50), Color.White));
}

test "une image trouée fait une ombre trouée" {
    let s = Studio();
    let i = Canvas(8, 8);
    i.rect(0, 0, 4, 8, Color.White);
    i.isSmooth = false;
    let c = s.see(f => {
        f.camera = Camera { place: vec(0, 5, 0.01), pitch: -89.9, angle: 50 };
        f.sun = vec(1, 1, 0);
        f.add(sheetModel(), at(0, 0, 0, 4, 1, 4), Color.White);
        f.add(sheetModel(), at(1.5, 1, 0, 1.6, 1, 1.6), Color.White).picture = i;
    });
    check(light(c.colorAt(52, 50)) < 600 && light(c.colorAt(64, 50)) > 650);
}

test "un personnage prend la pose de ses mouvements" {
    let s = Studio();
    let r = loadModel(inside("files/robot.glb"));
    check(r.animations() == ["Idle", "Walk", "Run", "Jump", "Wave"]);
    check(r.duration("Walk") == 1 && abs(r.duration("Run") - 0.6) < 0.0001 && abs(r.height - 1.85) < 0.01);
    let see = (act: (Item) => void) => s.see(f => { f.camera = Camera { place: vec(0, 1, 4), angle: 50 }; f.background = Color.White; act(f.add(r, Pose { }, Color.White)); }).pixels();
    let still = see(i => { });
    check(see(i => i.play("Wave", 0)) != still && see(i => i.play("Walk", 0.25)) == see(i => i.play("Walk", 5.25)));
    var message = "";
    try { see(i => i.play("Fly", 0)); } catch (e: EngineError) { message = e.message; }
    check(message == "ce modèle n'a pas de mouvement « Fly » ; il a : Idle, Walk, Run, Jump, Wave");
}

test "un objet étiré, porté par un objet tourné, se penche comme il faut" {
    let s = Studio();
    let parent = posed(Vec3 { }, vec(0, 0, 45), vec(3, 0.5, 1));
    let c = s.see(f => { f.add(cubeModel(), parent.of(posed(Vec3 { }, vec(0, 0, 45), vec(1, 1, 1))), Color.White).glow(1); });
    // Un losange, dont les deux pointes les plus éloignées sont en bas à gauche et en haut à droite.
    check(light(c.colorAt(62, 38)) > 700 && light(c.colorAt(38, 62)) > 700 && light(c.colorAt(62, 62)) == 0 && light(c.colorAt(38, 38)) == 0);
}
