// Ce qu'un jeu garde d'une fois à l'autre, et ce qu'il fait quand on le ferme.
import core;
import editor.project;
import maths.space;
import platform.input;
import runtime.kinds;
import runtime.play;
import saves;
import scene;
import tests.robot;

private class Diary extends Component {
    let days: string[] = [];
    override method start() { days.push("start"); }
    override method beforeQuit() { days.push("quit"); }
}

test "un jeu qui se ferme prévient ceux de ses composants qui ont commencé, et ceux de la scène" {
    let w = newWorld(Input { });
    let here = w.add("Journal", vec(0, 0, 0)).add(Diary { });
    let rules = w.scene().add(Diary { });
    let off = w.add("Éteint", vec(0, 0, 0)).add(Diary { isActive: false });
    let gone = w.add("Parti", vec(0, 0, 0)).add(Diary { });
    advance(w, 0.1);
    gone.entity().remove();
    advance(w, 0.1);
    w.finish();
    check(here.days == ["start", "quit"] && rules.days == ["start", "quit"] && off.days == [] && gone.days == ["start"]);
}

private let COUNTER = """
    import engine;

    // Compte combien de fois on a joué.
    class Visits extends Component {
        override method start() { say("visite \${world().saves.load<int>("visites") ?? 0}"); }
        override method beforeQuit() { world().saves.save("visites", (world().saves.load<int>("visites") ?? 0) + 1); println("à bientôt"); }
    }

    """;

test "dans l'éditeur, arrêter le jeu lui laisse enregistrer la partie, qui reste à part" {
    let folder = createTempFolder()! + "/jeu";
    createProject(folder);
    writeFile(folder + "/visits.gp", COUNTER);
    writeFile(folder + "/scenes/depart.scene", readFile(folder + "/scenes/depart.scene")! + "entity 9 \"Visites\" {\n    Visits { }\n}\n");
    let r = Robot(folder);
    r.tap("Projet");
    r.tap("menu Effacer les parties d'essai");      // rien à effacer : elle ne répond pas
    check(r.ed.ui.hasPopup());
    r.key(27);
    for (let i in 0..1) {
        check(r.launch());
        check(r.until(() => r.journal().contains("visite ${i}")));
        let p = r.ed.play!;
        r.ed.stop();
        check(!p.isRunning());                      // il est sorti de lui-même : l'éditeur ne l'a ni attendu pour rien, ni tué
        check(readFile(folder + "/.engine/saves/visites.blocks") == "value = ${i + 1}\n");
    }
    check(r.journal().contains("à bientôt"));
    r.wait(1);
    // La remise à zéro, comme chez un nouveau joueur.
    r.ed.discard = path => deleteWholeFolder(path);
    r.tap("Projet");
    r.tap("menu Effacer les parties d'essai");
    check(!r.ed.hasTrials() && !folderExists(folder + "/.engine/saves"));
    check(r.launch() && r.until(() => r.ed.play!.images > 5));
    r.ed.stop();
    check(readFile(folder + "/.engine/saves/visites.blocks") == "value = 1\n");
}

test "un jeu pris dans une boucle sans fin s'arrête quand même tout de suite" {
    let folder = createTempFolder()! + "/jeu";
    createProject(folder);
    writeFile(folder + "/stuck.gp", "import engine;\n\nclass Stuck extends Component {\n    override method beforeQuit() { while (true) { } }\n}\n");
    writeFile(folder + "/scenes/depart.scene", readFile(folder + "/scenes/depart.scene")! + "entity 9 \"Boucle\" {\n    Stuck { }\n}\n");
    let r = Robot(folder);
    check(r.launch());
    let t = clock();
    r.ed.stop();
    check(!r.ed.isRunning() && clock() - t < 1.5);
}
