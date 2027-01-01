// Le jeu, quand l'éditeur le fait tourner : dans son propre programme, sans fenêtre. Voir runtime/link.gp.
//
// Une faute du jeu, une boucle sans fin ou un arrêt du débogueur ne touchent ainsi que lui.
import blocks;
import audio;
import particles;
import platform.controls;
import platform.input;
import platform.shared;
import render.front;
import runtime.aim;
import runtime.kinds;
import runtime.link;
import runtime.play;
import runtime.view;
import scene;
import settings;

private let PATIENCE = 2.0;                 // ce qu'il a pour se fermer de lui-même, en secondes

class Guest {
    private let world: World;
    private let front: Front;
    private let view: View;
    private let follower: Follower;
    private var memory: Shared? = null;

    constructor(scene: string, know: (World) => void) {
        let f = Front(null);
        front = f;
        let v = View(f);
        view = v;
        let input = Input { };
        input.use(readControls(CONTROLS_FILE));
        let w = newWorld(input, v.files);
        world = w;
        know(w);
        w.use(readProject(PROJECT_FILE));
        w.recallSettings();
        w.load(scene);
        follower = Follower(w);             // l'éditeur part de la même scène
        w.begin();
    }

    // Jusqu'à ce que l'éditeur s'en aille. Une tâche à part lit ce qu'il demande : même pris dans une boucle sans fin, le jeu s'arrête alors avec lui.
    method run() {
        let asked = Channel<string>();
        start(() => {
            while (true) {
                let line = readLine() ?? break;
                asked.send(line);
                if (line == LAST) { break; }
            }
            asked.close();
            sleep(PATIENCE);
            exit(0);
        });
        while (true) {
            let text = asked.receive() ?? LAST;
            if (text == LAST) { world.finish(); exit(0); }         // sans attendre l'autre tâche : l'éditeur, lui, attend
            let r = answer(fromJson<Ask>(text));
            for (let p in view.files.problems) { eprintln(p); }
            view.files.problems.clear();
            println(MARK + toJson(r));
        }
    }

    private method(Answer) answer(t: Ask) {
        world.input.take(t.touches);
        for (let n in t.news) { follower.apply(n); }
        for (let c in t.changes) { if (let e = follower.find(c.id)) { applyChange(world, e, c); } }
        let start = clock();
        if (world.sounds is Mixer(m)) { m.isMuted = t.isMuted; }
        if (t.seconds > 0 && !world.isOver) { advance(world, t.seconds); } else { world.sounds?.hold(); }
        let middle = clock();
        draw(t);
        let end = clock();
        return Answer { number: t.number, width: t.width, height: t.height, played: (middle - start) * 1000, drawn: (end - middle) * 1000,
            news: follower.look(true), states: states(t), aimed: if (let a = t.aim) aimed(a) else null,
            freesMouse: world.freesMouse(), pointer: world.screens?.pointer() ?? Pointer.Arrow, isTyping: world.screens?.isTyping() ?? false, copied: copied(), keepsEscape: world.keepsEscape(), isOver: world.isOver };
    }

    // Ce que le joueur vient de copier : ce programme n'a pas de fenêtre, et donc pas le presse-papiers de l'ordinateur.
    private method(string?) copied() {
        let c = world.input.clipboard;
        if (!c.hasNew) { return null; }
        c.hasNew = false;
        return c.text;
    }

    private method draw(t: Ask) {
        front.begin(t.width, t.height);
        view.isEditing = t.camera != null;
        if (let c = t.camera) { view.draw(world, c, 0, 0, t.width, t.height); } else { play(world, view, front, t.scale, 0, 0, t.width, t.height); }
        let image = front.develop();
        if (memory == null || memory!.name != t.memory) { memory = Shared(t.memory, t.size, false); }
        memory!.write(image.place(), t.width * t.height * 4);
    }

    private method(int?) aimed(a: Aim) {
        var best: int? = null;
        var nearest = 1e30;
        for (let e in world.all()) {
            let t = hit(e, a.from, a.way, view.files) ?? continue;
            if (t < nearest) { nearest = t; best = e.id; }
        }
        return best;
    }

    // Ce que l'éditeur montre : les objets choisis, le dernier avec ses composants ; et, vu par sa caméra, ceux qui n'ont pas de forme. Une place se
    // compte à partir de celui qui porte l'objet : les porteurs viennent donc aussi.
    private method(State[]) states(t: Ask) {
        let all: State[] = [];
        let isTold: bool[int] = [];
        let tell = (e: Entity, hasParts: bool) => {
            if (!(isTold[e.id] ?? false)) { isTold[e.id] = true; all.push(stateOf(world, e, hasParts)); }
            var p = e.parent();
            while (p != null && !(isTold[p.id] ?? false)) { isTold[p.id] = true; all.push(stateOf(world, p, false)); p = p.parent(); }
        };
        if (t.chosen.length > 0) { if (let e = follower.find(t.chosen.last())) { tell(e, true); } }
        for (let id in t.chosen) { if (let e = follower.find(id)) { tell(e, false); } }
        if (t.camera != null) {
            for (let l in world.group<Light>()) { tell(l.entity(), false); }
            for (let l in world.group<Camera>()) { tell(l.entity(), false); }
            for (let p in world.group<ParticleSystem>()) { tell(p.entity(), false); }
        }
        return all;
    }
}

// Chaque classe de composants du jeu, et ce que contient un composant neuf.
method(string) partsOf(know: (World) => void) {
    let w = newWorld(Input { });
    let ours = w.known().length;
    know(w);
    let all: Block[] = [];
    for (let i, k in w.known()) { if (i >= ours) { all.push(Block { kind: k.name, fields: w.dataOf(k.make()).fields() }); } }
    return Block { blocks: all }.text();
}
