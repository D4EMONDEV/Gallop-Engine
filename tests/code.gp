// L'éditeur de code, par les gestes d'un robot : écrire, choisir, chercher, enregistrer, et reprendre où l'on en était.
import editor.code.text;
import tests.robot;

test "un code s'ouvre, s'écrit, s'annule et s'enregistre" {
    robot(r => {
        let before = readFile(r.folder + "/spin.gp")!;
        r.doubleTap("file spin.gp");
        let p = r.ed.codes.front!;
        check(p.path == "spin.gp" && p.text.whole() == before && !p.isChanged && r.sees("code"));
        r.with(0x400000E0, 0x4000004D);         // Ctrl + Fin
        r.write("\n// fin");
        check(p.isChanged && p.text.whole() == before + "\n// fin" && readFile(r.folder + "/spin.gp") == before);
        r.control('s');
        check(!p.isChanged && readFile(r.folder + "/spin.gp") == before + "\n// fin");
        for (let i in 1..6) { r.control('z'); }
        check(p.text.whole() == before && p.isChanged);
        r.control('y');
        check(p.text.whole() == before + "\n");
        r.control('z');
        // Rien de tout cela n'a touché la scène.
        check(!r.ed.doc.isChanged && r.ed.world.all().length == 3);
        r.control('w');
        r.tap("Enregistrer");
        check(r.ed.codes.front == null && r.ed.codes.pages.length == 0 && readFile(r.folder + "/spin.gp") == before);
    });
}

test "les touches vont au code ou à la scène, selon où l'on a cliqué" {
    robot(r => {
        let p = r.opened("spin.gp", 1);
        let before = p.text.whole();
        r.tap("object Cube");
        r.key(DELETE);
        check(r.names() == "Sol, Joueur" && p.text.whole() == before);
        r.control('z');
        check(r.names() == "Sol, Cube, Joueur" && p.text.whole() == before);
        let a = p.seen(placeAt(0, 0));
        r.click(a.x + 1, a.y + 5);
        r.key(DELETE);
        check(r.names() == "Sol, Cube, Joueur" && p.text.whole() == before.substring(1));
    });
}

test "la souris choisit des lettres, des mots et des lignes" {
    robot(r => {
        let p = r.opened("spin.gp", 1);
        let t = p.text;
        let at = placeIn(p, "speed");
        let from = p.seen(at);
        let to = p.seen(placeAt(at.line, at.column + 3));
        r.drag(from.x + 1, from.y + 8, to.x + 1, to.y + 8);
        check(t.chosen() == "spe");
        r.go(from.x + 12, from.y + 8);
        for (let i in 1..2) { r.press(1, i); r.release(1); }
        check(t.chosen() == "speed");
        r.press(1, 3);
        r.release(1);
        check(t.chosen() == t.lines[at.line] + "\n");
        // Par son numéro, puis jusqu'à un autre.
        r.click(r.at("code").x - 24, p.seen(placeAt(0, 0)).y + 5);
        check(t.chosen() == t.lines[0] + "\n");
        r.drag(r.at("code").x - 24, p.seen(placeAt(1, 0)).y + 5, r.at("code").x - 24, p.seen(placeAt(3, 0)).y + 5);
        check(t.low() == placeAt(1, 0) && t.high() == placeAt(4, 0));
        // Couper et coller une ligne sans rien choisir.
        t.go(placeAt(0, 3), false);
        let first = t.lines[0];
        r.control('x');
        check(t.lines[0] != first);
        r.control('v');
        check(t.lines[0] == first && t.caret == placeAt(1, 0));
    });
}

test "chercher et remplacer" {
    robot(r => {
        let p = r.opened("spin.gp", 1);
        let before = p.text.whole();
        r.control('h');
        r.wait(1);
        r.type("speed");
        r.wait(1);
        check(p.text.chosen() == "speed");
        let first = p.text.low();
        r.key(13);
        check(p.text.chosen() == "speed" && first.isBefore(p.text.low()) && p.text.whole() == before);
        r.key(13);
        check(p.text.low() == first);
        r.tap("replace in code");
        r.type("vitesse");
        r.tap("Tout remplacer");
        check(p.text.whole() == before.replace("speed", "vitesse"));
        r.key(27);
        r.key(27);
        check(!p.finder.isOpen);
        r.control('z');
        check(p.text.whole() == before);
    });
}

test "un autre programme change le fichier" {
    robot(r => {
        let p = r.opened("spin.gp", 1);
        let before = p.text.whole();
        let path = r.folder + "/spin.gp";
        // Rien n'était tapé : l'onglet suit.
        writeFile(path, "// ailleurs\n" + before);
        setFileDate(path, now().addSeconds(5));
        r.ed.look();
        r.wait(2);
        check(p.text.lines[0] == "// ailleurs" && !p.isChanged && !p.isStale);
        // Sinon, il demande, et ne l'écrase pas.
        r.type("x");
        writeFile(path, before);
        setFileDate(path, now().addSeconds(10));
        r.ed.look();
        r.wait(2);
        check(p.isStale && p.isChanged);
        r.control('s');
        check(readFile(path) == before && p.isChanged);
        r.tap("Relire le fichier");
        check(p.text.whole() == before && !p.isStale && !p.isChanged);
    });
}

test "l'éditeur se rouvre sur le code que l'on écrivait" {
    robot(r => {
        let p = r.opened("spin.gp", 5);
        r.type("a");
        r.ed.keep(true);
        let again = Robot(r.folder);
        let q = again.ed.codes.front!;
        check(q.path == "spin.gp" && q.isChanged && q.text.whole() == p.text.whole() && q.text.caret == p.text.caret);
        // Enregistré, il se relit de son fichier.
        r.control('s');
        r.ed.keep(false);
        let last = Robot(r.folder).ed.codes.front!;
        check(!last.isChanged && last.text.whole() == p.text.whole());
    });
}

test "F5 joue ce que l'on vient d'écrire, puis revient au code" {
    robot(r => {
        let p = r.opened("spin.gp", 1);
        let at = placeIn(p, "90;");
        p.text.choose(at, placeAt(at.line, at.column + 2));
        r.type("12");
        check(p.isChanged);
        check(r.launch());
        check(!p.isChanged && r.ed.codes.front == null && r.ed.isRunning());
        // Un code se regarde pendant le jeu, qui continue.
        r.ed.showCode(p);
        check(r.follow(3));
        r.key(F5);
        check(!r.ed.isRunning() && r.ed.codes.front == p);
    });
}
