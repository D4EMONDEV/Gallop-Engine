// L'éditeur, essayé comme par quelqu'un : un robot clique, tire et tape dans une fenêtre que l'on ne voit pas.
import core;
import editor.editor;
import editor.project;
import maths.space;
import platform.input;
import scene;

private class Spin extends Component {
    var speed: double = 90;
    override method update(seconds: double) { entity().turn.y += speed * seconds; }
}

private let CONTROL = 0x400000E0;
private let SHIFT = 0x400000E1;
private let F2 = 0x4000003B;
private let F5 = 0x4000003E;
private let DELETE = 127;

private class Robot {
    let ed: Editor;
    let folder: string;
    private var x: double = 0;
    private var y: double = 0;

    constructor(folder: string) {
        this.folder = folder;
        let e = Editor(folder + "/", "Essai", w => w.know<Spin>("Spin"), true);
        ed = e;
        e.elapsed = 1 / 60.0;
        e.edit = (path, line) => { };
        openIn(e, folder + "/");
        wait(2);
    }

    method step(act: (Input) => void) {
        let input = ed.screen.input;
        ed.screen.read();
        input.mouseX = x;
        input.mouseY = y;
        act(input);
        ed.frame();
    }
    method wait(count: int) { for (let i in 1..count) { step(i => { }); } }
    method go(x: double, y: double) { this.x = x; this.y = y; wait(1); }
    method press(button: int, clicks: int) { step(i => { i.clicks = clicks; i.setButton(button, true); }); }
    method release(button: int) { step(i => i.setButton(button, false)); }
    method click(x: double, y: double) { go(x, y); press(1, 1); release(1); wait(1); }
    method rightClick(x: double, y: double) { go(x, y); press(3, 1); release(3); wait(1); }
    method drag(x: double, y: double, toX: double, toY: double) {
        go(x, y);
        press(1, 1);
        for (let k in 1..6) { go(x + (toX - x) * k / 6, y + (toY - y) * k / 6); }
        release(1);
        wait(1);
    }
    method type(text: string) { step(i => { i.typed = text; }); }
    method key(code: int) { step(i => i.setKey(code, 0, true, false)); step(i => i.setKey(code, 0, false, false)); }
    method with(holding: int, code: int) { step(i => i.setKey(holding, 0, true, false)); key(code); step(i => i.setKey(holding, 0, false, false)); }
    method control(letter: char) { with(CONTROL, int(letter)); }

    method(Entity) named(name: string) { return ed.world.find(name) ?? throw EngineError { message: "« ${name} » n'est pas dans la scène" }; }
    method(string) names() { return ed.world.all().map(e => e.name).join(", "); }
    // Le milieu de la ligne `row` de la liste des objets, à partir de 0.
    method(double) rowAt(row: int) { return 88 + row * 24.0; }
    // Pour regarder ce que voit le robot : r.photo("/tmp/vue.png").
    method photo(path: string) { ed.ui.front.photo(path); wait(1); }
}

private method robot(action: (Robot) => void) {
    let folder = createTempFolder()!;
    createProject(folder + "/jeu");
    action(Robot(folder + "/jeu"));
}

test "choisir, déplacer, annuler, refaire" {
    robot(r => {
        check(r.names() == "Sol, Cube, Joueur");
        r.click(80, r.rowAt(1));
        check(r.ed.chosen().map(e => e.name) == ["Cube"]);
        let id = r.named("Cube").id;
        let from = r.named("Cube").place;
        // La flèche rouge, à droite du cube.
        let k = r.ed.stage;
        let tip = k.camera.onImage(from.plus(vec(1, 0, 0)), 870, 624)!;
        r.drag(250 + tip.x, 42 + tip.y, 250 + tip.x + 60, 42 + tip.y + 18);
        let to = r.named("Cube").place;
        check(to.x > from.x + 0.5 && to.y == from.y && to.z == from.z);
        r.control('z');
        check(r.named("Cube").place == from && r.named("Cube").id == id && r.ed.isChosen(r.named("Cube")));
        r.control('y');
        check(r.named("Cube").place == to);
        // Un clic dans le vide ne garde rien.
        r.click(300, 60);
        check(r.ed.chosen().length == 0);
        // Un clic sur le cube le choisit.
        let at = k.camera.onImage(to, 870, 624)!;
        r.click(250 + at.x, 42 + at.y);
        check(r.ed.chosen().map(e => e.name) == ["Cube"]);
    });
}

test "renommer, dupliquer, effacer" {
    robot(r => {
        r.click(80, r.rowAt(1));
        r.key(F2);
        r.wait(2);
        r.type("Éléphant");
        r.key(13);
        check(r.names() == "Sol, Éléphant, Joueur");
        r.control('d');
        check(r.names() == "Sol, Éléphant, Éléphant, Joueur" && r.ed.chosen().length == 1);
        r.key(DELETE);
        check(r.names() == "Sol, Éléphant, Joueur" && r.ed.chosen().length == 0);
        r.control('z');
        r.control('z');
        r.control('z');
        check(r.names() == "Sol, Cube, Joueur");
        // Échap renonce à un nom.
        r.click(80, r.rowAt(1));
        r.key(F2);
        r.wait(2);
        r.type("Non");
        r.key(27);
        check(r.names() == "Sol, Cube, Joueur");
    });
}

test "ranger un objet dans un autre, sans qu'il bouge" {
    robot(r => {
        r.named("Sol").place = vec(3, 1, 0);
        r.named("Sol").turn = vec(0, 90, 0);
        r.wait(1);
        let from = r.named("Cube").worldPlace();
        r.drag(80, r.rowAt(1), 80, r.rowAt(0));
        check(r.named("Cube").parent() == r.named("Sol"));
        check(r.named("Cube").worldPlace().minus(from).length() < 1e-9);
        check(r.names() == "Sol, Cube, Joueur");
        // Et l'en ressortir, au-dessus du sol.
        r.drag(80, r.rowAt(1), 80, r.rowAt(0) - 10);
        check(r.names() == "Cube, Sol, Joueur" && r.named("Cube").parent() == null);
        check(r.named("Cube").worldPlace().minus(from).length() < 1e-9);
        // Un objet ne peut pas entrer dans ce qu'il porte.
        r.control('z');
        r.drag(80, r.rowAt(0), 80, r.rowAt(1));
        check(r.named("Sol").parent() == null && r.named("Cube").parent() == r.named("Sol"));
    });
}

test "régler un nombre, un choix et un composant du jeu" {
    robot(r => {
        r.click(80, r.rowAt(1));
        // La place selon x : la tirer, puis l'écrire.
        r.drag(1270, 121, 1320, 121);
        check(r.named("Cube").place.x == 1);
        r.click(1270, 121);
        r.type("2,5");
        r.key(13);
        check(r.named("Cube").place.x == 2.5);
        r.control('z');
        r.control('z');
        check(r.named("Cube").place.x == 0);
        // La forme : la liste s'ouvre dessous.
        r.click(1330, 250);
        check(r.ed.ui.hasPopup());
        r.click(1330, 250 + 14 + 2 + 4 + 36);
        check(r.named("Cube").get<Shape>()!.form == Form.Ball && !r.ed.ui.hasPopup());
        // Spin n'est connu que du jeu : sa vitesse est le seul champ de son cadre.
        check(r.named("Cube").get<Spin>()!.speed == 90);
        r.click(1330, 524);
        r.type("45");
        r.key(13);
        check(r.named("Cube").get<Spin>()!.speed == 45);
        r.control('z');
        check(r.named("Cube").get<Spin>()!.speed == 90);
    });
}

test "jouer ne change pas la scène" {
    robot(r => {
        let text = r.ed.world.toText();
        r.key(F5);
        check(r.ed.isRunning());
        r.wait(30);
        check(r.named("Cube").turn.y > 30);
        r.key(F5);
        check(!r.ed.isRunning() && r.ed.world.toText() == text);
    });
}

test "ajouter un objet, puis enregistrer et rouvrir" {
    robot(r => {
        r.click(228, 58);
        check(r.ed.ui.hasPopup());
        r.click(260, 88 + 24);                                              // « Boule »
        check(r.names() == "Sol, Cube, Joueur, Boule" && r.named("Boule").get<Shape>()!.form == Form.Ball);
        r.control('s');
        let again = Robot(r.folder);
        check(again.names() == "Sol, Cube, Joueur, Boule");
        check(again.ed.world.toText() == r.ed.world.toText());
    });
}

test "ajouter un projecteur, qui éclaire vers le bas ou du côté où on le tourne" {
    robot(r => {
        r.click(228, 58);
        r.click(260, 270);                                                  // « Projecteur »
        let e = r.named("Projecteur");
        let l = e.get<Lamp>()!;
        check(l.beam == 45 && l.hasShadows && e.place.y == 4 && l.way().minus(vec(0, -1, 0)).length() < 1e-9);
        e.turn = vec(90, 0, 0);
        check(l.way().minus(vec(0, 0, -1)).length() < 1e-9);
        r.wait(1);                                                          // et son faisceau se dessine
        if (let p = getEnv("PHOTO")) { r.photo(p); }
    });
}

test "demander un nom : créer, ou renoncer" {
    robot(r => {
        let file = r.folder + "/door.gp";
        r.click(1040, 681);                                                 // « Nouveau composant »
        check(r.ed.ui.hasPopup());
        r.type("door");
        r.click(860, 459);                                                  // « Annuler »
        check(!r.ed.ui.hasPopup() && !fileExists(file));
        r.click(1040, 681);
        r.type("door");
        r.key(13);
        check(!r.ed.ui.hasPopup() && (readFile(file) ?? "").contains("class Door extends Component"));
    });
}

test "une source changée relance l'éditeur, qui reprend où il en était" {
    robot(r => {
        r.click(80, r.rowAt(1));
        r.drag(1270, 121, 1320, 121);
        r.ed.stage.camera.yaw = 12;
        let source = r.folder + "/spin.gp";
        // Une faute, d'abord : l'éditeur reste, et le dit.
        let right = readFile(source)!;
        setFileDate(source, now());
        writeFile(source, right.replace("+= speed", "+= sped"));
        setFileDate(source, now().addSeconds(5));
        let end = clock() + 20;
        while (r.ed.code == 0 && clock() < end && !(readFile(r.folder + "/.engine/build.txt") ?? "").contains("sped")) { r.wait(1); sleep(0.01); }
        check(r.ed.code == 0 && (readFile(r.folder + "/.engine/build.txt") ?? "").contains("sped"));
        for (let i in 1..20) { r.wait(1); sleep(0.01); }
        writeFile(source, right.replace("90", "30"));
        setFileDate(source, now().addSeconds(10));
        while (r.ed.code == 0 && clock() < end) { r.wait(1); sleep(0.01); }
        check(r.ed.code == AGAIN);
        let again = Robot(r.folder);
        check(again.named("Cube").place.x == 1 && again.ed.isChosen(again.named("Cube")) && again.ed.stage.camera.yaw == 12);
    });
}
