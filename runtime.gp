// Jouer : une fenêtre, un monde, et une image après l'autre.
//
//     import engine.runtime;
//
//     method main() {
//         let g = Game("Mon jeu", 1280, 720, false);
//         g.world.load("scenes/depart.scene");
//         g.run();
//     }
import audio;
import core;
import native.vulkan;
import platform.controls;
import platform.input;
import platform.screen;
import render.front;
import render.vulkan.device;
import runtime.guest;
import runtime.kinds;
import runtime.play;
import runtime.view;
import scene;

private let LONGEST = 0.1;                  // au-delà, le jeu s'était arrêté : il reprend où il en était

class Game {
    let world: World;
    let screen: Screen;
    let front: Front;
    let view: View;

    // `isHidden` dessine sans rien montrer, même sans écran : pour les essais et les photos.
    constructor(title: string, width: int, height: int, isHidden: bool) {
        let s = Screen(title, width, height, isHidden);
        screen = s;
        let f = Front(instance => s.surface(instance));
        front = f;
        let v = View(f);
        view = v;
        s.input.use(readControls(CONTROLS_FILE));
        world = newWorld(s.input, v.files);
        if (isHidden && world.sounds is Mixer(m)) { m.isMuted = true; }
    }

    method(string) cardName() { return front.card.name; }
    method rename(title: string) { screen.rename(title); }
    method quit() { screen.isOpen = false; }

    // Joue jusqu'à ce que la fenêtre se ferme, ou que le jeu le demande. Échap rend la souris, puis ferme, sauf si le jeu a un menu ; un clic la reprend ;
    // F11 remplit l'écran. La souris se voit tant qu'il y a un bouton à cliquer.
    method run() {
        var isInHand = true;
        var last = clock();
        draw();                             // les boutons ont leur place avant le premier clic
        while (screen.isOpen && !world.isOver) {
            screen.read();
            let input = world.input;
            if (input.wasPressed(Key.Escape) && !world.keepsEscape()) { if (isInHand && !world.freesMouse()) { isInHand = false; } else { quit(); } }
            if (input.wasClicked(MouseButton.Left)) { isInHand = true; }
            if (input.wasPressed(Key.F11)) { screen.fill(!screen.isFilling()); }
            let now = clock();
            advance(world, min(now - last, LONGEST));
            last = now;
            screen.hold(isInHand && !world.freesMouse());
            screen.point(if (world.screens?.isOnButton() ?? false) Pointer.Hand else Pointer.Arrow);
            draw();
        }
        screen.hold(false);
    }

    // Dessine le monde, vu par la caméra du joueur.
    method draw() {
        let size = screen.size();
        front.begin(size[0], size[1]);
        play(world, view, front, screen.scale(), 0, 0, size[0], size[1]);
        front.show();
    }

    // Garde ce que l'on voit dans un fichier .png.
    method photo(path: string) {
        front.photo(path);
        draw();
    }

    // Combien de millièmes de seconde prend une image, sans attendre l'écran.
    method(double) measure(images: int) {
        front.isUncapped = true;
        for (let i in 1..10) { screen.read(); draw(); }
        let start = clock();
        for (let i in 1..images) { screen.read(); advance(world, STEP); draw(); }
        return (clock() - start) / images * 1000;
    }
}

// Un jeu entier : cette scène, dans une fenêtre. C'est ce que fait main.gp. Avec « --photo vue.png », une seule image ; avec « --mesure », la vitesse.
// L'éditeur le lance avec « --editor scène », sans fenêtre, pour en montrer l'image dans la sienne ; et avec « --parts », pour connaître ses composants.
method(int) runGame(title: string, scene: string, args: string[], know: (World) => void) {
    let option = if (args.length > 0) args[0] else "";
    return guarded(() => {
        if (option == "--parts") { println(partsOf(know)); return 0; }
        if (option == "--editor" && args.length > 1) { Guest(args[1], know).run(); return 0; }
        let g = Game(title, 1280, 720, option != "");
        know(g.world);
        g.world.load(scene);
        match (option) {
            "" => g.run();
            "--photo" => { advance(g.world, 0.5); g.photo(if (args.length > 1) args[1] else "photo.png"); }
            "--mesure" => println("${g.cardName()} : ${g.measure(200)} ms par image");
            else => { eprintln("Je ne connais que --photo et --mesure."); return 1; }
        }
        for (let p in g.view.files.problems) { eprintln(p); }
        return 0;
    });
}

// Fait cela, ou dit ce qui l'en empêche : un code de fin pour main.
method(int) guarded(action: () => int) {
    try { return action(); }
    catch (e: EngineError) { eprintln(e.message); }
    catch (e: VulkanError) { eprintln(reasonOf(e)); }
    return 1;
}
