// Refait les images de l'éditeur que montre le README : gallop run benchmarks/photos.gp, ou gallop run benchmarks/photos.gp -- voiture ecrans
//
// Un robot ouvre les exemples, et photographie ce qu'il voit : un jeu qui tourne, un signal branché, un menu que l'on pose, une faute dans un code, puis un jeu arrêté sur une ligne.
import core;
import editor.code.text;
import maths.space;
import tests.robot;
import widgets;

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

// Le ballon de « conduite » explose dans le but, et la voiture y arrive au turbo.
private method burst() {
    sample("conduite", r => {
        r.named("Voiture").position = vec(-30, 0, -52);
        r.named("Caméra").position = vec(-30, 2.6, -45);
        r.named("Ballon").position = vec(-30, 3, -74);
        r.launch();
        r.step(i => i.setKey(int('w'), 26, true, false));
        r.step(i => i.setKey(0x400000E1, 225, true, false));        // majuscule : le turbo
        r.ed.choose(r.named("Buts"), false);
        wait(r, () => r.ed.chosen()[0].get<Counter>()!.value == 1, "le but");
        wait(r, () => r.ed.world.find("Explosion") != null, "l'explosion");
        r.ed.choose(r.named("Explosion"), false);
        r.follow(20);
        save(r, "particules");
    });
}

// La voiture du stade grimpe au mur au turbo, et la caméra garde le ballon en vue.
private method stadium() {
    sample("stade", r => {
        r.named("Ballon").position = vec(12, 6, -14);
        r.named("Voiture").position = vec(24, 0, -10);
        r.named("Voiture").rotation = vec(0, -65, 0);
        r.ed.choose(r.named("Voiture"), false);
        r.launch();
        r.step(i => i.setKey(int('w'), 26, true, false));
        r.step(i => i.setKey(0x400000E1, 225, true, false));
        wait(r, () => r.ed.chosen()[0].worldPosition().y > 7, "la voiture ne monte pas au mur");
        save(r, "stade");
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

// Les options de « conduite », ouvertes pendant le jeu, et une de ses listes.
private method choices() {
    sample("conduite", r => {
        let middle = (name: string) => { let b = r.named(name).get<Widget>()!.rect(); return [b.x + b.width * 0.7 - 640, b.y + b.height / 2 - 360]; };
        r.ed.choose(r.named("Options"), false);
        r.wait(3);
        let button = middle("Options");
        r.ed.choose(r.named("Ombres"), false);
        r.wait(3);
        let list = middle("Ombres");
        r.launch();
        r.step(i => i.setKey(27, 41, true, false));
        r.follow(3);
        r.step(i => i.setKey(27, 41, false, false));
        for (let at in [button, list]) {
            let a = r.ed.stage.place;
            let s = min(a.width / 1280, a.height / 720);
            r.go(a.x + a.width / 2 + at[0] * s, a.y + a.height / 2 + at[1] * s);
            r.follow(3);
            r.press(1, 1);
            r.follow(3);
            r.release(1);
            r.follow(3);
        }
        save(r, "options");
    });
}

// Le jeu « conduite », que l'on vient de livrer.
private method ship() {
    sample("conduite", r => {
        wait(r, () => !r.ed.isBuilding(), "la construction");
        r.tap("Projet");
        r.tap("menu Exporter le jeu...");
        r.tap("Exporter");
        wait(r, () => r.sees("Recommencer"), "le jeu livré");
        r.go(5, 400);
        save(r, "export");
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

method main(args: string[]) {
    let wants = (name: string) => args.length == 0 || args.contains(name);
    if (wants("chamboule-tout")) { stand(); }
    if (wants("signaux")) { signals(); }
    if (wants("voiture")) { drive(); }
    if (wants("particules")) { burst(); }
    if (wants("stade")) { stadium(); }
    if (wants("ecrans")) { screens(); }
    if (wants("options")) { choices(); }
    if (wants("export")) { ship(); }
    if (wants("code")) { fault(); }
    if (wants("steps")) { steps(); }
}
