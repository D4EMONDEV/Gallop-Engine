// Un singe devant l'éditeur : des gestes au hasard, partout. Rien ne doit planter, et la scène doit rester ce que disent ses annulations et son fichier.
// GRAINES=5..20 GESTES=400 gallop test tests/hasard.gp en fait bien plus ; un échec dit la graine et les derniers gestes.
import core;
import editor.code.text;
import editor.code.tracker;
import platform.input;
import runtime.kinds;
import tests.robot;

private let KEYS = [13, 27, 9, 8, 127, 0x40000042, 0x4000003B, 0x4000004F, 0x40000050, 0x40000051, 0x40000052, 0x4000004A, 0x4000004D, 0x64, 0x74, 0x67, 0x66, 0x61, 0x7A];
private let WORDS = ["a", "piece", "Été", "3", "0", "-4,5", "1e9", "x/y", "\"", "niveau 2", "  ", "spin", "Spin", "..", "é\\n", "cube"];
private let LETTERS = "zzzyydacxvvswk";

private class Monkey {
    let r: Robot;
    let said: string[] = [];                // ses gestes

    constructor(r: Robot) { this.r = r; }

    private method(string?) place() {
        let all = r.ed.ui.places!.keys().filter(k => !k.contains("(F5)") && !k.contains("er pas à pas"));      // jouer demande de construire le jeu : playing.gp s'en charge
        return if (all.length == 0) null else all.pick();
    }
    private method(double[2]) inside(name: string) { let a = r.at(name); return [a.x + random() * a.width, a.y + random() * a.height]; }

    method act() {
        let what = random(1..100);
        let name = place() ?? return;
        let p = inside(name);
        if (what <= 45) { said.push("clic ${name}"); r.click(p[0], p[1]); }
        else if (what <= 50) { said.push("double clic ${name}"); r.doubleTap(name); }
        else if (what <= 58) { said.push("clic droit ${name}"); r.rightClick(p[0], p[1]); }
        else if (what <= 72) {
            let other = place()!;
            let q = if (random(1..3) == 1) [random() * r.ed.ui.width, random() * r.ed.ui.height] else inside(other);
            said.push("tire ${name} vers ${round(q[0])},${round(q[1])}");
            r.drag(p[0], p[1], q[0], q[1]);
        }
        else if (what <= 80) { let w = WORDS.pick(); said.push("tape ${w}"); r.type(w); }
        else if (what <= 90) { let k = KEYS.pick(); said.push("touche ${k}"); r.key(k); }
        else if (what <= 98) { let l = LETTERS[random(0..<LETTERS.length)]; said.push("ctrl ${l}"); r.control(l); }
        else { said.push("molette"); r.go(p[0], p[1]); r.step(i => { i.wheel = random(-3..3); }); }
    }

    // La scène relue de son texte est la même, et tout annuler puis tout refaire y ramène.
    method verify() {
        let d = r.ed.doc;
        let text = d.world.toText();
        let again = newWorld(Input { });
        again.folder = d.world.folder;
        again.foreign = d.world.foreign;
        again.foreignFresh = d.world.foreignFresh;
        again.fromText(text);
        same(again.toText(), text, "relue");
        if (!d.chosen.all(id => d.world.find(id) != null)) { throw EngineError { message: "un objet choisi n'existe plus" }; }
        var count = 0;
        while (d.undoLast() != null) { count++; }
        for (let i in 0..<count) { d.redoLast(); }
        same(d.world.toText(), text, "annulée ${count} fois, puis refaite");
    }
    private method same(now: string, before: string, what: string) {
        if (now == before) { return; }
        let a = now.split("\n");
        let b = before.split("\n");
        for (let i in 0..<min(a.length, b.length)) { if (a[i] != b[i]) { throw EngineError { message: "la scène ${what} a changé, ligne ${i} : « ${b[i]} » est devenu « ${a[i]} »" }; } }
        throw EngineError { message: "la scène ${what} n'a plus la même longueur : ${b.length} lignes, puis ${a.length}" };
    }
}

private method wander(seed: int, count: int) {
    seedRandom(seed);
    robot(r => {
        let m = Monkey(r);
        if (getEnv("GESTES") != null) { eprintln("graine ${seed}"); }
        try {
            for (let i in 1..count) {
                m.act();
                if (getEnv("SUIVRE") != null) { eprintln(m.said.last()); }
                if (i % 40 == 0) { m.verify(); }
            }
        } catch (e: EngineError) { println("Graine ${seed} : ${m.said.slice(max(0, m.said.length - 25), m.said.length).join(" ; ")}"); throw e; }
    });
}

test "des gestes au hasard ne cassent rien" {
    let seeds = (getEnv("GRAINES") ?? "1..3").split("..").map(s => s.toInt()!);
    for (let seed in seeds[0]..seeds[1]) { wander(seed, (getEnv("GESTES") ?? "150").toInt()!); }
}

// --- Dans un code ---

private let BITS = ["a", "(", ")", "{", "}", "[", "\"", "'", "\\", "\${", "/", "*", "//", "/*", " ", ".", ",", ";", "é", "😀", "entity().", "let x = ", "spee", "class A { }", "un\ndeux\n\ttrois", "3.5", "vec("];
private let MOVES = [13, 13, 9, 8, 8, 127, 27, 0x40000042, 0x4000003B, 0x4000003C, 0x40000041, 0x4000004F, 0x40000050, 0x40000051, 0x40000052, 0x4000004A, 0x4000004D, 0x4000004B, 0x4000004E];
private let HELD = [0x400000E0, 0x400000E1, 0x400000E2];
private let CODED = "zzzyyacxvvd//fhgw ";

private class Coder {
    let r: Robot;
    let said: string[] = [];

    constructor(r: Robot) { this.r = r; }

    method act() {
        if (r.ed.codes.front == null) { said.push("ouvre"); r.ed.edit("spin.gp", random(1..12)); r.wait(1); return; }
        let what = random(1..100);
        let a = r.at("code");
        let x = a.x + random() * a.width;
        let y = a.y + random() * a.height;
        if (what <= 40) { let w = BITS.pick(); said.push("tape ${w}"); r.type(w); }
        else if (what <= 60) { let k = MOVES.pick(); said.push("touche ${k}"); r.key(k); }
        else if (what <= 72) { let h = HELD.pick(); let k = MOVES.pick(); said.push("touche ${h - 0x400000E0}+${k}"); r.with(h, k); }
        else if (what <= 84) { let l = CODED[random(0..<CODED.length)]; said.push("ctrl ${l}"); r.control(l); }
        else if (what <= 90) { said.push("clic ${round(x)},${round(y)}"); r.click(x, y); }
        else if (what <= 94) { let u = a.x + random() * a.width; let v = a.y + random() * a.height * 1.2; said.push("choisit de ${round(x)},${round(y)} à ${round(u)},${round(v)}"); r.drag(x, y, u, v); }
        else if (what <= 96) { said.push("molette"); r.go(x, y); r.step(i => { i.wheel = random(-4..4); i.across = random(-2..2); }); }
        else if (what <= 98) { let n = r.ed.ui.places!.keys().filter(k => !k.contains("(F5)")).pick(); said.push("clic ${n}"); r.tap(n); }
        else { said.push("clic droit"); r.rightClick(x, y); }
    }

    // Le curseur reste dans le texte, ses couleurs sont celles d'un texte neuf, et tout annuler puis tout refaire y ramène.
    method verify() {
        for (let p in r.ed.codes.pages) {
            let t = p.text;
            let stops = r.ed.codes.tracker.stops.filter(s => s.path == p.path);
            for (let s in stops) { if (s.line >= t.lines.length || stops.filter(o => o.line == s.line).length > 1) { throw EngineError { message: "un point d'arrêt est perdu, ligne ${s.line + 1} de ${p.path}" }; } }
            let before = t.whole();
            if (t.fit(t.caret) != t.caret || t.fit(t.anchor) != t.anchor) { throw EngineError { message: "le curseur est hors du texte : ${t.caret}" }; }
            for (let m in p.marks) { if (t.fit(m.from) != m.from || t.fit(m.to) != m.to) { throw EngineError { message: "une faute est hors du texte : ${m}" }; } }
            let fresh = Text(before, t.isCode);
            for (let i in 0..<t.lines.length) { if (t.painting(i) != fresh.painting(i)) { throw EngineError { message: "la ligne ${i + 1} a gardé d'anciennes couleurs" }; } }
            if (p.isLocked) { continue; }
            var count = 0;
            while (t.canUndo()) { t.undoLast(); count++; }
            for (let i in 0..<count) { t.redoLast(); }
            if (t.whole() != before) { throw EngineError { message: "tout annuler, puis tout refaire, change ${p.path}" }; }
        }
    }
}

private method scribble(seed: int, count: int, isHelped: bool) {
    seedRandom(seed);
    robot(r => {
        if (isHelped) { hear(r, r.help()); }
        let m = Coder(r);
        if (getEnv("GESTES") != null) { eprintln("graine ${seed}, dans un code"); }
        try {
            for (let i in 1..count) {
                m.act();
                if (getEnv("SUIVRE") != null) { eprintln(m.said.last()); }
                if (i % 40 == 0) { m.verify(); }
            }
            if (isHelped) { hear(r, r.heard()); m.verify(); }
        } catch (e: EngineError) { println("Graine ${seed} : ${m.said.slice(max(0, m.said.length - 25), m.said.length).join(" ; ")}"); throw e; }
    });
}
private method hear(r: Robot, isTrue: bool) { if (!isTrue) { throw EngineError { message: "Gallop ne répond pas. Journal :\n${r.journal()}" }; } }

test "ni dans un code" {
    let seeds = (getEnv("GRAINES") ?? "1..2").split("..").map(s => s.toInt()!);
    for (let seed in seeds[0]..seeds[1]) { scribble(seed, (getEnv("GESTES") ?? "200").toInt()!, seed % 2 == 0); }
}

// Un singe qui suit le jeu pas à pas : il avance, pose et enlève des points, déplie des valeurs, change le code, relance. À la fin, le jeu tourne encore.
private let STEPS = [0x40000043, 0x40000043, 0x40000043, 0x40000044, 0x40000044, 0x4000003E, 0x40000042];
private method track(seed: int, count: int) {
    seedRandom(seed);
    robot(r => {
        let t = r.ed.codes.tracker;
        let said: string[] = [];
        let right = readFile(r.folder + "/spin.gp")!;
        // Joue, avec un code juste.
        let start = () => {
            r.key(27);
            r.key(27);
            if (let p = r.ed.codes.pages.find(p => p.path == "spin.gp")) { p.take(right); }
            r.ed.launchSteps();
            hear(r, r.until(() => r.ed.isRunning()));
        };
        try {
            r.opened("spin.gp", 9);
            r.key(0x40000042);
            for (let i in 1..count) {
                if (!r.ed.isRunning()) { said.push("joue"); start(); }
                let what = random(1..100);
                if (what <= 60) {
                    let k = STEPS.pick();
                    let isShift = random(1..5) == 1;
                    said.push("${if (isShift) "maj " else ""}touche ${k}");
                    if (isShift) { r.with(0x400000E1, k); } else { r.key(k); }
                } else if (what <= 85) {
                    let all = r.ed.ui.places!.keys().filter(k => ["value ", "call ", "stop ", "points", "tab ", "Continuer", "Ligne ", "Entrer", "Sortir", "Surveiller", "Voir ", "menu "].copy().any(w => k.startsWith(w)));
                    if (all.length > 0) { let n = all.pick(); said.push("clic ${n}"); if (random(1..4) == 1) { let a = r.at(n); r.rightClick(a.x + a.width / 2, a.y + a.height * random()); } else { r.tap(n); } }
                } else if (what <= 95) { let w = ["a", "\n", "turns", "speed", "\"", ")"].pick(); said.push("tape ${w}"); if (w == "\n") { r.key(13); } else { r.type(w); } }
                else { said.push("échap"); r.key(27); }
                r.wait(random(1..6));
                if (getEnv("SUIVRE") != null) { eprintln("${said.last()} → ${t.state} ${t.current()?.line ?? -1}"); }
            }
            r.key(27);
            r.key(27);
            for (let s in t.stops.copy()) { t.remove(s); }
            if (!r.ed.isRunning()) { start(); }
            hear(r, r.until(() => { if (t.isHalted()) { t.go(); } return t.state == Trip.Running && r.ed.play!.images > 0; }));
            let from = r.ed.play!.images;
            hear(r, r.until(() => { if (t.isHalted()) { t.go(); } return r.ed.play!.images > from + 3; }));
            r.ed.stop();
            hear(r, r.until(() => !r.ed.isLeaving()));
        } catch (e: EngineError) { println("Graine ${seed} : ${said.slice(max(0, said.length - 25), said.length).join(" ; ")}"); throw e; }
    });
}

test "ni en suivant le jeu pas à pas" {
    let seeds = (getEnv("GRAINES") ?? "1..2").split("..").map(s => s.toInt()!);
    for (let seed in seeds[0]..seeds[1]) { track(seed, (getEnv("GESTES") ?? "120").toInt()!); }
}
