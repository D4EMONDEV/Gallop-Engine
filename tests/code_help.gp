// Ce que Gallop dit du code que l'on écrit dans l'éditeur : ses fautes, ce qui peut suivre, et où est chaque nom. « gallop lsp » tourne pour de vrai.
import tests.robot;

let F8 = 0x40000041;

test "Gallop souligne une faute, l'explique et la corrige" {
    robot(r => {
        check(r.help());
        let p = r.opened("spin.gp", 8);
        check(r.heard() && p.marks.length == 0);
        r.write("\nlet up = posed(vec(1, 2, 3), vec(0, 0, 0), vec(1, 1, 1)); println(up.scal)");
        r.write(";");
        check(r.heard());
        r.key(F8);
        check(r.heard());
        check(p.marks.length > 0 && p.cards.says() == p.marks.find(m => m.from == p.text.caret)!.text);
        // Un import oublié : Gallop propose de l'ajouter.
        writeFile(r.folder + "/tools.gp", "method(double) twice(x: double) { return x * 2; }\n");
        p.text.chooseAll();
        r.type(readFile(r.folder + "/spin.gp")!.replace("speed * seconds", "twice(speed)"));
        check(r.heard());
        let m = p.marks.filter(m => !m.isAdvice);
        check(m.length == 1);
        r.rest(m[0].from);
        r.wait(1);
        check(p.cards.says() == m[0].text);
        check(r.sees("Ajouter « import tools; »"));
        r.tap("Ajouter « import tools; »");
        check(p.text.whole().contains("import tools;"));
        check(r.heard() && !p.marks.any(m => m.text.contains("twice")));
    });
}

test "Gallop complète un nom, et dit ce qu'attend une méthode" {
    robot(r => {
        check(r.help());
        let p = r.opened("spin.gp", 8);
        check(r.heard());
        r.write("\nentity().posi");
        check(r.heard());
        check(p.cards.names().length > 0 && p.cards.names()[0] == "position");
        r.key(13);
        check(p.text.line().trim() == "entity().position" && !p.cards.isOffering());
        r.write(" = ve");
        check(r.heard() && p.cards.names().contains("vec"));
        while (p.cards.names()[0] != "vec") { r.type("c"); }
        r.key(9);
        check(p.text.line().trim() == "entity().position = vec()");
        check(r.heard() && p.cards.shows().contains("vec(x: double, y: double)"));
        // Au troisième nombre, c'est l'autre « vec » qui convient.
        r.write("1, 2, 3");
        check(r.heard() && p.cards.shows().contains("x: double, y: double, z: double"));
        r.write(");");
        check(p.text.line().trim() == "entity().position = vec(1, 2, 3);");
        check(r.heard() && p.cards.shows() == "" && p.marks.length == 0);
        // Échap ferme la liste, et la suite s'écrit telle quelle.
        r.write("\nentity().ro");
        check(r.heard() && p.cards.isOffering());
        r.key(27);
        check(!p.cards.isOffering());
        r.key(13);
        check(p.text.lines[p.text.caret.line - 1].trim() == "entity().ro");
        // Rien ne se propose dans un commentaire.
        r.write("// ent");
        check(r.heard() && !p.cards.isOffering());
    });
}

test "aller à la déclaration d'un nom, et le renommer partout" {
    robot(r => {
        check(r.help());
        writeFile(r.folder + "/tools.gp", "// Un outil.\nmethod(double) twice(x: double) { return x * 2; }\n");
        writeFile(r.folder + "/spin.gp", readFile(r.folder + "/spin.gp")!.replace("import engine;", "import engine;\nimport tools;").replace("speed * seconds", "twice(speed) * seconds"));
        let p = r.opened("spin.gp", 1);
        check(r.heard());
        r.ed.codes.goToDeclaration(r.ed, p, placeIn(p, "twice"));
        check(r.heard());
        let t = r.ed.codes.front!;
        check(t.path == "tools.gp" && t.text.chosen() == "twice" && !t.isLocked);
        check(r.heard());
        r.key(F2);
        check(r.heard());
        r.type("double_it");
        r.tap("Renommer");
        check(r.heard());
        check(readFile(r.folder + "/spin.gp")!.contains("double_it(speed) * seconds") && readFile(r.folder + "/tools.gp")!.contains("method(double) double_it("));
        check(p.text.whole().contains("double_it(speed)") && !p.isChanged && !t.isChanged);
        // Une méthode du moteur s'ouvre aussi, mais se lit seulement.
        r.ed.showCode(p);
        r.wait(1);
        r.ed.codes.goToDeclaration(r.ed, p, placeIn(p, "entity()"));
        check(r.heard());
        let e = r.ed.codes.front!;
        check(e.isLocked && e.name() == "scene.gp" && e.text.chosen() == "entity");
        let before = e.text.whole();
        r.type("x");
        r.key(13);
        r.control('x');
        check(e.text.whole() == before);
    });
}

