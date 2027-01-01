// L'éditeur, essayé comme par quelqu'un : assembler une scène, la régler, l'enregistrer, et ranger les panneaux. Pour le jeu qui tourne : playing.gp.
import editor.docks;
import editor.effects;
import maths.space;
import particles;
import scene;
import tests.robot;
import vehicle;

test "choisir, déplacer, annuler, refaire" {
    robot(r => {
        check(r.names() == "Sol, Cube, Joueur");
        r.tap("object Cube");
        check(r.ed.chosen().map(e => e.name) == ["Cube"]);
        let id = r.named("Cube").id;
        let from = r.named("Cube").position;
        // La flèche rouge, à droite du cube.
        let tip = r.seen(from.plus(vec(1, 0, 0)));
        r.drag(tip.x, tip.y, tip.x + 60, tip.y + 18);
        let to = r.named("Cube").position;
        check(to.x > from.x + 0.5 && to.y == from.y && to.z == from.z);
        r.control('z');
        check(r.named("Cube").position == from && r.named("Cube").id == id && r.ed.isChosen(r.named("Cube")));
        r.control('y');
        check(r.named("Cube").position == to);
        // Un clic dans le vide ne garde rien.
        r.click(r.ed.stage.place.x + 80, r.ed.stage.place.y + 20);
        check(r.ed.chosen().length == 0);
        // Un clic sur le cube le choisit.
        let at = r.seen(to);
        r.click(at.x, at.y);
        check(r.ed.chosen().map(e => e.name) == ["Cube"]);
    });
}

test "renommer, dupliquer, effacer" {
    robot(r => {
        r.tap("object Cube");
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
        r.tap("object Cube");
        r.key(F2);
        r.wait(2);
        r.type("Non");
        r.key(27);
        check(r.names() == "Sol, Cube, Joueur");
    });
}

test "ranger un objet dans un autre, sans qu'il bouge" {
    robot(r => {
        r.named("Sol").position = vec(3, 1, 0);
        r.named("Sol").rotation = vec(0, 90, 0);
        r.wait(1);
        let from = r.named("Cube").worldPosition();
        r.bring("object Cube", "object Sol", 0.5);
        check(r.named("Cube").parent() == r.named("Sol"));
        check(r.named("Cube").worldPosition().minus(from).length() < 1e-9);
        check(r.names() == "Sol, Cube, Joueur");
        // Et l'en ressortir, au-dessus du sol.
        r.bring("object Cube", "object Sol", 0.1);
        check(r.names() == "Cube, Sol, Joueur" && r.named("Cube").parent() == null);
        check(r.named("Cube").worldPosition().minus(from).length() < 1e-9);
        // Un objet ne peut pas entrer dans ce qu'il porte.
        r.control('z');
        r.bring("object Sol", "object Cube", 0.5);
        check(r.named("Sol").parent() == null && r.named("Cube").parent() == r.named("Sol"));
    });
}

test "régler un nombre, un choix et un composant du jeu" {
    robot(r => {
        r.tap("object Cube");
        // La place selon x : la tirer, puis l'écrire.
        r.pull("position 0", 50, 0);
        check(r.named("Cube").position.x == 1);
        r.tap("position 0");
        r.type("2,5");
        r.key(13);
        check(r.named("Cube").position.x == 2.5);
        r.control('z');
        r.control('z');
        check(r.named("Cube").position.x == 0);
        // La forme : la liste s'ouvre dessous.
        r.tap("0 form");
        check(r.ed.ui.hasPopup());
        r.tap("menu Boule");
        check(r.named("Cube").get<Shape>()!.form == Form.Sphere && !r.ed.ui.hasPopup());
        // Spin n'est connu que du jeu : sa vitesse est le seul champ de son cadre.
        check(r.speed() == 90);
        r.tap("1 speed");
        r.type("45");
        r.key(13);
        check(r.speed() == 45);
        r.control('z');
        check(r.speed() == 90);
    });
}

test "ajouter un objet, puis enregistrer et rouvrir" {
    robot(r => {
        r.tap("Ajouter un objet");
        check(r.ed.ui.hasPopup());
        r.tap("menu Boule");
        check(r.names() == "Sol, Cube, Joueur, Boule" && r.named("Boule").get<Shape>()!.form == Form.Sphere);
        r.control('s');
        let again = Robot(r.folder);
        check(again.names() == "Sol, Cube, Joueur, Boule");
        check(again.ed.world.toText() == r.ed.world.toText());
    });
}

test "ajouter un projecteur, qui éclaire vers le bas ou du côté où on le tourne" {
    robot(r => {
        r.tap("Ajouter un objet");
        r.tap("menu Projecteur");
        let e = r.named("Projecteur");
        let l = e.get<Light>()!;
        check(l.spotAngle == 45 && l.hasShadows && e.position.y == 4 && l.way().minus(vec(0, -1, 0)).length() < 1e-9);
        e.rotation = vec(90, 0, 0);
        check(l.way().minus(vec(0, 0, -1)).length() < 1e-9);
        r.wait(1);                                                          // et son faisceau se dessine
        if (let p = getEnv("PHOTO")) { r.photo(p); }
    });
}

test "demander un nom : créer, ou renoncer" {
    robot(r => {
        // Un nom que Windows ou Linux refuserait n'est pas pris.
        r.tap("Nouvelle scène");
        r.type("a/b");
        r.key(13);
        check(r.journal().contains("ne peut pas nommer un fichier") && r.ed.docs.length == 1);
        r.tap("tab Fichiers");
        let file = r.folder + "/door.gp";
        r.tap("Nouveau script");
        check(r.ed.ui.hasPopup());
        r.type("door");
        r.tap("Annuler");
        check(!r.ed.ui.hasPopup() && !fileExists(file));
        r.tap("Nouveau script");
        r.type("door");
        r.key(13);
        check(!r.ed.ui.hasPopup() && (readFile(file) ?? "").contains("class Door extends Component"));
    });
}

test "l'éditeur reprend où il en était, même s'il s'est arrêté sans enregistrer" {
    robot(r => {
        r.tap("object Cube");
        r.pull("position 0", 50, 0);
        r.ed.stage.camera.yaw = 12;
        r.ed.keep(true);
        let again = Robot(r.folder);
        check(again.named("Cube").position.x == 1 && again.ed.isChosen(again.named("Cube")) && again.ed.stage.camera.yaw == 12);
        check(again.journal().contains("sans enregistrer"));
        again.control('s');
        again.ed.keep(false);
        let last = Robot(r.folder);
        check(last.named("Cube").position.x == 1 && last.ed.stage.camera.yaw == 12 && !last.journal().contains("sans enregistrer"));
    });
}

test "les panneaux se déplacent, s'agrandissent et se ferment, et l'éditeur s'en souvient" {
    robot(r => {
        let before = r.ed.docks.centre;
        r.pull("edge 0", 40, 0);
        r.pull("edge 2", 0, -30);
        let after = r.ed.docks.centre;
        check(after.x == before.x + 40 && after.height == before.height - 30);
        // L'onglet du journal, tiré à droite, passe devant les réglages.
        let to = r.at("tab Réglages");
        let from = r.at("tab Journal");
        r.drag(from.x + 20, from.y + 10, to.right() + 40, to.y + 10);
        check(r.ed.docks.isSeen(Pane.Journal) && !r.ed.docks.isSeen(Pane.Settings) && r.sees("tab Réglages"));
        r.tap("tab Réglages");
        check(r.ed.docks.isSeen(Pane.Settings) && r.sees("part Ciel"));
        // Le menu ferme un panneau, et la scène prend sa place.
        r.tap("Affichage");
        r.tap("menu Fichiers");
        for (let p in ["Erreurs", "Pas à pas", "Mesures"]) { r.tap("Affichage"); r.tap("menu ${p}"); }
        check(!r.ed.docks.isOpen(Pane.Files) && r.ed.docks.centre.height > before.height + 100);
        r.ed.keep(false);
        let again = Robot(r.folder);
        check(!again.ed.docks.isOpen(Pane.Files) && again.ed.docks.centre == r.ed.docks.centre);
        again.tap("Affichage");
        again.tap("menu Remettre les panneaux en place");
        check(again.ed.docks.centre == before);
    });
}

test "les menus : chercher un objet, annuler, tout choisir, et regarder d'un autre côté" {
    robot(r => {
        r.tap("find object");
        r.type("cu");
        check(r.sees("object Cube") && !r.sees("object Sol"));
        r.key(27);
        check(r.sees("object Sol"));
        r.tap("Objet");
        r.tap("menu Tout choisir");
        check(r.ed.chosen().length == 3);
        r.key(DELETE);
        check(r.names() == "");
        r.tap("Scène");
        r.tap("menu Annuler : effacer");
        check(r.names() == "Sol, Cube, Joueur");
        r.tap("object Cube");
        r.tap("Affichage");
        r.key(27);                                                          // ferme le menu, sans rien perdre d'autre
        check(!r.ed.ui.hasPopup() && r.ed.chosen().length == 1);
        r.tap("side 0");
        let c = r.ed.stage.camera;
        check(c.front().minus(vec(-1, 0, 0)).length() < 1e-9 && abs(r.seen(vec(0, 1, -2)).x - r.ed.stage.place.x - r.ed.stage.place.width / 2) < 1);
        r.tap("side 1");
        check(r.ed.stage.camera.front().y < -0.99);
    });
}

test "un jeu neuf a déjà les paquets du moteur : il se construit sans Internet" {
    robot(r => { for (let p in ["maths", "native"]) { check(fileExists("${r.folder}/packages/${p}/.gallop") && readFile(r.folder + "/gallop.lock")!.contains("[${p}]")); } });
}

test "une voiture se pose depuis le menu, et roule tout de suite" {
    robot(r => {
        let before = r.ed.world.all().length;
        r.ed.askObject(200, 200, null);
        r.wait(2);
        r.tap("menu Voiture");
        r.wait(3);
        let car = r.named("Voiture");
        let wheels = car.get<VehicleController>()!.wheels();
        check(r.ed.world.all().length == before + 7 && r.ed.chosen() == [car]);
        check(wheels.map(w => w.isSteering) == [true, true, false, false] && wheels[0].entity().name == "Roue avant gauche");
        check(r.launch() && r.follow(30));
        let from = r.ed.chosen()[0].worldPosition();
        r.step(i => i.setKey(int('w'), 26, true, false));
        check(r.until(() => r.ed.chosen()[0].worldPosition().distance(from) > 2));
        check(r.journal() == "");
    });
}

test "un feu se pose depuis le menu, brûle tout de suite, et se règle sans s'éteindre" {
    robot(r => {
        r.ed.askObject(200, 200, null);
        r.wait(2);
        r.tap("menu Particules...");
        r.wait(2);
        r.tap("menu Feu");
        r.wait(40);
        let fire = r.named("Feu");
        let p = () => r.named("Feu").get<ParticleSystem>()!;
        check(r.ed.chosen() == [fire] && fire.children().map(e => e.name) == ["Fumée du feu", "Lueur du feu"] && p().count() > 10);
        // Un réglage change : celles qui volent restent.
        let count = p().count();
        let old = p();
        r.tap("0 rate");
        r.type("200");
        r.key(13);
        r.wait(2);
        check(p() != old && p().rate == 200 && p().count() >= count);
        r.wait(40);
        check(p().count() > count * 2);
        // Annuler, puis enregistrer : rien de ce qui vole n'est dans la scène.
        r.control('z');
        r.wait(2);
        check(p().rate == 45 && p().count() > 0);
        check(!r.ed.world.toText().contains("births"));
    });
}

test "une explosion ne se montre que si on la choisit, et recommence" {
    robot(r => {
        r.ed.change("Essai", "", () => addEffect(r.ed, "Explosion", null));
        let boom = r.named("Explosion");
        r.wait(10);
        check(boom.get<ParticleSystem>()!.count() == 40 && r.named("Éclats").get<ParticleSystem>()!.count() == 90);
        check(r.until(() => boom.get<ParticleSystem>()!.count() == 0));
        check(r.until(() => boom.get<ParticleSystem>()!.count() == 40) && boom.get<ParticleSystem>()!.isOn);
        r.ed.choose(null, false);
        r.wait(2);
        check(boom.get<ParticleSystem>()!.count() == 0 && r.named("Éclats").get<ParticleSystem>()!.count() == 0);
    });
}

test "chaque effet tout prêt se pose, et se joue" {
    robot(r => {
        for (let n in effects()) { if (n != "") { r.ed.change("Essai", "", () => addEffect(r.ed, n, null)); r.wait(1); } }
        check(r.ed.world.group<ParticleSystem>().length == 12);
        check(r.launch() && r.follow(30));
        check(r.ed.isRunning() && r.journal() == "");
    });
}
