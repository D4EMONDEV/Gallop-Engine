// Les jeux d'exemple, essayés dans l'éditeur comme par quelqu'un.
import asset.sound;
import links;
import maths.space;
import physics;
import platform.input;
import scene;
import tests.robot;
import widgets;

test "au chamboule-tout, une balle bien lancée fait tomber les boîtes" {
    sample("chamboule-tout", r => {
        let top = r.ed.world.all().filter(e => e.name == "Boîte").last();
        let from = top.worldPosition();
        check(from.y > 2.4 && r.ed.world.all().filter(e => e.name == "Boîte").length == 10);
        r.ed.choose(top, false);
        check(r.launch());
        check(r.follow(20));
        check(top.id == r.ed.chosen()[0].id && r.ed.chosen()[0].worldPosition().distance(from) < 0.02);  // la pile tient toute seule
        r.press(1, 1);
        check(r.follow(90));
        r.release(1);
        check(r.until(() => r.ed.chosen()[0].worldPosition().distance(from) > 0.5));
        check(r.until(() => r.ed.chosen()[0].worldPosition().y < 1));
        check(r.ed.isRunning() && r.journal() == "");
        let score = r.ed.world.dataOf(r.named("Score").all()[0]);
        check(refIn(score["thrower"]) == r.named("Joueur").id && score["won"]["calls"].items().length == 1);
    });
}

test "la première salle se joue" {
    sample("premiere-salle", r => {
        check(r.launch() && r.follow(20));
        check(r.ed.isRunning() && r.journal() == "");
    });
}

test "la voiture de l'exemple se conduit au clavier" {
    sample("conduite", r => {
        r.ed.choose(r.named("Voiture"), false);
        check(r.launch() && r.follow(20));
        let from = r.ed.chosen()[0].worldPosition();
        r.step(i => i.setKey(int('w'), 26, true, false));           // la touche en haut à gauche
        check(r.until(() => r.ed.chosen()[0].worldPosition().z < from.z - 15));
        check(abs(r.ed.chosen()[0].worldPosition().x - from.x) < 0.2);
        // La caméra la suit.
        r.ed.choose(r.named("Caméra"), false);
        check(r.until(() => r.ed.chosen()[0].worldPosition().z < from.z - 15));
        check(r.ed.isRunning() && r.journal() == "");
    });
}

test "le turbo de l'exemple pousse la voiture, se vide, et se remplit" {
    sample("conduite", r => {
        let bar = () => { r.ed.choose(r.named("Jauge du turbo"), false); r.follow(3); return r.ed.chosen()[0].get<ProgressBar>()!.value; };
        check(r.launch() && r.follow(20) && bar() == 1);
        r.ed.choose(r.named("Voiture"), false);
        r.follow(2);
        let from = r.ed.chosen()[0].worldPosition();
        // Majuscule, sans accélérer : il suffit à la faire avancer.
        r.step(i => i.setKey(0x400000E1, 225, true, false));
        check(r.until(() => r.ed.chosen()[0].worldPosition().z < from.z - 8));
        let used = bar();
        check(used < 0.7);
        r.step(i => i.setKey(0x400000E1, 225, false, false));
        check(r.until(() => r.ed.chosen()[0].get<ProgressBar>()!.value > used + 0.1) && r.journal() == "");
    });
}

test "un ballon dans le but compte, et l'écran de fin s'ouvre quand le temps est écoulé" {
    sample("conduite", r => {
        r.named("Ballon").position = vec(-30, 2, -78);
        r.named("Temps").get<Timer>()!.seconds = 1;
        r.ed.choose(r.named("Buts"), false);
        check(r.launch() && r.until(() => r.ed.chosen()[0].get<Counter>()!.value == 1));
        // Il a explosé : plus rien ne se voit de lui, jusqu'à ce qu'il revienne au milieu.
        r.ed.choose(r.named("Ballon"), false);
        check(r.until(() => !r.ed.chosen()[0].get<Shape>()!.isActive));
        check(r.until(() => r.ed.play!.freesMouse));
        r.ed.choose(r.named("Fin"), false);
        check(r.until(() => r.ed.chosen()[0].get<Menu>()!.isOpen) && !r.ed.screen.isHolding() && r.journal() == "");
        // C'est un record, gardé pour les fois suivantes.
        check(readFile(r.folder + "/.engine/saves/record.blocks") == "value = 1\n");
        r.ed.choose(r.named("Record"), false);
        check(r.until(() => r.ed.chosen()[0].get<Counter>()!.value == 1));
        // « Rejouer » remet tout au début.
        let a = r.ed.stage.place;
        let s = min(a.width / 1280, a.height / 720);
        r.go(a.x + a.width / 2, a.y + a.height / 2 + 30 * s);
        check(r.until(() => r.ed.play!.pointer == Pointer.Hand));
        r.press(1, 1);
        r.follow(2);
        r.release(1);
        check(r.until(() => !r.ed.play!.freesMouse) && r.ed.isRunning());
        r.ed.choose(r.named("Record"), false);
        check(r.until(() => r.ed.chosen()[0].get<Counter>()!.value == 1));
    });
}

test "le joueur règle la caméra de l'exemple dans ses options, et la retrouve ainsi" {
    sample("conduite", r => {
        createFolder(r.folder + "/.engine/saves/options");
        writeFile(r.folder + "/.engine/saves/options/caméra.blocks", "value = 12\n");
        r.ed.choose(r.named("Caméra"), false);
        let distance = () => r.ed.world.dataOf(r.ed.chosen()[0].all().last())["distance"].toDouble() ?? 0;
        check(r.launch() && r.until(() => distance() == 12) && r.journal() == "");
    });
}

test "dans le stade, la voiture monte au mur, passe au plafond, et redescend de l'autre côté" {
    sample("stade", r => {
        r.named("Ballon").position = vec(0, 1.5, 40);
        r.named("Voiture").position = vec(18, 0, 12);
        r.named("Voiture").rotation = vec(0, -90, 0);
        r.ed.choose(r.named("Voiture"), false);
        let at = () => r.ed.chosen()[0].worldPosition();
        check(r.launch());
        r.step(i => i.setKey(int('w'), 26, true, false));
        check(r.until(() => at().y > 9 && at().x > 44.5));
        check(r.until(() => at().y > 19.5 && at().x < 30));
        check(r.until(() => at().y < 9 && at().x < -44.5) && r.journal() == "");
    });
}

test "chaque but du stade compte pour l'autre camp, puis l'on remet en jeu" {
    for (let end in [-1.0, 1.0]) {
        sample("stade", r => {
            r.named("Ballon").position = vec(3, 3, end * 54);
            r.named("Ballon").get<RigidBody>()!.velocity = vec(0, 0, end * 25);
            r.named("Voiture").position = vec(20, 0, 20);
            r.ed.choose(r.named(if (end < 0) "Nos buts" else "Leurs buts"), false);
            check(r.launch() && r.until(() => r.ed.chosen()[0].get<Counter>()!.value == 1));
            r.ed.choose(r.named("Ballon"), false);
            check(r.until(() => !r.ed.chosen()[0].get<Shape>()!.isActive));
            check(r.until(() => r.ed.chosen()[0].get<Shape>()!.isActive && r.ed.chosen()[0].worldPosition().distance(vec(3, 3, end * 54)) < 2));
            r.ed.choose(r.named(if (end < 0) "Leurs buts" else "Nos buts"), false);
            r.follow(3);
            check(r.ed.chosen()[0].get<Counter>()!.value == 0 && r.journal() == "");
        });
    }
}

test "les sons des exemples se lisent tous" {
    for (let f in ["boite", "gagne", "lancer", "orgue"]) { check(readSound("samples/chamboule-tout/sons/${f}.ogg", true).strip(0)!.size > 1000); }
    for (let s in ["conduite", "stade"]) { for (let f in ["choc", "explosion", "moteur", "pneus", "turbo"]) { check(readSound("samples/${s}/sons/${f}.ogg", true).strip(0)!.size > 1000); } }
}
