// Jouer : une fenêtre, un monde, et une image après l'autre.
//
//     import engine;
//     import game;
//
//     method main() {
//         let g = Game("Mon jeu", 1280, 720);
//         g.world.load("scenes/depart.json");
//         g.run();
//     }
import engine;
import panels.screen;
import view;
import scene;

private let STEP = 1.0 / 60;                // un pas de jeu n'est jamais plus long, même quand l'ordinateur peine
private let LONGEST = 0.1;                  // au-delà, le jeu s'était arrêté : il reprend où il en était

class Game {
    let world: World;
    let screen: Screen;
    let view: View = View { };

    constructor(title: string, width: int, height: int) {
        let s = Screen(title, width, height, false);
        screen = s;
        world = World(s.input);
    }

    // `isHidden` dessine sans rien montrer, même sans écran : pour les essais et les photos.
    constructor(title: string, width: int, height: int, isHidden: bool) {
        let s = Screen(title, width, height, isHidden);
        screen = s;
        world = World(s.input);
    }

    method(string) cardName() { return screen.front.cardName(); }
    method rename(title: string) { screen.rename(title); }
    method quit() { screen.isOpen = false; }

    // Joue jusqu'à ce que la fenêtre se ferme. Échap libère la souris, puis ferme ; un clic la reprend ; F11 remplit l'écran.
    method run() {
        screen.hold(true);
        var last = clock();
        while (screen.isOpen) {
            screen.read();
            let input = world.input;
            if (input.wasPressed(Key.Escape)) { if (screen.isHolding()) { screen.hold(false); } else { quit(); } }
            if (input.wasClicked(MouseButton.Left) && !screen.isHolding()) { screen.hold(true); }
            if (input.wasPressed(Key.F11)) { screen.fill(!screen.isFilling()); }
            let now = clock();
            advance(world, min(now - last, LONGEST));
            last = now;
            draw();
        }
        screen.hold(false);
    }

    // Dessine le monde, vu par l'œil du joueur.
    method draw() {
        let front = screen.front;
        let size = screen.size();
        front.begin(size[0], size[1]);
        play(world, view, screen, 0, 0, size[0], size[1]);
        front.show();
    }

    // Garde ce que l'on voit dans un fichier .png.
    method photo(path: string) {
        screen.front.photo(path);
        draw();
    }

    // Combien de millièmes de seconde prend une image, sans attendre l'écran.
    method(double) measure(images: int) {
        screen.front.isUncapped = true;
        for (let i in 1..10) { screen.read(); draw(); }
        let start = clock();
        for (let i in 1..images) { screen.read(); advance(world, STEP); draw(); }
        return (clock() - start) / images * 1000;
    }
}

// Un jeu entier : cette scène, dans une fenêtre. C'est ce que fait main.gp. Avec « --photo vue.png », une seule image ; avec « --mesure », la vitesse.
method(int) runGame(title: string, scene: string, args: string[], know: (World) => void) {
    let option = if (args.length > 0) args[0] else "";
    return guarded(() => {
        let g = Game(title, 1280, 720, option != "");
        know(g.world);
        g.world.load(scene);
        match (option) {
            "" => g.run();
            "--photo" => { advance(g.world, 0.5); g.photo(if (args.length > 1) args[1] else "photo.png"); }
            "--mesure" => println("${g.cardName()} : ${g.measure(200)} ms par image");
            else => { eprintln("Je ne connais que --photo et --mesure."); return 1; }
        }
        for (let p in g.view.problems) { eprintln(p); }
        return 0;
    });
}

// Fait cela, ou dit ce qui l'en empêche : un code de fin pour main.
method(int) guarded(action: () => int) {
    try { return action(); }
    catch (e: EngineError) { eprintln(e.message); }
    catch (e: ScreenError) { eprintln(e.message); }
    catch (e: SceneError) { eprintln(e.message); }
    return 1;
}

// Fait avancer un monde de ce temps, par petits pas.
method advance(world: World, seconds: double) {
    world.begin();
    var left = seconds;
    while (left > 1e-9) {
        let step = min(left, STEP);
        world.update(step);
        left -= step;
    }
}

// Montre un monde comme le voit le joueur, dans ce cadre, avec ce que ses composants écrivent par-dessus.
method play(world: World, view: View, screen: Screen, x: double, y: double, width: double, height: double) {
    let front = screen.front;
    let scale = screen.scale();
    let eyes = world.every<Eye>();
    if (eyes.length == 0) {
        let text = "Personne ne regarde : il faut un objet avec un œil (Eye)";
        front.rect(x, y, width, height, Color.Black);
        front.text(x + (width - front.textWidth(text, 16 * scale)) / 2, y + height / 2, text, 16 * scale, Color.Gray);
        return;
    }
    view.draw(world, eyes[0].camera(), front, x, y, width, height);
    front.clip(x, y, width, height);
    let hud = Hud { width: width / scale, height: height / scale,
        write: (a, b, text, size, color) => front.text(x + a * scale, y + b * scale, text, size * scale, color),
        measure: (text, size) => front.textWidth(text, size * scale) / scale,
        fill: (a, b, w, h, radius, color) => front.roundRect(x + a * scale, y + b * scale, w * scale, h * scale, radius * scale, color) };
    for (let e in world.all()) { for (let p in e.all()) { if (p.isActive && !e.isGone) { p.paint(hud); } } }
    front.unclip();
}
