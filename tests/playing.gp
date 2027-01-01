// Le jeu que l'on essaie dans l'éditeur : il tourne dans son programme, et ses fautes n'arrêtent que lui.
import maths.space;
import platform.system;
import runtime.link;
import tests.robot;

test "jouer ne change pas la scène, et montre où en est le jeu" {
    robot(r => {
        let text = r.ed.world.toText();
        r.tap("object Cube");
        check(r.launch() && r.ed.isRunning());
        check(r.until(() => r.named("Cube").rotation.y > 30));
        // Régler pendant que l'on joue : le jeu en tient compte, et rien d'autre ne change.
        r.tap("1 speed");
        r.type("0");
        r.key(13);
        check(r.follow(3) && r.speed() == 0);
        let turn = r.named("Cube").rotation.y;
        check(r.follow(5));
        check(r.named("Cube").rotation.y == turn && turn > 30 && r.named("Cube").position == vec(0, 1, -2));
        if (let p = getEnv("PHOTO")) { r.photo(p); }
        r.key(F5);
        check(!r.ed.isRunning() && r.ed.world.toText() == text);
    });
}

test "pendant le jeu, sa caméra se quitte et ses objets se choisissent, s'ajoutent et s'effacent" {
    robot(r => {
        check(r.launch());
        r.key(27);                                                          // la souris revient
        r.tap("Par la caméra de l'éditeur");
        check(!r.ed.stage.isGame);
        let at = r.seen(vec(0, 1, -2));
        r.click(at.x, at.y);
        check(r.until(() => r.ed.chosen().map(e => e.name) == ["Cube"]));
        r.control('d');
        check(r.names() == "Sol, Cube, Cube, Joueur" && r.ed.chosen()[0].id < 0);
        check(r.follow(5));
        check(r.ed.chosen()[0].rotation.y > 0);                             // la copie tourne : elle est donc bien dans le jeu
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
            writeFile(source, right.replace("entity().rotation.y += speed * seconds;", line));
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
            check(runProgram("sh", ["-c", "cd \"$1\" && timeout -s KILL 5 .engine/game --editor .engine/play.scene < .engine/ask", "sh", r.folder]) == 0);
        }
        become("entity().rotation.y += sped * seconds;");
        r.key(F5);
        check(r.until(() => r.journal().contains("« sped »")) && !r.ed.isRunning());
        become("entity().rotation.y += speed * seconds;");
        check(r.launch());
    });
}

test "un champ ajouté à un composant arrive dans l'éditeur, qui n'a rien perdu" {
    robot(r => {
        r.tap("object Cube");
        r.pull("position 0", 50, 0);
        r.tap("1 speed");
        r.type("45");
        r.key(13);
        let source = r.folder + "/spin.gp";
        writeFile(source, readFile(source)!.replace("var speed: double = 90; ", "var height: double = 2.5;\n    var speed: double = 90; "));
        setFileDate(source, now().addSeconds(5));
        let part = () => r.ed.world.dataOf(r.named("Cube").all().last());
        check(r.until(() => part().fields()["height"] != null));
        check(toJson(part()) == "{\"isActive\":true,\"height\":2.5,\"speed\":45.0}");
        check(r.named("Cube").position.x == 1 && r.ed.isChosen(r.named("Cube")) && r.ed.guide.field("Spin", "height")!.type == "double");
        r.control('z');
        check(toJson(part()) == "{\"isActive\":true,\"height\":2.5,\"speed\":90}");
    });
}

