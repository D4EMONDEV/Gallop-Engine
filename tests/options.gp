// Les réglages du projet : ce que le jeu en fait, et leur fenêtre dans l'éditeur.
import core;
import editor.project;
import maths.space;
import platform.input;
import platform.screen;
import runtime;
import runtime.kinds;
import runtime.play;
import scene;
import settings;
import tests.robot;
import ui;

private class Ticks extends Component {
    var count: int = 0;
    override method update(seconds: double) { count++; }
}

test "le monde commence avec les réglages du projet, et le nombre de pas par seconde en vient" {
    let w = newWorld(Input { });
    let t = w.add("Compteur", vec(0, 0, 0)).add(Ticks { });
    advance(w, 0.5);
    check(t.count == 30);
    w.use(ProjectSettings { physics: PhysicsSettings { gravity: 1.6, ticksPerSecond: 120 }, audio: AudioSettings { volume: 0.5 }, graphics: GraphicsSettings { maxFps: 60 } });
    check(w.gravity == 1.6 && w.volume == 0.5 && w.graphics.maxFps == 60);
    t.count = 0;
    advance(w, 0.5);
    check(t.count == 60);
}

// `paint` vient une fois par image, quand `update` vient à chaque pas.
private class Images extends Component {
    var count: int = 0;
    override method paint(hud: Hud) { count++; }
}
private class Leaver extends Component { override method start() { after(0.5, () => world().quit()); } }

test "la fenêtre prend la taille et l'icône qu'on lui donne" {
    let s = Screen("Essai", 200, 100, true);
    s.resize(320, 240);
    s.loosen(false);
    let icon = Canvas(16, 16);
    icon.rect(0, 0, 16, 16, Color.Red);
    let path = createTempFolder()! + "/icone.png";
    icon.save(path);
    s.badge(loadImage(path));
    s.read();
    check(s.size()[0] / s.scale() == 320 && s.size()[1] / s.scale() == 240);
}

test "un jeu ne dépasse pas le nombre d'images par seconde qu'on lui donne" {
    let g = Game("Essai", 64, 64, true);
    g.use(ProjectSettings { graphics: GraphicsSettings { hasVsync: false, maxFps: 50 } });
    g.world.add("Œil", vec(0, 0, 5)).add(Camera { });
    let t = g.world.add("Compteur", vec(0, 0, 0)).add(Images { });
    g.world.add("Fin", vec(0, 0, 0)).add(Leaver { });
    g.run();
    // Une demi-seconde : vingt-cinq images, qu'un ordinateur occupé peut rater, mais jamais dépasser.
    check(t.count > 5 && t.count <= 34);
}

test "régler le projet dans l'éditeur" {
    robot(r => {
        let saved = () => readProject("${r.folder}/${PROJECT_FILE}");
        check(saved().name == "jeu" && saved().scene == "scenes/depart.scene");
        r.tap("Projet");
        r.tap("menu Réglages du projet...");
        r.tap("name");
        r.control('a');
        r.type("Ma course");
        r.key(13);
        check(saved().name == "Ma course");
        // Ce que l'on règle se voit aussitôt dans la scène.
        r.ed.ui.reveal("settings", 600, 40, 300);
        r.wait(1);
        r.tap("graphics antialiasing");
        r.tap("menu FXAA");
        check(saved().graphics.antialiasing == Antialiasing.FXAA && r.ed.world.graphics.antialiasing == Antialiasing.FXAA);
        r.tap("back antialiasing");
        check(saved().graphics.antialiasing == Antialiasing.MSAA4);
        r.key(27);
        check(!r.ed.ui.hasPopup());
        // Une scène qui change de nom reste la première.
        r.ed.renameFile("scenes/depart.scene", "scenes/piste.scene");
        check(saved().scene == "scenes/piste.scene" && r.ed.options.scene == "scenes/piste.scene");
        // Écrit à la main, le fichier compte aussi, et une faute se dit.
        writeFile("${r.folder}/${PROJECT_FILE}", "graphics {\n    shadows = Beaucoup\n}\n");
        r.ed.look();
        r.wait(1);
        check(r.journal().contains(PROJECT_FILE));
    });
}

test "jouer depuis la première scène, avec la pesanteur du projet" {
    let folder = createTempFolder()! + "/jeu";
    createProject(folder);
    writeFile(folder + "/scenes/ciel.scene", "scene 1\n\nentity 1 \"Balle\" {\n    position = 0, 5, 0\n    Shape { form = Sphere }\n    RigidBody { }\n}\n");
    saveProject("${folder}/${PROJECT_FILE}", ProjectSettings { scene: "scenes/ciel.scene", physics: PhysicsSettings { gravity: 0 } });
    let r = Robot(folder);
    check(r.ed.scenePath() == "scenes/ciel.scene");         // l'éditeur s'ouvre aussi sur elle
    r.ed.openDoc("scenes/depart.scene");
    r.wait(1);
    r.tap("Projet");
    r.tap("menu Jouer depuis la première scène");
    check(r.until(() => (r.ed.play?.images ?? 0) > 3) && r.ed.scenePath() == "scenes/ciel.scene");
    r.ed.choose(r.named("Balle"), false);
    check(r.follow(20));
    check(r.named("Balle").position.y == 5);
    r.ed.stop();
}

test "un jeu d'avant les réglages garde le nom et la scène écrits dans main.gp" {
    let folder = createTempFolder()! + "/";
    writeFile(folder + "main.gp", "method(int) main(args: string[]) { return runGame(\"Vieux jeu\", \"scenes/salle.scene\", args, w => know(w)); }\n");
    check(optionsOf(folder).name == "Vieux jeu" && optionsOf(folder).scene == "scenes/salle.scene");
    saveProject(folder + PROJECT_FILE, ProjectSettings { name: "Nouveau nom" });
    check(optionsOf(folder).name == "Nouveau nom" && optionsOf(folder).scene == "scenes/salle.scene");
}
