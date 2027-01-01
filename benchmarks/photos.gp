// Refait les images de l'éditeur que montre le README : gallop run benchmarks/photos.gp
//
// Un robot ouvre les exemples, et photographie ce qu'il voit : un jeu qui tourne, un signal branché, un menu que l'on pose, une faute dans un code, puis un jeu arrêté sur une ligne.
import core;
import editor.code.text;
import tests.robot;

private let HERE = 14;                      // la ligne de pieces.gp que montrent les deux dernières

private method save(r: Robot, name: string) {
    r.photo("docs/images/${name}.png");
    println(name);
}
private method wait(r: Robot, isDone: () => bool, what: string) { if (!r.until(isDone)) { throw EngineError { message: "rien ne vient : ${what}\n${r.journal()}" }; } }

private method stand() {
    sample("chamboule-tout", r => {
        let top = r.ed.world.all().filter(e => e.name == "Boîte").last();
        let high = top.worldPosition().y;
        r.ed.choose(top, false);
        r.launch();
        r.follow(20);
        r.press(1, 1);
        r.follow(90);
        r.release(1);
        wait(r, () => r.ed.chosen()[0].worldPosition().y < high - 0.9, "la boîte du haut n'est pas tombée");
        save(r, "chamboule-tout");
    });
}

// Le score désigne le joueur, et son signal fait jouer la fanfare.
private method signals() {
    sample("chamboule-tout", r => {
        r.ed.choose(r.named("Score"), false);
        r.wait(20);
        save(r, "signaux");
    });
}

// Une voiture lancée vers le tremplin de l'exemple « conduite ».
private method drive() {
    sample("conduite", r => {
        r.ed.choose(r.named("Voiture"), false);
        r.launch();
        r.step(i => i.setKey(int('w'), 26, true, false));
        wait(r, () => r.ed.chosen()[0].worldPosition().z < 14, "la voiture n'avance pas");
        r.step(i => i.setKey(int('d'), 7, true, false));
        r.follow(22);
        save(r, "voiture");
    });
}

// Le menu de pause de « conduite », que l'on pose et règle par-dessus ce que voit le joueur.
private method screens() {
    sample("conduite", r => {
        r.ed.choose(r.named("Menu de pause"), false);
        r.wait(20);
        save(r, "ecrans");
    });
}

private method fault() {
    sample("premiere-salle", r => {
        writeFile(r.folder + "/distances.gp", "import engine;\n\nmethod(double) between(a: Entity, b: Entity) { return a.worldPosition().distance(b.worldPosition()); }\n");
        let all = readFile(r.folder + "/pieces.gp")!.split("\n");
        all[HERE - 1] = "        if (between(player, entity()) < 1.1) { entity().remove(); }";
        writeFile(r.folder + "/pieces.gp", all.join("\n"));
        r.help();
        let p = r.opened("pieces.gp", HERE);
        r.heard();
        r.rest(placeIn(p, "between"));
        wait(r, () => p.cards.says() != "", "l'explication de la faute");
        save(r, "code");
    });
}

private method steps() {
    sample("premiere-salle", r => {
        r.ed.codes.tracker.watchFor("entity().position.y");
        r.opened("pieces.gp", HERE).text.go(placeAt(HERE - 1, 0), false);              // au bout de la ligne, le code glisserait vers la gauche
        r.key(F9);
        r.ed.launchSteps();
        wait(r, () => r.ed.codes.tracker.extras.length == 1 && r.ed.codes.tracker.extras[0] != null, "l'arrêt à la ligne ${HERE}");
        r.tap("value this");                // replié, il laisse voir la suite
        r.wait(5);
        save(r, "steps");
        r.with(SHIFT, F5);
    });
}

method main() {
    stand();
    signals();
    drive();
    screens();
    fault();
    steps();
}
