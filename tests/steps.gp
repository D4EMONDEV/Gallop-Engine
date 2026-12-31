// Suivre le jeu pas à pas, dans l'éditeur : les points d'arrêt, les valeurs, les fautes. Il faut pour cela que « gallop » soit installé.
import core;
import editor.code.text;
import editor.code.tracker;
import editor.docks;
import tests.robot;

private let F9 = 0x40000042;
private let F10 = 0x40000043;
private let F11 = 0x40000044;
private let SHIFT = 0x400000E1;

private let SPIN = """
    import engine;

    // Tourne sur lui-même.
    class Spin extends Component {
        var speed: double = 90;
        private var turns: int = 0;
        override method update(seconds: double) {
            let more = angle(seconds);
            entity().turn.y += more;
            turns++;
        }
        private method(double) angle(seconds: double) {
            let x = speed * seconds;
            return x;
        }
    }
    """;

private method follow(code: string, action: (Robot, Tracker) => void) {
    robot(r => {
        writeFile(r.folder + "/spin.gp", code);
        action(r, r.ed.codes.tracker);
        if (r.ed.isRunning()) { r.ed.stop(); }
        if (!r.until(() => !r.ed.isLeaving())) { throw EngineError { message: "gallop n'a pas rangé derrière lui" }; }
    });
}

// Clique à gauche du numéro de cette ligne.
private method point(r: Robot, line: int) {
    let y = r.ed.codes.front!.seen(placeAt(line - 1, 0)).y;
    r.click(r.at("points").x + 12, y + 8);
}
private method(bool) isAt(r: Robot, line: int) {
    if (!r.until(() => r.ed.codes.tracker.isHalted() && r.ed.codes.tracker.current()?.line == line - 1)) { return false; }
    r.wait(8);                                                              // les valeurs suivent
    return true;
}
private method(string) value(t: Tracker, path: string) {
    var all = t.values;
    var found = "";
    for (let name in path.split("/")) { let v = all.find(v => v.name == name) ?? return "(rien)"; all = v.parts; found = v.brief(); }
    return found;
}

test "un point rouge arrête le jeu, montre ce que vaut chaque nom, et l'on avance ligne par ligne" {
    follow(SPIN, (r, t) => {
        r.tap("object Cube");
        r.opened("spin.gp", 1);
        point(r, 8);
        check(t.stops.length == 1 && t.stops[0].line == 7 && t.stops[0].text == "let more = angle(seconds);");
        r.key(F5);
        check(isAt(r, 8));
        check(r.ed.docks.isSeen(Panel.Steps) && r.ed.codes.front!.path == "spin.gp" && r.ed.codes.front!.text.caret.line == 7);
        check(t.calls[0].name == "Spin.update" && t.calls[0].isOurs && !t.calls[1].isOurs && t.calls.last().name == "main");
        check(value(t, "this/speed") == "90.0" && value(t, "this/turns") == "0" && value(t, "this/hasStarted") == "(rien)");
        check(value(t, "this/entity()").startsWith("Entity { id: "));
        // La ligne suivante, puis dans la méthode qu'elle appelle, et retour.
        r.key(F10);
        check(isAt(r, 9));
        check((value(t, "more").toDouble() ?? 0) > 0);
        r.key(F10);
        check(isAt(r, 10));
        // Après la dernière ligne vient le moteur : le jeu continue donc, jusqu'au point suivant.
        r.key(F10);
        check(isAt(r, 8) && value(t, "this/turns") == "1");
        check(t.values.find(v => v.name == "this")!.parts.find(v => v.name == "turns")!.isNew);
        r.key(F11);
        check(isAt(r, 13) && t.calls[1].name == "Spin.update");
        r.tap("call Spin.update");
        check(t.call == 1 && r.ed.codes.front!.text.caret.line == 7);
        r.with(SHIFT, F11);
        check(isAt(r, 8) || isAt(r, 9));
        // Sans point d'arrêt, le jeu reprend et se montre de nouveau.
        point(r, 8);
        check(t.stops.length == 0);
        r.key(F5);
        check(r.until(() => r.ed.codes.front == null) && r.ed.isRunning() && !t.isHalted());
        check(r.until(() => r.named("Cube").turn.y > 1) && !r.journal().contains("Erreur"));
        r.key(F5);
        check(!r.ed.isRunning() && r.ed.codes.front?.path == "spin.gp");
    });
}

test "entrer ne mène que dans le code du jeu, pas dans le moteur" {
    follow(SPIN.replace("let more = angle(seconds);", "let more = world().every<Spin>().length + angle(seconds);"), (r, t) => {
        r.opened("spin.gp", 1);
        point(r, 8);
        r.key(F5);
        check(isAt(r, 8));
        r.key(F11);
        check(isAt(r, 13));
        r.with(SHIFT, F5);
        check(!r.ed.isRunning() && !t.isOn());
    });
}

test "une faute arrête le jeu sur sa ligne, avec ses valeurs, avant qu'il ne finisse" {
    follow(SPIN.replace("return x;", "return [x][int(speed)];"), (r, t) => {
        r.ed.launchSteps();
        check(isAt(r, 14));
        check(t.fault.startsWith("La place 90 n'existe pas") && value(t, "x") != "(rien)" && r.ed.docks.isSeen(Panel.Steps));
        r.tap("Continuer");
        check(r.until(() => !r.ed.isRunning()));
        check(r.ed.faults.all.length == 1 && r.ed.faults.all[0].line == 14 && r.ed.docks.isSeen(Panel.Faults));
    });
}

test "un point peut attendre qu'une chose soit vraie, ou seulement écrire" {
    follow(SPIN, (r, t) => {
        r.opened("spin.gp", 9);
        r.key(F9);
        r.opened("spin.gp", 10);
        r.key(F9);
        let y = r.ed.codes.front!.seen(placeAt(9, 0)).y;
        r.rightClick(r.at("points").x + 12, y + 8);
        r.tap("menu Seulement si...");
        r.type("turns == 3");
        r.key(13);
        check(t.stops[1].condition == "turns == 3");
        r.rightClick(r.at("points").x + 12, r.ed.codes.front!.seen(placeAt(8, 0)).y + 8);
        r.tap("menu Écrire dans le journal...");
        r.type("tour {turns} de {entity().name}");
        r.key(13);
        r.key(F5);
        check(isAt(r, 10) && value(t, "this/turns") == "3");
        check(r.journal().endsWith("tour 0 de Cube\ntour 1 de Cube\ntour 2 de Cube\ntour 3 de Cube"));
        // Ce que l'on surveille se lit à chaque arrêt.
        r.tap("value this");                                                // replié, il laisse voir la suite
        r.tap("Surveiller");
        r.type("entity().turn.y");
        r.key(13);
        r.wait(5);
        check(t.extras.length == 1 && t.extras[0]!.type == "double" && (t.extras[0]!.text.toDouble() ?? 0) > 0);
        t.watchFor("rien.du.tout");
        r.wait(5);
        check(t.extras[1] == null);
        t.unwatch(1);
        // Un nom sous la souris dit ce qu'il vaut.
        r.rest(placeIn(r.ed.codes.front!, "turns++"));
        check(r.until(() => r.ed.codes.front!.cards.says() == "turns = 3"));
        r.ed.keep(false);
        let again = Robot(r.folder);
        let all = again.ed.codes.tracker;
        check(all.stops.map(s => "${s.path}:${s.line} ${s.condition}${s.words}") == ["spin.gp:8 tour {turns} de {entity().name}", "spin.gp:9 turns == 3"] && all.watched == ["entity().turn.y"]);
    });
}

test "les lignes tapées pendant que le jeu tourne ne trompent pas le pas à pas" {
    follow(SPIN, (r, t) => {
        r.opened("spin.gp", 9);
        r.key(F9);
        r.key(F5);
        check(isAt(r, 9));
        // Deux lignes de plus au-dessus : l'arrêt et le point suivent.
        r.opened("spin.gp", 5);
        r.write("\n// un\n// deux");
        r.wait(1);
        check(t.stops[0].line == 10);
        r.key(F5);
        check(isAt(r, 11));
        // Un point posé maintenant vaut pour la bonne ligne du jeu qui tourne.
        r.opened("spin.gp", 12);
        r.key(F9);
        r.key(F5);
        check(isAt(r, 12) && value(t, "more") != "(rien)");
        // Une ligne où rien ne se passe : le point le dit.
        r.opened("spin.gp", 1);
        r.key(F9);
        r.wait(5);
        check(t.stops.find(s => s.line == 0)!.problem != "");
    });
}

test "un jeu pris dans une boucle sans fin montre où il en est" {
    follow(SPIN.replace("turns++;", "while (speed > 0) { turns++; }"), (r, t) => {
        r.ed.launchSteps();
        check(r.until(() => r.ed.play != null && r.ed.play!.silence() != null));
        r.ed.docks.show(Panel.Steps);
        r.wait(1);
        r.tap("Voir où il en est");
        check(isAt(r, 10));
        check(r.ed.play!.silence() == null);
        r.with(SHIFT, F5);
        check(!r.ed.isRunning());
    });
}
