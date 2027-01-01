// Quelqu'un devant l'éditeur, pour les essais : un robot clique, tire et tape dans une fenêtre que l'on ne voit pas.
import core;
import editor.code.page;
import editor.code.text;
import editor.editor;
import editor.guide;
import editor.panels;
import editor.project;
import maths.space;
import platform.input;
import scene;

let F2 = 0x4000003B;
let F5 = 0x4000003E;
let F9 = 0x40000042;
let DELETE = 127;
private let CONTROL = 0x400000E0;
let SHIFT = 0x400000E1;

class Robot {
    let ed: Editor;
    let folder: string;
    private var x: double = 0;
    private var y: double = 0;

    constructor(folder: string) {
        this.folder = folder;
        let e = Editor(folder + "/", "Essai", true);
        ed = e;
        e.elapsed = 1 / 60.0;
        e.isLazy = true;
        e.isHelped = false;
        e.elsewhere = path => { };
        e.reach = path => { };
        e.discard = path => deleteFile(path);
        e.ui.places = [];
        openIn(e);
        wait(2);
    }

    method step(act: (Input) => void) {
        let input = ed.screen.input;
        ed.screen.read();
        input.mouseX = x;
        input.mouseY = y;
        act(input);
        ed.frame();
    }
    method wait(count: int) { for (let i in 1..count) { step(i => { }); } }
    // Attend que cela arrive, en images de l'éditeur ; false si rien ne vient en vingt secondes.
    method(bool) until(isDone: () => bool) {
        let end = clock() + 20;
        while (!isDone() && clock() < end) { wait(1); }
        return isDone();
    }
    // Joue, une fois le jeu construit, et jusqu'à ce qu'il ait donné ses premières images.
    method(bool) launch() { key(F5); return until(() => (ed.play?.images ?? 0) > 3); }
    // Attend que le jeu ait donné encore quelques images : il est parfois bien plus lent que l'éditeur.
    method(bool) follow(count: int) { let from = ed.play!.images; return until(() => ed.play!.images >= from + count); }
    // La vitesse du cube, un composant dont l'éditeur n'a pas la classe.
    method(double) speed() { return ed.world.dataOf(named("Cube").all().last())["speed"].toDouble() ?? -1; }
    method(string) journal() { return ed.journal(); }
    method go(x: double, y: double) { this.x = x; this.y = y; wait(1); }
    method press(button: int, clicks: int) { step(i => { i.clicks = clicks; i.setButton(button, true); }); }
    method release(button: int) { step(i => i.setButton(button, false)); }
    method click(x: double, y: double) { go(x, y); press(1, 1); release(1); wait(1); }
    method rightClick(x: double, y: double) { go(x, y); press(3, 1); release(3); wait(1); }
    method drag(x: double, y: double, toX: double, toY: double) {
        go(x, y);
        press(1, 1);
        for (let k in 1..6) { go(x + (toX - x) * k / 6, y + (toY - y) * k / 6); }
        release(1);
        wait(1);
    }
    method type(text: string) { step(i => { i.typed = text; }); }
    method key(code: int) { step(i => i.setKey(code, 0, true, false)); step(i => i.setKey(code, 0, false, false)); }
    method with(holding: int, code: int) { step(i => i.setKey(holding, 0, true, false)); key(code); step(i => i.setKey(holding, 0, false, false)); }
    method control(letter: char) { with(CONTROL, int(letter)); }

    method(Entity) named(name: string) { return ed.world.find(name) ?? throw EngineError { message: "« ${name} » n'est pas dans la scène" }; }
    method(string) names() { return ed.world.all().map(e => e.name).join(", "); }
    // Où est cet élément : le nom d'un bouton, « object Cube », « menu Boule »...
    method(Area) at(name: string) { return ed.ui.places![name] ?? throw EngineError { message: "« ${name} » ne se voit pas : ${ed.ui.places!.keys().join(", ")}" }; }
    method(bool) sees(name: string) { return ed.ui.places![name] != null; }
    method tap(name: string) { let a = at(name); click(a.x + a.width / 2, a.y + a.height / 2); }
    method doubleTap(name: string) {
        let a = at(name);
        go(a.x + a.width / 2, a.y + a.height / 2);
        for (let i in 1..2) { press(1, i); release(1); }
        wait(1);
    }
    // Tire cet élément de tant de pixels.
    method pull(name: string, x: double, y: double) { let a = at(name); drag(a.x + a.width / 2, a.y + a.height / 2, a.x + a.width / 2 + x, a.y + a.height / 2 + y); }
    // Tire cet élément sur un autre : 0 en haut de celui-ci, 1 en bas.
    method bring(name: string, to: string, part: double) {
        let a = at(name);
        let b = at(to);
        drag(a.x + 60, a.y + a.height / 2, b.x + 60, b.y + b.height * part);
    }
    // Où l'on voit ce point du monde, dans la fenêtre.
    method(Vec3) seen(p: Vec3) { let a = ed.stage.place; let s = ed.stage.camera.onImage(p, a.width, a.height)!; return vec(s.x + a.x, s.y + a.y, s.z); }
    // --- Dans un code ---

    // Ouvre ce code, le curseur au bout de cette ligne.
    method(Page) opened(file: string, line: int) {
        ed.edit(file, line);
        wait(1);
        let p = ed.codes.front!;
        p.text.go(placeAt(line - 1, p.text.lines[line - 1].length), false);
        wait(1);
        return p;
    }
    // Une touche à la fois, comme quelqu'un.
    method write(text: string) { for (let c in text) { if (c == '\n') { key(13); } else { type("${c}"); } } }
    // Gallop suit ce que l'on écrit. Le jeu se construit d'abord : c'est ce qui apporte ses paquets.
    method(bool) help() {
        ed.isHelped = true;
        ed.build();
        return until(() => !ed.isBuilding());
    }
    // Attend que Gallop ait fini de répondre.
    method(bool) heard() { wait(1); let isDone = until(() => !ed.codes.server.isBusy()); wait(1); return isDone; }
    // La souris s'attarde sur cette lettre.
    method rest(at: Place) {
        let a = ed.codes.front!.seen(at);
        go(a.x + a.width / 2, a.y + a.height / 2);
        sleep(0.4);
        wait(1);
        heard();
    }

    // Pour regarder ce que voit le robot : r.photo("/tmp/vue.png").
    method photo(path: string) { ed.ui.front.photo(path); wait(1); }
}

method robot(action: (Robot) => void) {
    let folder = createTempFolder()!;
    createProject(folder + "/jeu");
    action(Robot(folder + "/jeu"));
}

// Ouvre une copie de cet exemple.
method sample(name: string, action: (Robot) => void) {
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

// Où commence ce mot, la première fois qu'il est dans ce code.
method(Place) placeIn(p: Page, word: string) {
    for (let i, l in p.text.lines) { if (let c = l.indexOf(word)) { return placeAt(i, c); } }
    throw EngineError { message: "« ${word} » n'est pas dans ${p.path}" };
}
