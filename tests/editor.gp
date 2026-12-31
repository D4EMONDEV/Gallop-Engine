// L'éditeur, essayé comme par quelqu'un : un robot clique, tire et tape dans une fenêtre que l'on ne voit pas.
import core;
import editor.editor;
import editor.project;
import maths.space;
import platform.input;
import platform.system;
import runtime.link;
import scene;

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
        let e = Editor(folder + "/", "Essai", true);
        ed = e;
        e.elapsed = 1 / 60.0;
        e.isLazy = true;
        e.edit = (path, line) => { };
        openIn(e);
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
    // Attend que cela arrive, en images de l'éditeur ; false si rien ne vient en dix secondes.
    method(bool) until(isDone: () => bool) {
        let end = clock() + 10;
        while (!isDone() && clock() < end) { wait(1); }
        return isDone();
    }
    // Joue, une fois le jeu construit, et jusqu'à ce qu'il ait donné ses premières images.
    method(bool) launch() { key(F5); return until(() => (ed.play?.images ?? 0) > 3); }
    // Attend que le jeu ait donné encore quelques images : il est parfois bien plus lent que l'éditeur.
    method(bool) follow(count: int) { let from = ed.play!.images; return until(() => ed.play!.images >= from + count); }
    // La vitesse du cube, un composant dont l'éditeur n'a pas la classe.
    method(double) speed() { return ed.world.dataOf(named("Cube").all().last())["speed"].toDouble() ?? -1; }
    method(string) journal() { return ed.journal(); }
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
        check(r.speed() == 90);
        r.click(1330, 524);
        r.type("45");
        r.key(13);
        check(r.speed() == 45);
        r.control('z');
        check(r.speed() == 90);
    });
}

test "jouer ne change pas la scène, et montre où en est le jeu" {
    robot(r => {
        let text = r.ed.world.toText();
        r.click(80, r.rowAt(1));
        check(r.launch() && r.ed.isRunning());
        check(r.until(() => r.named("Cube").turn.y > 30));
        // Régler pendant que l'on joue : le jeu en tient compte, et rien d'autre ne change.
        r.click(1330, 524);
        r.type("0");
        r.key(13);
        check(r.follow(3) && r.speed() == 0);
        let turn = r.named("Cube").turn.y;
        check(r.follow(5));
        check(r.named("Cube").turn.y == turn && turn > 30 && r.named("Cube").place == vec(0, 1, -2));
        if (let p = getEnv("PHOTO")) { r.photo(p); }
        r.key(F5);
        check(!r.ed.isRunning() && r.ed.world.toText() == text);
    });
}

test "pendant le jeu, sa caméra se quitte et ses objets se choisissent, s'ajoutent et s'effacent" {
    robot(r => {
        check(r.launch());
        r.click(870, 21);                                                   // « Vue du joueur »
        check(!r.ed.stage.isGame);
        let at = r.ed.stage.camera.onImage(vec(0, 1, -2), 870, 624)!;
        r.click(250 + at.x, 42 + at.y);
        check(r.until(() => r.ed.chosen().map(e => e.name) == ["Cube"]));
        r.control('d');
        check(r.names() == "Sol, Cube, Cube, Joueur" && r.ed.chosen()[0].id < 0);
        check(r.follow(5));
        check(r.ed.chosen()[0].turn.y > 0);                                 // la copie tourne : elle est donc bien dans le jeu
        r.key(DELETE);
        check(r.follow(5) && r.names() == "Sol, Cube, Joueur");
        r.key(F5);
        check(r.names() == "Sol, Cube, Joueur" && r.ed.journal() == "");
    });
}

test "une faute du jeu n'arrête que lui, une boucle sans fin aussi, et le journal les montre" {
    robot(r => {
        let source = r.folder + "/spin.gp";
        let right = readFile(source)!;
        var later = 5;
        // Change le jeu, et attend qu'il soit reconstruit.
        let become = (line: string) => {
            writeFile(source, right.replace("entity().turn.y += speed * seconds;", line));
            setFileDate(source, now().addSeconds(later));
            later += 5;
        };
        become("say(\"un tour\"); println([1, 2][int(speed)]);");
        r.key(F5);
        check(r.until(() => r.journal().contains("Le jeu s'est arrêté sur cette faute")));
        check(r.journal().contains("un tour") && r.journal().contains("── spin.gp:8\n") && r.journal().contains("La place 90 n'existe pas"));
        check(!r.ed.isRunning() && r.names() == "Sol, Cube, Joueur");
        become("while (true) { }");
        r.key(F5);
        check(r.until(() => r.ed.isRunning()));
        r.wait(20);
        check(r.ed.isRunning() && r.ed.play!.images == 0);                  // l'éditeur continue
        r.key(F5);
        check(!r.ed.isRunning());
        // Et si c'est l'éditeur qui s'en va, le jeu ne reste pas à tourner tout seul : une demande, puis plus personne.
        if (!onWindows()) {
            writeFile(r.folder + "/.engine/ask", toJson(Ask { number: 1, memory: "", size: 0, width: 64, height: 64, scale: 1, seconds: 0.1 }) + "\n");
            check(runProgram("sh", ["-c", "cd \"$1\" && timeout -s KILL 5 .engine/game --editor .engine/play.json < .engine/ask", "sh", r.folder]) == 0);
        }
        become("entity().turn.y += sped * seconds;");
        r.key(F5);
        check(r.until(() => r.journal().contains("« sped »")) && !r.ed.isRunning());
        become("entity().turn.y += speed * seconds;");
        check(r.launch());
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

test "un champ ajouté à un composant arrive dans l'éditeur, qui n'a rien perdu" {
    robot(r => {
        r.click(80, r.rowAt(1));
        r.drag(1270, 121, 1320, 121);
        r.click(1330, 524);
        r.type("45");
        r.key(13);
        let source = r.folder + "/spin.gp";
        writeFile(source, readFile(source)!.replace("var speed: double = 90; ", "var height: double = 2.5;\n    var speed: double = 90; "));
        setFileDate(source, now().addSeconds(5));
        let part = () => r.ed.world.dataOf(r.named("Cube").all().last());
        check(r.until(() => part().fields()["height"] != null));
        check(toJson(part()) == "{\"isActive\":true,\"height\":2.5,\"speed\":45.0}");
        check(r.named("Cube").place.x == 1 && r.ed.isChosen(r.named("Cube")) && r.ed.guide.field("Spin", "height")!.type == "double");
        r.control('z');
        check(toJson(part()) == "{\"isActive\":true,\"height\":2.5,\"speed\":90}");
    });
}

test "l'éditeur reprend où il en était, même s'il s'est arrêté sans enregistrer" {
    robot(r => {
        r.click(80, r.rowAt(1));
        r.drag(1270, 121, 1320, 121);
        r.ed.stage.camera.yaw = 12;
        r.ed.keep(true);
        let again = Robot(r.folder);
        check(again.named("Cube").place.x == 1 && again.ed.isChosen(again.named("Cube")) && again.ed.stage.camera.yaw == 12);
        check(again.journal().contains("sans enregistrer"));
        again.control('s');
        again.ed.keep(false);
        let last = Robot(r.folder);
        check(last.named("Cube").place.x == 1 && last.ed.stage.camera.yaw == 12 && !last.journal().contains("sans enregistrer"));
    });
}
