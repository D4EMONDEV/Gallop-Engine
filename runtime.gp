// Jouer : une fenêtre, un monde, et une image après l'autre.
//
//     import engine.runtime;
//
//     method main() {
//         let g = Game("Mon jeu", 1280, 720, false);
//         g.world.load("scenes/depart.scene");
//         g.run();
//     }
//
// Un jeu fait avec l'éditeur se contente de runGame, qui lit sa fenêtre et sa première scène dans projet.blocks.
import audio;
import core;
import native.vulkan;
import platform.controls;
import platform.input;
import platform.screen;
import platform.shipped;
import platform.system;
import render.front;
import render.vulkan.device;
import runtime.guest;
import runtime.kinds;
import runtime.play;
import runtime.view;
import saves;
import scene;
import settings;

private let LONGEST = 0.1;                  // au-delà, le jeu s'était arrêté : il reprend où il en était

class Game {
    let world: World;
    let screen: Screen;
    let front: Front;
    let view: View;
    private let isHidden: bool;
    private var shown: WindowSettings;      // la fenêtre telle qu'elle est
    private var due: double = 0;            // quand montrer l'image suivante, si leur nombre est limité

    // `isHidden` dessine sans rien montrer, même sans écran : pour les essais et les photos.
    constructor(title: string, width: int, height: int, isHidden: bool) {
        let s = Screen(title, width, height, isHidden);
        screen = s;
        this.isHidden = isHidden;
        let f = Front(instance => s.surface(instance));
        front = f;
        let v = View(f);
        view = v;
        s.input.use(readControls(CONTROLS_FILE));
        world = newWorld(s.input, v.files);
        shown = WindowSettings { width: width, height: height };
        world.window = shown;
        if (isHidden && world.sounds is Mixer(m)) { m.isMuted = true; }
    }

    method(string) cardName() { return front.card.name; }
    method rename(title: string) { screen.rename(title); }

    // Commence avec ces réglages.
    method use(p: ProjectSettings) {
        world.use(p);
        if (p.icon != "" && !isHidden) { if (let i = view.files.image(p.icon)) { screen.badge(i); } }
        follow();
    }

    // La fenêtre devient ce que demandent les réglages du monde : le jeu vient peut-être d'en changer.
    private method follow() {
        front.isUncapped = !world.graphics.hasVsync;
        let w = world.window;
        if (w == shown || isHidden) { return; }
        if (w.isResizable != shown.isResizable) { screen.loosen(w.isResizable); }
        if (w.width != shown.width || w.height != shown.height) { screen.resize(max(w.width, 64), max(w.height, 64)); }
        if (w.isFullscreen != shown.isFullscreen) { screen.fill(w.isFullscreen); }
        shown = w;
    }

    // Attend, si les images viennent plus vite que le projet ne le veut.
    private method pace() {
        let most = world.graphics.maxFps;
        if (most <= 0) { return; }
        due = max(due + 1.0 / most, clock());       // une image en retard ne fait pas courir les suivantes
        while (true) {
            let left = due - clock();
            if (left <= 0) { return; }
            if (left > 0.002) { sleep(left - 0.0015); }         // l'ordinateur ne se réveille pas à l'instant dit : la fin se guette
        }
    }
    method quit() { screen.isOpen = false; }

    // Joue jusqu'à ce que la fenêtre se ferme, ou que le jeu le demande. Échap rend la souris, puis ferme, sauf si le jeu a un menu ; un clic la reprend ;
    // F11 remplit l'écran. La souris se voit tant qu'il y a un bouton à cliquer.
    method run() {
        var isInHand = true;
        var last = clock();
        follow();                           // le joueur a pu choisir le plein écran la dernière fois
        draw();                             // les boutons ont leur place avant le premier clic
        while (screen.isOpen && !world.isOver) {
            screen.read();
            let input = world.input;
            if (input.wasPressed(Key.Escape) && !world.keepsEscape()) { if (isInHand && !world.freesMouse()) { isInHand = false; } else { quit(); } }
            if (input.wasClicked(MouseButton.Left)) { isInHand = true; }
            if (input.wasPressed(Key.F11)) { world.window.isFullscreen = !world.window.isFullscreen; world.keepSetting(GameSetting.Fullscreen); }
            let now = clock();
            advance(world, min(now - last, LONGEST));
            last = now;
            screen.hold(isInHand && !world.freesMouse());
            screen.point(world.screens?.pointer() ?? Pointer.Arrow);
            screen.ask(world.screens?.isTyping() ?? false);
            follow();
            draw();
            pace();
        }
        screen.hold(false);
        world.finish();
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
        world.graphics.hasVsync = false;
        front.isUncapped = true;
        for (let i in 1..10) { screen.read(); draw(); }
        let start = clock();
        for (let i in 1..images) { screen.read(); advance(world, STEP); draw(); }
        return (clock() - start) / images * 1000;
    }
}

// Un jeu entier, tel que le dit projet.blocks : son nom, sa fenêtre, et sa première scène. C'est ce que fait main.gp. Avec « --photo vue.png », une seule
// image ; avec « --mesure », la vitesse. Avec le chemin d'une scène, il commence par elle : « gallop run -- scenes/essai.scene ».
// L'éditeur le lance avec « --editor scène », sans fenêtre, pour en montrer l'image dans la sienne ; et avec « --parts », pour connaître ses composants.
method(int) runGame(args: string[], know: (World) => void) { return runGame("", "", args, know); }

// De même. `title` et `scene` servent si projet.blocks ne les dit pas.
method(int) runGame(title: string, scene: string, args: string[], know: (World) => void) {
    let option = if (args.length > 0) args[0] else "";
    let isPlayed = option == "" || option.endsWith(".scene");
    var isShipped = false;
    var name = title;
    let problem = problemOf(() => {
        if (option == "--parts") { println(partsOf(know)); return; }
        if (option == "--editor" && args.length > 1) { Guest(args[1], know).run(); return; }
        // Un jeu livré a ses fichiers à côté de lui : voir platform/shipped.gp.
        let photo = wholePath(if (args.length > 1) args[1] else "photo.png");
        let data = programFolder() + DATA;
        if (fileExists(data + PROJECT_FILE)) { isShipped = enter(data); }
        let p = readProject(PROJECT_FILE);
        name = if (p.name != "") p.name else if (title != "") title else "Sans nom";
        let first = if (option.endsWith(".scene")) option else if (p.scene != "") p.scene else scene;
        if (first == "") { throw EngineError { message: "ce jeu n'a pas de première scène : choisis-la dans l'éditeur, par « Projet, Réglages du projet »" }; }
        let g = Game(name, max(p.window.width, 64), max(p.window.height, 64), !isPlayed);
        know(g.world);
        g.use(p);
        // Une photo ne dépend pas de ce que l'on a joué, et n'y change rien.
        g.world.saves = Saves { folder: if (!isPlayed) createTempFolder()! + "/" else if (isShipped) savesFolder(if (p.saves != "") p.saves else name) else TRIALS };
        g.world.recallSettings();
        g.world.load(first);
        match (option) {
            "--photo" => { advance(g.world, 0.5); g.photo(photo); }
            "--mesure" => println("${g.cardName()} : ${g.measure(200)} ms par image");
            else => { if (!isPlayed) { throw EngineError { message: "je ne connais que --photo, --mesure et le chemin d'une scène" }; } g.run(); }
        }
        for (let p in g.view.files.problems) { eprintln(p); }
    });
    if (problem == null) { return 0; }
    eprintln(problem);
    if (isShipped && isPlayed) { complain(name, problem); }
    return 1;
}
private method(string) wholePath(path: string) { return if (isWholePath(path)) path else "${fullPath(".") ?? "."}/${path}"; }

// Fait cela, et rend ce qui l'en a empêché ; null si tout va bien.
private method(string?) problemOf(action: () => void) {
    try { action(); return null; }
    catch (e: EngineError) { return e.message; }
    catch (e: VulkanError) { return reasonOf(e); }
}

// Fait cela, ou dit ce qui l'en empêche : un code de fin pour main.
method(int) guarded(action: () => int) {
    var code = 1;
    let problem = problemOf(() => { code = action(); });
    if (problem != null) { eprintln(problem); }
    return code;
}
