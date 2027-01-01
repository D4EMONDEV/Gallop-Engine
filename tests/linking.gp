// Relier des objets dans l'éditeur : choisir celui qu'un composant désigne, brancher un signal, et poser une scène dans une autre.
import core;
import editor.project;
import links;
import maths.space;
import platform.input;
import tests.robot;

private let DOOR = """
    import engine;

    // Une porte, qui s'ouvre toute seule.
    class Door extends Component {
        var delay: double = 0.1;                // en secondes
        let opened: Signal = Signal { };
        let pushed: SignalOf<double> = SignalOf<double> { };
        override method start() { after(delay, () => { opened.send(); pushed.send(30); }); }
    }
    """;
private let ALARM = """
    import engine;
    import door;

    class Alarm extends Component {
        var door: Door? = null;                 // celle qu'elle surveille
        var target: Entity? = null;
        let friends: Entity[] = [];
        // Se dresse.
        method ring() { entity().position.y = 5; }
        method lean(angle: double) { entity().rotation.y = angle + friends.length + (if (door?.entity().name == "Porte" && target?.name == "Cube") 100 else 0); }
    }
    """;

// Un jeu avec une porte et une cloche, déjà construit : l'éditeur sait ainsi ce que contiennent ces classes.
private method house(action: (Robot) => void) {
    let folder = createTempFolder()! + "/jeu";
    createProject(folder);
    writeFile(folder + "/door.gp", DOOR);
    writeFile(folder + "/alarm.gp", ALARM);
    if (build(folder) != 0) { throw EngineError { message: readFile(folder + "/.engine/build.txt") ?? "" }; }
    let scene = folder + "/scenes/depart.scene";
    writeFile(scene, readFile(scene)! + "entity 10 \"Porte\" {\n    position = 2, 1, 0\n    Door { }\n}\nentity 11 \"Cloche\" {\n    position = -2, 1, 0\n    Alarm { }\n}\n");
    action(Robot(folder));
}
private method(Json) alarm(r: Robot) { return r.ed.world.dataOf(r.named("Cloche").all()[0]); }

// Ouvre la recherche par ce bouton, tape ces mots, et prend le premier trouvé.
private method pick(r: Robot, button: string, words: string) {
    r.tap(button);
    r.type(words);
    r.wait(1);
    r.key(13);
}

test "choisir dans l'éditeur l'objet qu'un composant désigne, et brancher un signal" {
    house(r => {
        r.tap("object Cloche");
        check(r.ed.chosen().map(e => e.name) == ["Cloche"]);
        // Par la recherche : elle ne montre que les objets qui ont une Door.
        r.tap("0 door");
        check(r.sees("found Porte") && !r.sees("found Cube"));
        r.key(13);
        check(refIn(alarm(r)["door"]) == 10 && !r.ed.ui.hasPopup());
        // En tirant l'objet de la liste : celui que l'on réglait reste choisi.
        r.bring("object Cube", "0 target", 0.5);
        check(refIn(alarm(r)["target"]) == r.named("Cube").id && r.ed.chosen().map(e => e.name) == ["Cloche"]);
        r.bring("object Cube", "0 door", 0.5);
        check(refIn(alarm(r)["door"]) == 10 && r.journal().contains("« Cube » n'a pas de Door"));
        // Une liste, avec puis sans.
        pick(r, "plus 0 friends", "sol");
        pick(r, "plus 0 friends", "jou");
        check(alarm(r)["friends"].items().length == 2);
        r.tap("none 0 friends 0");
        check(alarm(r)["friends"].items().map(v => refIn(v)) == [r.named("Joueur").id]);
        // Ne plus désigner personne, et annuler.
        r.tap("none 0 door");
        check(alarm(r)["door"] is Null);
        r.control('z');
        check(refIn(alarm(r)["door"]) == 10);
        // Le signal : ce qui reçoit un nombre ne se propose qu'à celui qui en apporte un.
        r.tap("object Porte");
        r.tap("plus 0 opened");
        check(r.sees("found Cloche : Alarm.ring") && !r.sees("found Cloche : Alarm.lean"));
        r.key(13);
        pick(r, "plus 0 pushed", "lean");
        let data = () => r.ed.world.dataOf(r.named("Porte").all()[0]);
        check(data()["opened"]["calls"].items().map(v => v.text()!) == ["11 Alarm.ring"] && data()["pushed"]["calls"].items().map(v => v.text()!) == ["11 Alarm.lean"]);
        if (let p = getEnv("PHOTO")) { r.photo(p); }
        // Enregistré, puis rouvert ; et le jeu fait tout cela.
        r.control('s');
        let text = readFile(r.folder + "/scenes/depart.scene")!;
        check(text.contains("door { entity = 10 }") && text.contains("calls = [\"11 Alarm.ring\"]"));
        r.tap("object Cloche");
        check(r.launch());
        check(r.until(() => r.named("Cloche").position.y == 5 && r.named("Cloche").rotation.y == 131));
        check(refIn(alarm(r)["door"]) == 10);
        // Rien n'a changé en route dans ce que le jeu dit d'un composant neuf.
        let parts = readFile(r.folder + "/.engine/parts.blocks")!;
        check(parts.contains("door = null") && parts.contains("opened"));
        r.key(F5);
        // Sans la cloche, le signal le montre ; un clic sur la croix l'oublie.
        r.tap("object Cloche");
        r.key(DELETE);
        r.tap("object Porte");
        check(data()["opened"]["calls"].items().length == 1);
        r.tap("none 0 opened 0");
        check(data()["opened"]["calls"].items().length == 0);
    });
}

test "poser une scène dans une autre, la régler, et lui donner ses réglages" {
    robot(r => {
        createFolder(r.folder + "/scenes");
        writeFile(r.folder + "/scenes/rue.scene", "scene 1\nsky { fog = 0.01 }\nentity 1 \"Mur\" {\n    position = 3, 0, 0\n    Shape { }\n}\nentity 2 \"Banc\" {\n    Shape { }\n}\n");
        r.ed.look();
        r.wait(2);
        r.ed.dropFile("scenes/rue.scene", null);
        r.wait(1);
        let e = r.named("rue");
        check(e.template == "scenes/rue.scene" && e.children().length == 2 && r.ed.chosen() == [e] && r.sees("object rue") && !r.sees("object Mur"));
        check(r.sees("Ouvrir la scène"));
        // Le mur, réglé ici, puis donné à la scène.
        r.tap("fold rue");
        r.tap("object Mur");
        r.tap("position 1");
        r.type("4");
        r.key(13);
        r.ed.teach(r.named("rue"));
        check(r.named("Mur").position == vec(3, 4, 0));
        let text = readFile(r.folder + "/scenes/rue.scene")!;
        check(text.contains("position = 3, 4, 0") && text.contains("fog = 0.01") && !text.contains("\"rue\""));
        // Ouverte et enregistrée, elle change aussi là où elle est posée.
        r.control('s');
        r.ed.openDoc("scenes/rue.scene");
        r.wait(1);
        check(r.names() == "Mur, Banc");
        r.named("Banc").name = "Banquette";
        r.ed.touch("Renommer");
        r.control('s');
        // Elle ne se pose pas dans elle-même, ni dans une scène qu'elle contient.
        r.ed.dropFile("scenes/depart.scene", null);
        r.wait(1);
        check(r.names() == "Mur, Banquette" && r.journal().contains("« rue » y serait dans « rue »"));
        r.ed.openDoc("scenes/depart.scene");
        r.wait(1);
        check(r.names().contains("Banquette"));
        r.ed.dropFile("scenes/depart.scene", null);
        r.wait(1);
        check(r.journal().contains("« depart » y serait dans « depart »") && r.ed.world.all().filter(x => x.template == "scenes/depart.scene").length == 0);
    });
}
