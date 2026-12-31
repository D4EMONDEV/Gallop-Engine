// Un singe devant l'éditeur : des gestes au hasard, partout. Rien ne doit planter, et la scène doit rester ce que disent ses annulations et son fichier.
// GRAINES=5..20 GESTES=400 gallop test tests/hasard.gp en fait bien plus ; un échec dit la graine et les derniers gestes.
import core;
import platform.input;
import runtime.kinds;
import tests.robot;

private let KEYS = [13, 27, 9, 8, 127, 0x4000003B, 0x4000004F, 0x40000050, 0x40000051, 0x40000052, 0x4000004A, 0x4000004D, 0x64, 0x74, 0x67, 0x66, 0x61, 0x7A];
private let WORDS = ["a", "piece", "Été", "3", "0", "-4,5", "1e9", "x/y", "\"", "niveau 2", "  ", "spin", "Spin", "..", "é\\n", "cube"];
private let LETTERS = "zzzyydacxvvswk";

private class Monkey {
    let r: Robot;
    let said: string[] = [];                // ses gestes

    constructor(r: Robot) { this.r = r; }

    private method(string?) place() {
        let all = r.ed.ui.places!.keys().filter(k => !k.contains("(F5)"));      // jouer demande de construire le jeu : playing.gp s'en charge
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
        let text = d.world.copyText();
        let again = newWorld(Input { });
        again.folder = d.world.folder;
        again.foreign = d.world.foreign;
        again.fromText(text);
        same(again.copyText(), text, "relue");
        if (!d.chosen.all(id => d.world.find(id) != null)) { throw EngineError { message: "un objet choisi n'existe plus" }; }
        var count = 0;
        while (d.undoLast() != null) { count++; }
        for (let i in 0..<count) { d.redoLast(); }
        same(d.world.copyText(), text, "annulée ${count} fois, puis refaite");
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
