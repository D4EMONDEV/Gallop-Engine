// Les modèles, les onglets, les fichiers en images, la recherche et les réglages, essayés comme par quelqu'un.
import editor.docks;
import editor.files;
import editor.pictures;
import maths.space;
import scene;
import tests.robot;

// Fait du cube un modèle, « caisse », comme par le menu d'un clic droit.
private method makeModel(r: Robot) {
    let b = r.at("object Cube");
    r.rightClick(b.x + 60, b.y + b.height / 2);
    r.tap("menu En faire un modèle...");
    r.type("caisse");
    r.key(13);
}
private method(double) speedOf(r: Robot, e: Entity) { return r.ed.world.dataOf(e.all().last())["speed"].toDouble() ?? -1; }

test "un objet devient un modèle, et ses exemplaires le suivent sauf là où on les a changés" {
    robot(r => {
        makeModel(r);
        check(fileExists(r.folder + "/objets/caisse.prefab") && r.named("Cube").template == "objets/caisse.prefab" && r.sees("Ouvrir le modèle"));
        r.control('d');
        let copies = r.ed.world.all().filter(e => e.name == "Cube");
        check(copies.length == 2 && copies.all(e => e.template != ""));
        // Celui-ci tourne plus vite : une flèche permet d'y renoncer.
        check(!r.sees("back Vitesse") && !r.ed.isDifferent(copies[1]));
        r.pull("1 speed", 40, 0);
        let fast = speedOf(r, r.ed.chosen()[0]);
        check(fast != 90 && r.sees("back Vitesse") && r.ed.isDifferent(r.ed.chosen()[0]));
        r.control('s');
        // Le modèle s'ouvre dans un onglet à lui, et y change de couleur et de vitesse.
        r.tap("Ouvrir le modèle");
        check(r.ed.doc.isTemplate() && r.ed.docs.length == 2 && r.names() == "Cube");
        let model = r.ed.world.all()[0];
        r.ed.change("Colorer", "", () => { model.get<Shape>()!.color = Color.Red; });
        r.control('s');
        r.tap("tab depart");
        let after = r.ed.world.all().filter(e => e.name == "Cube");
        check(after.length == 2 && after.all(e => e.get<Shape>()!.color == Color.Red));
        check(speedOf(r, after[0]) == 90 && speedOf(r, after[1]) == fast);
        // La flèche rend au second la vitesse du modèle.
        r.ed.choose(after[1], false);
        r.wait(2);
        r.tap("back Vitesse");
        check(speedOf(r, r.ed.chosen()[0]) == 90 && !r.sees("back Vitesse"));
        r.control('z');
        check(speedOf(r, r.ed.chosen()[0]) == fast);
        // Et donner au modèle ce que l'on a changé ici change aussi le premier.
        r.ed.teach(r.ed.chosen()[0]);
        r.wait(1);
        check(r.ed.world.all().filter(e => e.name == "Cube").all(e => speedOf(r, e) == fast));
        // Détaché, il redevient un objet comme les autres.
        r.ed.change("Détacher", "", () => r.ed.world.detach(r.ed.chosen()[0]));
        check(r.ed.world.all().filter(e => e.template != "").length == 1);
    });
}

test "un modèle qui manque ne fait rien perdre" {
    robot(r => {
        makeModel(r);
        r.control('s');
        r.ed.keep(false);
        let model = readFile(r.folder + "/objets/caisse.prefab")!;
        moveFile(r.folder + "/objets/caisse.prefab", r.folder + "/ailleurs.prefab");
        let scene = readFile(r.folder + "/scenes/depart.scene")!;
        let again = Robot(r.folder);
        check(again.named("Cube").lost != null && again.journal().contains("caisse"));
        again.ed.choose(again.named("Sol"), false);
        again.ed.change("Déplacer", "", () => { again.named("Sol").position = vec(0, -1, 0); });
        again.control('s');
        check(readFile(r.folder + "/scenes/depart.scene")!.contains("objets/caisse.prefab"));
        writeFile(r.folder + "/objets/caisse.prefab", model);
        again.ed.keep(false);
        let last = Robot(r.folder);
        check(last.named("Cube").lost == null && speedOf(last, last.named("Cube")) == 90);
        check(scene.contains("objets/caisse.prefab"));
    });
}

test "plusieurs onglets : copier de l'un à l'autre, et ne rien fermer sans demander" {
    robot(r => {
        r.tap("object Cube");
        r.control('c');
        r.tap("Nouvelle scène");
        r.type("niveau 1");
        r.key(13);
        check(r.ed.docs.length == 2 && fileExists(r.folder + "/scenes/niveau 1.scene") && !r.names().contains("Cube"));
        r.control('v');
        check(r.names().contains("Cube") && speedOf(r, r.named("Cube")) == 90 && r.ed.doc.isChanged);
        // Fermer demande quoi faire de ce qui n'est pas enregistré.
        r.control('w');
        check(r.ed.ui.hasPopup() && r.ed.docs.length == 2);
        r.key(27);
        check(!r.ed.ui.hasPopup() && r.ed.docs.length == 2);
        r.control('s');
        r.control('w');
        check(r.ed.docs.length == 1 && r.ed.scenePath() == "scenes/depart.scene" && r.names() == "Sol, Cube, Joueur");
    });
}

test "un curseur, et les réglages qui ne servent à rien ne se montrent pas" {
    robot(r => {
        r.tap("object Cube");
        let shape = () => r.named("Cube").get<Shape>()!;
        let become = (m: Material) => { r.ed.change("Changer la matière", "", () => { shape().material = m; }); r.wait(1); };
        become(Material.Plain);
        check(!r.sees("0 roughness") && !r.sees("0 emission") && !r.sees("0 tiling"));
        become(Material.Light);
        check(!r.sees("0 roughness") && r.sees("0 emission"));
        become(Material.Polished);
        check(r.sees("slide 0 roughness") && !r.sees("0 emission"));
        let s = r.at("slide 0 roughness");
        r.drag(s.x + s.width * 0.3, s.y + s.height / 2, s.right() + 80, s.y + s.height / 2);
        check(shape().roughness == 1);
        r.control('z');
        check(shape().roughness < 1);
    });
}

test "le soleil et le ciel ont leur ligne, et un signe mène à son composant" {
    robot(r => {
        r.tap("Soleil");
        check(r.ed.isSunChosen() && r.sees("part Soleil") && !r.sees("part Ciel"));
        r.tap("Ciel");
        check(!r.ed.isSunChosen() && r.sees("part Ciel"));
        r.tap("sign Shape Sol");
        check(r.ed.isChosen(r.named("Sol")) && r.sees("part Forme"));
    });
}

test "les fichiers : leurs images, un dossier, une recherche, et tirer un modèle dans la scène" {
    robot(r => {
        makeModel(r);
        r.control('s');
        let all = Files.shown(r.ed);
        check(takePictures(r.folder + "/", ["objets/caisse.prefab", "scenes/depart.scene", "spin.gp"]) == 2);
        check(loadImage(r.folder + "/.engine/pictures/objets+caisse.prefab.png").width == PICTURE);
        check(takePictures(r.folder + "/", ["objets/caisse.prefab", "scenes/depart.scene"]) == 0);
        // Un modèle qui n'est fait que de feu a aussi la sienne.
        copyFile("samples/conduite/objets/but.prefab", r.folder + "/objets/but.prefab");
        writeFile(r.folder + "/objets/but.prefab", readFile(r.folder + "/objets/but.prefab")!.replace("        Flash { }\n", ""));
        check(takePictures(r.folder + "/", ["objets/but.prefab"]) == 1);
        let boom = loadImage(r.folder + "/.engine/pictures/objets+but.prefab.png");
        let c = Canvas(PICTURE, PICTURE);
        c.image(boom, 0, 0);
        check(c.pixels().filter(p => ((p >> 16) & 0xFF) > 150).length > 300);
        // Le modèle change : son image, et celle de la scène qui s'en sert, sont à refaire.
        setFileDate(r.folder + "/objets/caisse.prefab", now().addDays(1));
        check(takePictures(r.folder + "/", ["objets/caisse.prefab", "scenes/depart.scene"]) == 2);
        r.tap("tab Fichiers");
        r.tap("folder objets");
        check(r.sees("file objets/caisse.prefab") && !r.sees("file main.gp"));
        let f = r.at("file objets/caisse.prefab");
        let to = r.seen(vec(2, 0, 2));
        r.drag(f.x + 40, f.y + 40, to.x, to.y);
        let made = r.ed.world.all().filter(e => e.name == "Cube");
        check(made.length == 2 && made[1].position.minus(vec(2, made[1].position.y, 2)).length() < 0.6);
        // La recherche ignore les dossiers, les accents et les majuscules.
        r.tap("find file");
        r.type("CAÎ");
        r.wait(1);
        check(r.sees("file objets/caisse.prefab"));
        r.control('a');
        r.type("SPI");
        r.wait(1);
        check(r.sees("file spin.gp") && !r.sees("file objets/caisse.prefab") && all.contains("spin.gp"));
    });
}

test "renommer un fichier le dit à ceux qui s'en servent, et la corbeille prévient" {
    robot(r => {
        makeModel(r);
        r.control('s');
        r.ed.renameFile("objets/caisse.prefab", "objets/boite.prefab");
        check(r.named("Cube").template == "objets/boite.prefab" && fileExists(r.folder + "/objets/boite.prefab") && !fileExists(r.folder + "/objets/caisse.prefab"));
        check(readFile(r.folder + "/scenes/depart.scene")!.contains("\"objets/boite.prefab\""));
        // Annuler ne ramène pas l'ancien nom.
        r.control('z');
        r.control('y');
        check(r.named("Cube").template == "objets/boite.prefab" && r.named("Cube").lost == null);
        r.ed.renameFile("objets/boite.prefab", "scenes/depart.scene");
        check(fileExists(r.folder + "/objets/boite.prefab") && r.journal().contains("existe déjà"));
        // Demander, puis renoncer.
        r.tap("tab Fichiers");
        r.tap("folder objets");
        let b = r.at("file objets/boite.prefab");
        r.rightClick(b.x + 40, b.y + 40);
        r.tap("menu Mettre à la corbeille...");
        check(r.ed.ui.hasPopup());
        r.tap("Annuler");
        check(!r.ed.ui.hasPopup() && fileExists(r.folder + "/objets/boite.prefab"));
    });
}

test "chercher partout : un objet, un réglage, une action" {
    robot(r => {
        r.control('k');
        check(r.ed.ui.hasPopup());
        r.type("cub");
        r.wait(1);
        check(r.sees("found Cube"));
        r.key(13);
        check(!r.ed.ui.hasPopup() && r.ed.chosen().map(e => e.name) == ["Cube"]);
        r.control('k');
        r.type("brouil");
        r.wait(1);
        r.key(13);
        check(r.ed.chosen().length == 0 && r.sees("part Ciel"));
        r.control('k');
        r.type("tout choi");
        r.wait(1);
        r.key(13);
        check(r.ed.chosen().length == 3);
        r.control('k');
        r.type("xyzxyz");
        r.wait(1);
        r.key(13);
        check(r.ed.ui.hasPopup());
        r.key(27);
        check(!r.ed.ui.hasPopup());
    });
}

test "une faute se lit dans son panneau, et un clic mène à sa ligne" {
    robot(r => {
        writeFile(r.folder + "/spin.gp", readFile(r.folder + "/spin.gp")!.replace("speed * seconds", "sped * seconds"));
        r.key(F5);
        check(r.until(() => !r.ed.isBuilding() && !r.ed.isWaitingToPlay()));
        check(r.ed.docks.isSeen(Pane.Faults) && r.ed.faults.count() == 1 && r.ed.faults.all[0].text.contains("sped"));
        r.wait(1);
        r.tap("fault 0");
        let p = r.ed.codes.front!;
        check(p.path == "spin.gp" && p.text.line().contains("sped"));
        writeFile(r.folder + "/spin.gp", readFile(r.folder + "/spin.gp")!.replace("sped * seconds", "speed * seconds"));
        r.ed.build();
        check(r.until(() => !r.ed.isBuilding()) && r.ed.faults.count() == 0);
    });
}
