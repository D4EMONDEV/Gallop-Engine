// Les éléments d'écran : leur place, les menus, les boutons, les compteurs et les chronomètres.
import core;
import maths.space;
import native.sdl;
import physics;
import platform.input;
import runtime.kinds;
import runtime.play;
import scene;
import ui;
import widgets;

// Un écran où une lettre fait la moitié de sa hauteur en largeur, et qui retient ce que l'on y écrit.
private class Paper {
    let texts: string[] = [];
    method(Hud) hud(scale: double, fromX: double, fromY: double) {
        return Hud { width: 1280, height: 720, scale: scale, fromX: fromX, fromY: fromY, write: (x, y, text, size, color, font) => { texts.push(text); }, measure: (text, size, font) => text.length * size / 2, tall: (size, font) => size,
            fill: (x, y, w, h, radius, color) => { }, edge: (x, y, w, h, radius, thickness, color) => { }, stroke: (x, y, a, b, thickness, color) => { }, paste: (file, x, y, w, h, color) => { },
            sizeOf: file => if (file == "coeur.png") [64.0, 32.0] else null };
    }
}
private class Bench {
    let input: Input = Input { };
    let world: World;
    let paper: Paper = Paper { };
    constructor() { world = newWorld(input); }
    method paint() { paper.texts.clear(); world.screens!.paint(world, paper.hud(1, 0, 0)); }
    // Une image du jeu : un pas, puis le dessin.
    method turn(act: (Input) => void) { input.forget(); act(input); advance(world, 1.0 / 60); paint(); }
    method rest() { turn(i => { }); }
    method press(spot: int) { turn(i => i.setKey(0, spot, true, false)); turn(i => i.setKey(0, spot, false, false)); }
    method pad(button: int) { turn(i => i.setPad(button, true)); turn(i => i.setPad(button, false)); }
    method go(x: double, y: double) { turn(i => { i.mouseX = x; i.mouseY = y; }); }
    method click(x: double, y: double) { go(x, y); turn(i => i.setButton(1, true)); turn(i => i.setButton(1, false)); }
}
private method(T) put<T>(w: World, parent: Entity?, name: string, part: T) { return w.add(name, vec(0, 0, 0), parent).add(part); }
private method(double[]) spot(w: Widget) { let r = w.rect(); return [r.x, r.y, r.width, r.height]; }
private class Ticker extends Component {
    var played: int = 0;
    var waited: int = 0;
    var jumps: int = 0;
    override method update(seconds: double) { played++; if (input().wasPressed("Sauter")) { jumps++; } }
    override method updatePaused(seconds: double) { waited++; }
}

test "un élément tient au coin, au bord ou au milieu de ce qui le porte" {
    let b = Bench();
    let corner = put(b.world, null, "Score", Widget { anchor: Anchor.TopRight, x: -20, y: 10, width: 200, height: 50 });
    let middle = put(b.world, null, "Titre", Widget { width: 400, height: 100, y: -60 });
    let veil = put(b.world, null, "Voile", Widget { });
    let band = put(b.world, null, "Bandeau", Widget { anchor: Anchor.Bottom, x: 30, y: -12, height: 40 });
    let inner = put(b.world, corner.entity(), "Dedans", Widget { anchor: Anchor.BottomLeft, x: 5, y: -5, width: 20, height: 20 });
    b.paint();
    check(spot(corner) == [1060, 10, 200, 50] && spot(middle) == [440, 250, 400, 100] && spot(veil) == [0, 0, 1280, 720]);
    check(spot(band) == [30, 668, 1220, 40] && spot(inner) == [1065, 35, 20, 20]);
    // Un objet sans élément d'écran, entre les deux, ne compte pas.
    let group = b.world.add("Dossier", vec(3, 2, 1), corner.entity());
    let deep = put(b.world, group, "Plus loin", Widget { width: 10, height: 10 });
    b.paint();
    check(spot(deep) == [1155, 30, 10, 10]);
}

test "sans taille, un élément prend celle de ce qu'il montre" {
    let b = Bench();
    let text = put(b.world, null, "Texte", Label { text: "Bonjour", size: 20 });
    let button = put(b.world, null, "Bouton", Button { text: "Jouer", size: 20 });
    let heart = put(b.world, null, "Coeur", Picture { file: "coeur.png" });
    let wide = put(b.world, null, "Grand coeur", Picture { file: "coeur.png", width: 128 });
    let lost = put(b.world, null, "Perdu", Picture { file: "rien.png", height: 50 });
    b.paint();
    check(spot(text) == [605, 350, 70, 20] && spot(button) == [595, 342, 90, 36]);
    check(spot(heart) == [608, 344, 64, 32] && spot(wide) == [576, 328, 128, 64] && spot(lost) == [615, 335, 50, 50]);
    check(b.paper.texts == ["Bonjour", "Bonjour", "Jouer"]);                 // l'ombre, puis le texte
    // Trop étroit, un texte passe à la ligne.
    text.text = "un deux trois quatre\ncinq";
    text.width = 100;
    text.hasShadow = false;
    b.paint();
    check(b.paper.texts == ["un deux", "trois", "quatre", "cinq", "Jouer"] && spot(text) == [590, 320, 100, 80]);
}

test "un panneau range ce qu'il porte" {
    let b = Bench();
    let p = put(b.world, null, "Panneau", Panel { width: 400, height: 300, layout: Layout.Column, gap: 10, padding: 20 });
    let one = put(b.world, p.entity(), "Un", Widget { width: 200, height: 40 });
    let two = put(b.world, p.entity(), "Deux", Widget { anchor: Anchor.Right, width: 100, height: 60, x: 999 });
    let three = put(b.world, p.entity(), "Trois", Widget { height: 30 });
    b.paint();
    // Au milieu : 150 de haut dans 260, à partir de 210 + 20.
    check(spot(p) == [440, 210, 400, 300] && spot(one) == [540, 285, 200, 40] && spot(two) == [720, 335, 100, 60] && spot(three) == [460, 405, 360, 30]);
    p.isCentered = false;
    two.hide();
    b.paint();
    check(spot(one) == [540, 230, 200, 40] && spot(three) == [460, 280, 360, 30]);
    // Ce qui n'a pas de hauteur prend ce qui reste.
    one.height = 0;
    b.paint();
    check(spot(one) == [540, 230, 200, 220] && spot(three)[1] == 460);
    p.layout = Layout.Row;
    one.width = 50;
    one.height = 50;
    three.width = 70;
    b.paint();
    check(spot(one) == [460, 335, 50, 50] && spot(three) == [520, 345, 70, 30]);
}

test "un clic choisit un bouton, s'il s'enfonce et se relâche dessus" {
    let b = Bench();
    let play = put(b.world, null, "Jouer", Button { width: 200, height: 50 });
    let other = put(b.world, null, "Autre", Button { width: 200, height: 50, y: 100 });
    var count = 0;
    play.clicked.connect(() => { count++; });
    b.rest();
    check(b.world.freesMouse());
    b.click(640, 360);
    check(count == 1);
    b.click(640, 300);
    check(count == 1);
    // On s'enfonce sur l'un et on relâche sur l'autre : rien.
    b.go(640, 360);
    b.turn(i => i.setButton(1, true));
    b.go(640, 460);
    b.turn(i => i.setButton(1, false));
    check(count == 1);
    play.isEnabled = false;
    b.click(640, 360);
    play.isEnabled = true;
    play.hide();
    b.click(640, 360);
    check(count == 1);
    other.hide();
    check(!b.world.freesMouse());
    // Un bouton dessiné devant un autre prend le clic.
    play.show();
    let above = put(b.world, null, "Devant", Button { width: 50, height: 50 });
    above.clicked.connect(() => { count += 10; });
    b.rest();
    b.click(640, 360);
    check(count == 11);
}

test "un clic tombe juste, quelle que soit la taille de la fenêtre" {
    let b = Bench();
    var count = 0;
    put(b.world, null, "Jouer", Button { anchor: Anchor.TopLeft, width: 100, height: 50 }).clicked.connect(() => { count++; });
    let paint = () => b.world.screens!.paint(b.world, b.paper.hud(2, 300, 100));
    let turn = (act: (Input) => void) => { b.input.forget(); act(b.input); advance(b.world, 1.0 / 60); paint(); };
    paint();
    for (let x in [490.0, 510.0, 290.0]) {
        turn(i => { i.mouseX = x; i.mouseY = 190; i.setButton(1, true); });
        turn(i => i.setButton(1, false));
    }
    check(count == 1);
}

test "au clavier et à la manette, on va d'un bouton à l'autre" {
    let b = Bench();
    let all = [0, 1, 2].map(k => put(b.world, null, "Bouton ${k}", Button { width: 200, height: 50, y: k * 70 - 70 }));
    let side = put(b.world, null, "À droite", Button { width: 100, height: 50, x: 300 });
    let said: string[] = [];
    for (let x in all + [side]) { x.clicked.connect(() => said.push(x.entity().name)); }
    b.rest();
    b.press(SDL_SCANCODE_RETURN);
    check(said.length == 0);                            // personne n'est choisi
    b.press(SDL_SCANCODE_DOWN);
    b.press(SDL_SCANCODE_RETURN);
    b.press(SDL_SCANCODE_S);
    b.press(SDL_SCANCODE_RETURN);
    b.press(SDL_SCANCODE_RIGHT);
    b.press(SDL_SCANCODE_RETURN);
    b.press(SDL_SCANCODE_LEFT);
    b.press(SDL_SCANCODE_DOWN);
    b.press(SDL_SCANCODE_DOWN);                         // au bout, on revient en haut
    b.press(SDL_SCANCODE_RETURN);
    check(said == ["Bouton 0", "Bouton 1", "À droite", "Bouton 0"]);
    said.clear();
    // À la manette ; et la souris reprend la main dès qu'elle bouge.
    b.pad(SDL_GAMEPAD_BUTTON_DPAD_DOWN);
    b.pad(SDL_GAMEPAD_BUTTON_SOUTH);
    check(said == ["Bouton 1"]);
    b.click(640, 430);
    b.press(SDL_SCANCODE_RETURN);
    check(said == ["Bouton 1", "Bouton 2"]);
    // Une direction que l'on tient avance, attend, puis recommence.
    b.turn(i => i.setKey(0, SDL_SCANCODE_UP, true, false));
    for (let k in 1..20) { b.rest(); }
    b.press(SDL_SCANCODE_RETURN);
    for (let k in 1..3) { b.rest(); }
    b.press(SDL_SCANCODE_RETURN);
    check(said == ["Bouton 1", "Bouton 2", "Bouton 1", "Bouton 0"]);
}

test "un menu s'ouvre, met le jeu en pause, et se referme" {
    let b = Bench();
    let t = b.world.add("Joueur", vec(0, 0, 0)).add(Ticker { });
    let box = b.world.add("Caisse", vec(0, 50, 0));
    box.add(RigidBody { shape: ColliderShape.Box });
    let m = put(b.world, null, "Pause", Menu { });
    let back = put(b.world, m.entity(), "Reprendre", Button { width: 200, height: 50, action: ButtonAction.CloseMenu });
    b.rest();
    check(t.played == 1 && !b.world.freesMouse() && !b.world.isStill());
    b.press(SDL_SCANCODE_ESCAPE);
    let high = box.position.y;
    check(m.isOpen && b.world.freesMouse() && b.world.isStill() && t.played == 1 && t.waited == 2);
    b.world.find("Joueur")!.get<Ticker>()!.after(0.01, () => { t.played += 100; });
    b.rest();
    check(box.position.y == high && t.played == 1);
    // Échap le referme ; et rien de ce que l'on fait dans le menu ne passe au joueur.
    b.press(SDL_SCANCODE_ESCAPE);
    check(!m.isOpen && !b.world.isStill());
    b.rest();
    check(t.played > 100 && box.position.y < high);
    b.pad(SDL_GAMEPAD_BUTTON_START);
    b.pad(SDL_GAMEPAD_BUTTON_SOUTH);                    // « Valider » sur « Reprendre » est aussi « Sauter »
    check(!m.isOpen && t.jumps == 0);
    b.pad(SDL_GAMEPAD_BUTTON_SOUTH);
    check(t.jumps == 1);
    b.press(SDL_SCANCODE_P);
    b.click(640, 360);
    check(!m.isOpen);
    // Un menu qui n'arrête pas le jeu ; et le retirer n'en laisse rien.
    m.pausesGame = false;
    m.open();
    check(!b.world.isStill());
    m.pausesGame = true;
    check(b.world.isStill());
    m.entity().remove();
    b.rest();
    b.rest();
    check(!b.world.isStill() && !b.world.freesMouse());
}

test "un menu dans un autre : seul celui de devant répond" {
    let b = Bench();
    let m = put(b.world, null, "Pause", Menu { width: 600, height: 600 });
    let back = put(b.world, m.entity(), "Réglages", Button { width: 300, height: 50 });
    let deep = put(b.world, m.entity(), "Menu des réglages", Menu { width: 400, height: 400, control: "" });
    let close = put(b.world, deep.entity(), "Fermer", Button { width: 100, height: 50, action: ButtonAction.CloseMenu });
    let other = put(b.world, null, "Dehors", Button { anchor: Anchor.TopLeft, width: 100, height: 50 });
    var outside = 0;
    other.clicked.connect(() => { outside++; });
    back.clicked.connect(() => deep.open());
    b.rest();
    b.click(50, 25);
    check(outside == 1);
    b.press(SDL_SCANCODE_ESCAPE);
    b.click(50, 25);
    check(outside == 1 && m.isOpen && !deep.isOpen);
    b.click(510, 360);
    check(deep.isOpen);
    b.click(510, 360);                                  // le bouton de derrière ne répond plus
    b.click(640, 360);
    check(!deep.isOpen && m.isOpen);
    deep.open();
    b.rest();
    b.press(SDL_SCANCODE_ESCAPE);
    check(!deep.isOpen && m.isOpen);
    b.press(SDL_SCANCODE_ESCAPE);
    check(!m.isOpen && !b.world.isStill());
}

test "un menu ouvert dès le début ne se ferme pas par mégarde" {
    let b = Bench();
    let m = put(b.world, null, "Accueil", Menu { isOpen: true, control: "", pausesGame: false });
    put(b.world, m.entity(), "Jouer", Button { action: ButtonAction.LoadScene });
    put(b.world, m.entity(), "Quitter", Button { y: 100, action: ButtonAction.Quit });
    let said: string[] = [];
    b.world.hear = s => said.push(s);
    b.rest();
    b.press(SDL_SCANCODE_ESCAPE);
    check(m.isOpen && b.world.freesMouse() && !b.world.isOver);
    b.press(SDL_SCANCODE_DOWN);
    b.press(SDL_SCANCODE_RETURN);
    check(said.length == 1 && said[0].contains("scène"));
    b.press(SDL_SCANCODE_DOWN);
    b.press(SDL_SCANCODE_RETURN);
    check(b.world.isOver);
}

test "un bouton ouvre une scène, ou recommence celle où l'on est" {
    let folder = createTempFolder()!;
    let home = newWorld(Input { });
    put(home, null, "Jouer", Button { width: 200, height: 50, action: ButtonAction.LoadScene, scene: "jeu.scene" });
    home.save(folder + "/accueil.scene");
    let game = newWorld(Input { });
    game.add("Joueur", vec(0, 1, 0));
    let m = put(game, null, "Pause", Menu { });
    put(game, m.entity(), "Recommencer", Button { width: 200, height: 50, action: ButtonAction.Restart });
    game.save(folder + "/jeu.scene");
    let b = Bench();
    b.world.folder = folder + "/";
    b.world.load(folder + "/accueil.scene");
    b.rest();
    b.click(640, 360);
    b.rest();
    check(b.world.find("Joueur") != null && !b.world.freesMouse());
    b.world.find("Joueur")!.position = vec(5, 5, 5);
    b.press(SDL_SCANCODE_ESCAPE);
    check(b.world.isStill());
    b.click(640, 360);
    b.rest();
    check(b.world.find("Joueur")!.position == vec(0, 1, 0) && !b.world.isStill());
}

test "un compteur compte, et un chronomètre dit quand c'est fini" {
    let b = Bench();
    let c = put(b.world, null, "Score", Counter { value: 2, prefix: "Score : ", suffix: " / 10", hasShadow: false });
    let t = put(b.world, null, "Temps", Timer { seconds: 2, hasShadow: false });
    var ends = 0;
    t.finished.connect(() => { ends++; });
    b.rest();
    check(b.paper.texts == ["Score : 2 / 10", "0:02"]);
    c.add();
    c.add(4);
    for (let i in 1..60) { b.rest(); }
    check(b.paper.texts == ["Score : 7 / 10", "0:01"] && ends == 0);
    for (let i in 1..90) { b.rest(); }
    check(b.paper.texts[1] == "0:00" && ends == 1 && !t.isRunning);
    c.reset();
    t.reset();
    t.seconds = 3725;
    c.value = -1.255;
    c.decimals = 2;
    b.paint();
    check(b.paper.texts == ["Score : -1,26 / 10", "1:02:05"] || b.paper.texts == ["Score : -1,25 / 10", "1:02:05"]);
    t.hasTenths = true;
    t.seconds = 9.5;
    c.decimals = 0;
    c.reset();
    b.paint();
    check(b.paper.texts == ["Score : 2 / 10", "0:09,5"]);
    // En montant, sans fin.
    t.isCountdown = false;
    t.hasTenths = false;
    t.seconds = 0;
    t.run();
    for (let i in 1..150) { b.rest(); }
    check(b.paper.texts[1] == "0:02" && ends == 1 && t.isRunning);
}

test "les éléments d'écran se branchent entre eux dans la scène, et s'enregistrent avec elle" {
    let b = Bench();
    let c = put(b.world, null, "Score", Counter { });
    let m = put(b.world, null, "Fini", Menu { control: "", layout: Layout.Column });
    let p = put(b.world, null, "Plus", Button { width: 200, height: 50 });
    p.clicked.calls.push("${c.entity().id} Counter.add");
    let t = put(b.world, null, "Temps", Timer { seconds: 0.5 });
    t.finished.calls.push("${m.entity().id} Menu.open");
    t.finished.calls.push("${p.entity().id} Button.hide");
    let text = b.world.toText();
    b.world.fromText(text);
    check(b.world.toText() == text && text.contains("layout = Column"));
    b.rest();
    b.click(640, 360);
    check(b.world.find("Score")!.get<Counter>()!.value == 1);
    for (let i in 1..40) { b.rest(); }
    check(b.world.find("Fini")!.get<Menu>()!.isOpen && b.world.isStill() && !b.world.find("Plus")!.get<Button>()!.isActive);
}
