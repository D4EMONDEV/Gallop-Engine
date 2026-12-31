// Les jeux d'exemple, essayés dans l'éditeur comme par quelqu'un.
import asset.sound;
import core;
import editor.guide;
import maths.space;
import tests.robot;

// Ouvre une copie de cet exemple.
private method sample(name: string, action: (Robot) => void) {
    let folder = createTempFolder()! + "/${name}";
    let from = "samples/${name}/";
    for (let f in filesOf(from)) {
        createFolder(folder + "/" + f.substring(0, f.lastIndexOf("/") ?? 0));
        if (!copyFile(from + f, folder + "/" + f)) { throw EngineError { message: "impossible de copier ${f}" }; }
    }
    writeFile(folder + "/gallop.toml", readFile(from + "gallop.toml")!.replace("../..", fullPath(".")!));
    copyFolder("packages", folder + "/packages");
    copyFile("gallop.lock", folder + "/gallop.lock");
    action(Robot(folder));
}

test "au chamboule-tout, une balle bien lancée fait tomber les boîtes" {
    sample("chamboule-tout", r => {
        let top = r.ed.world.all().filter(e => e.name == "Boîte").last();
        let from = top.worldPlace();
        check(from.y > 2.4 && r.ed.world.all().filter(e => e.name == "Boîte").length == 10);
        r.ed.choose(top, false);
        check(r.launch());
        check(r.follow(20));
        check(top.id == r.ed.chosen()[0].id && r.ed.chosen()[0].worldPlace().distance(from) < 0.02);     // la pile tient toute seule
        r.press(1, 1);
        check(r.follow(90));
        r.release(1);
        check(r.until(() => r.ed.chosen()[0].worldPlace().distance(from) > 0.5));
        check(r.until(() => r.ed.chosen()[0].worldPlace().y < 1));
        if (let p = getEnv("PHOTO")) { r.photo(p); }
        check(r.ed.isRunning() && r.journal() == "");
    });
}

test "la première salle se joue" {
    sample("premiere-salle", r => {
        check(r.launch() && r.follow(20));
        check(r.ed.isRunning() && r.journal() == "");
    });
}

test "les sons des exemples se lisent tous" {
    for (let f in ["boite", "gagne", "lancer", "orgue"]) { check(readSound("samples/chamboule-tout/sons/${f}.ogg", true).strip(0)!.size > 1000); }
}
