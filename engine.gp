// Un moteur de jeu en 3D, à la première personne.
//
//     import engine;
//     import world;
//     import vectors;
//
//     method main() {
//         let game = Game("Mon jeu", 1280, 720);
//         let floor = game.world.add("Sol", vec(0, -0.5, 0));
//         floor.add(Shape { size: vec(40, 1, 40), color: Color.LightGray, grid: 0.3 });
//         floor.add(Solid { size: vec(40, 1, 40) });
//         let me = game.world.add("Joueur", vec(0, 1, 5));
//         me.add(Walker { });
//         me.add(Eye { height: 0.7 });
//         game.run();
//     }
import screen;
import vectors;
import gpu;
import world;

private let STEP = 1.0 / 60;                // un pas de jeu n'est jamais plus long, même quand l'ordinateur peine
private let LONGEST = 0.1;                  // au-delà, le jeu s'était arrêté : il reprend où il en était

class Game {
    let world: World;
    private let screen: Screen;
    private let painter: Painter;
    private let boxes: Batch = Batch { mesh: boxMesh() };
    private let balls: Batch = Batch { mesh: ballMesh() };

    constructor(title: string, width: int, height: int) {
        let s = Screen(title, width, height, false);
        screen = s;
        world = World(s.input);
        painter = Painter(s);
    }

    // `isHidden` dessine sans rien montrer, même sans écran : pour les essais et les photos.
    constructor(title: string, width: int, height: int, isHidden: bool) {
        let s = Screen(title, width, height, isHidden);
        screen = s;
        world = World(s.input);
        painter = Painter(s);
    }

    method(string) cardName() { return painter.cardName(); }
    method rename(title: string) { screen.rename(title); }
    method quit() { screen.isOpen = false; }

    // Joue jusqu'à ce que la fenêtre se ferme. Échap libère la souris, puis ferme ; un clic la reprend ; F11 remplit l'écran.
    method run() { run(() => { }); }

    // De même, en appelant `each` à chaque image.
    method run(each: () => void) {
        screen.hold(true);
        var last = clock();
        while (screen.isOpen) {
            screen.read();
            let input = world.input;
            if (input.wasPressed(Key.Escape)) { if (screen.isHolding()) { screen.hold(false); } else { quit(); } }
            if (input.wasClicked(MouseButton.Left) && !screen.isHolding()) { screen.hold(true); }
            if (input.wasPressed(Key.F11)) { screen.fill(!screen.isFilling()); }
            let now = clock();
            advance(min(now - last, LONGEST));
            last = now;
            each();
            draw();
        }
        screen.hold(false);
    }

    // Fait avancer le jeu de ce temps, par petits pas.
    method advance(seconds: double) {
        var left = seconds;
        while (left > 0) {
            let step = min(left, STEP);
            world.update(step);
            left -= step;
        }
    }

    // Dessine le monde, vu par l'œil du joueur.
    method draw() {
        boxes.count = 0;
        balls.count = 0;
        var eye: Eye? = null;
        for (let e in world.all()) {
            for (let p in e.all()) {
                if (!p.isActive) { continue; }
                match (p) {
                    Shape(s) => write(if (s.form == Form.Box) boxes else balls, e, s);
                    Eye(y) => { eye ??= y; }
                    else => { }
                }
            }
        }
        let y = eye ?? return;              // personne ne regarde
        let e = y.entity();
        painter.draw(Look { eye: e.place.plus(vec(0, y.height, 0)), yaw: e.turn.y, pitch: y.pitch, angle: y.angle,
            sun: world.sun, light: world.light, sky: world.sky, ambient: world.ambient, fog: world.fog }, [boxes, balls]);
    }

    // Garde ce que l'on voit dans un fichier .png.
    method photo(path: string) {
        painter.photo = path;
        draw();
    }

    // Combien de millièmes de seconde prend une image, sans attendre l'écran.
    method(double) measure(images: int) {
        painter.isUncapped = true;
        for (let i in 1..10) { screen.read(); draw(); }
        let start = clock();
        for (let i in 1..images) { screen.read(); advance(STEP); draw(); }
        return (clock() - start) / images * 1000;
    }

    // Les 16 nombres d'une forme : trois lignes qui la tournent, l'étirent et la posent, puis sa couleur.
    private static method write(b: Batch, e: Entity, s: Shape) {
        let at = b.next();
        let t = b.data;
        let p = e.place;
        let size = s.size;
        if (e.turn == Vec3 { }) {           // le plus souvent, elle est droite
            for (let i in 0..<12) { t[at + i] = 0; }
            t[at] = float(size.x);
            t[at + 5] = float(size.y);
            t[at + 10] = float(size.z);
        } else {
            let a = radians(e.turn.x);
            let b = radians(e.turn.y);
            let c = radians(e.turn.z);
            let sa = sin(a); let ca = cos(a);
            let sb = sin(b); let cb = cos(b);
            let sc = sin(c); let cc = cos(c);
            t[at] = float((cb * cc + sb * sa * sc) * size.x);
            t[at + 1] = float((sb * sa * cc - cb * sc) * size.y);
            t[at + 2] = float(sb * ca * size.z);
            t[at + 4] = float(ca * sc * size.x);
            t[at + 5] = float(ca * cc * size.y);
            t[at + 6] = float(-sa * size.z);
            t[at + 8] = float((cb * sa * sc - sb * cc) * size.x);
            t[at + 9] = float((sb * sc + cb * sa * cc) * size.y);
            t[at + 10] = float(cb * ca * size.z);
        }
        t[at + 3] = float(p.x);
        t[at + 7] = float(p.y);
        t[at + 11] = float(p.z);
        t[at + 12] = float(s.color.red() / 255.0);
        t[at + 13] = float(s.color.green() / 255.0);
        t[at + 14] = float(s.color.blue() / 255.0);
        t[at + 15] = float(s.grid);
    }
}
