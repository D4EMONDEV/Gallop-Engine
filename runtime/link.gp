// Un jeu dans son propre programme, et l'éditeur qui le montre. Les deux se parlent une fois par image :
//
//     l'éditeur        Ask : ce que tape le joueur, combien de temps passe, d'où l'on regarde, ce que l'on vient de régler
//     le jeu           Answer : ce qui a changé dans son monde ; et l'image, dans une mémoire que les deux voient
//
// L'éditeur ne pose sa question suivante qu'après la réponse : une image n'est donc jamais changée pendant qu'il la lit, et un jeu lent ne le ralentit pas.
// Le jeu lit sur son entrée et répond sur sa sortie. MARK distingue ses réponses de ce qu'il affiche par println.
import core;
import maths.space;
import platform.input;
import scene;

let MARK = "\u{1}";
let LAST = "";                              // à la place d'une question : le jeu se ferme

// Un objet que l'autre ne connaît pas encore, avec ceux qu'il porte.
struct Arrival { parent: int?; rank: int; text: string; }

// Ce qui est arrivé et parti depuis la dernière fois.
struct News {
    gone: int[] = [];
    arrivals: Arrival[] = [];
    sky: Sky? = null;
    scene: PartState[]? = null;             // les composants de la scène elle-même, s'il y en a d'autres

    method(bool) isEmpty() { return gone.length == 0 && arrivals.length == 0 && sky == null && scene == null; }
}

struct PartState { kind: string; data: Json; }

// Comment est un objet en ce moment. `parts` : null si seule sa place intéresse.
struct State { id: int; name: string; place: Vec3; turn: Vec3; size: Vec3; parts: PartState[]? = null; }

// Ce que l'on vient de changer à un objet : seul ce qui n'est pas null.
enum PartChange { Set(rank: int, part: PartState), Add(part: PartState), Remove(rank: int, kind: string) }
struct Change { id: int; name: string? = null; place: Vec3? = null; turn: Vec3? = null; size: Vec3? = null; parts: PartChange[] = []; }

// Ce que montre un clic de l'éditeur : d'où il part, et vers où.
struct Aim { from: Vec3; way: Vec3; }

struct Ask {
    number: int;
    memory: string;                         // le nom de la mémoire commune, et sa taille
    size: int;
    width: int;                             // de l'image, en vrais pixels
    height: int;
    scale: double;
    seconds: double;                        // 0 : le jeu est en pause
    camera: Viewpoint? = null;              // null : par la caméra du joueur
    touches: Touches = Touches { };
    isMuted: bool = false;
    chosen: int[] = [];                     // les objets dont l'éditeur veut l'état
    news: News[] = [];                      // ce que l'on y a ajouté ou retiré à la main, dans l'ordre
    changes: Change[] = [];
    aim: Aim? = null;                       // quel objet est là ?
}

struct Answer {
    number: int;
    width: int;
    height: int;
    played: double;                         // le temps du jeu, puis celui du dessin, en millièmes de seconde
    drawn: double;
    news: News = News { };
    states: State[] = [];
    aimed: int? = null;
    freesMouse: bool = false;               // la souris est au joueur, pour cliquer,
    pointer: Pointer = Pointer.Arrow;       // et voici ce qu'elle montre
    isTyping: bool = false;                 // il écrit dans un champ
    copied: string? = null;                 // ce qu'il vient d'y copier
    keepsEscape: bool = false;              // Échap sert au jeu
    isOver: bool = false;                   // il demande à se fermer
}

// --- Suivre les objets d'un monde ---

private struct Seat { entity: Entity; parent: int?; count: int; }

// Retient ce que l'autre programme sait d'un monde, pour ne lui dire que ce qui change.
class Follower {
    private let world: World;
    private var known: Seat[int] = [];
    private var changes: int = -1;
    private var sky: Sky;

    // L'autre a le même monde en ce moment.
    constructor(w: World) {
        world = w;
        sky = w.sky;
        learn();
    }

    method learn() {
        known = [];
        known[0] = seatOf(world.scene());
        for (let e in world.all()) { known[e.id] = seatOf(e); }
        changes = world.changes;
        sky = world.sky;
    }
    private static method(Seat) seatOf(e: Entity) { return Seat { entity: e, parent: e.parent()?.id, count: e.all().length }; }

    method(Entity?) find(id: int) { return known[id]?.entity; }

    // Ce qui a changé depuis. `hasParts` compte aussi les composants ajoutés ou retirés : l'objet entier est alors renvoyé.
    method(News) look(hasParts: bool) {
        var n = News { };
        if (world.sky != sky) { sky = world.sky; n.sky = sky; }
        if (world.changes == changes) { return n; }
        let now: Seat[int] = [];
        let isSent: bool[int] = [];
        let scene = seatOf(world.scene());
        now[0] = scene;
        if (known[0]?.entity != scene.entity || hasParts && known[0]?.count != scene.count) { n.scene = partsOf(world, scene.entity); }
        for (let e in world.all()) {
            let s = seatOf(e);
            now[e.id] = s;
            let old = known[e.id];
            let isSame = old != null && old.entity == e && old.parent == s.parent && (!hasParts || old.count == s.count);
            let isWithParent = if (let p = s.parent) isSent[p] ?? false else false;
            if (isSame && !isWithParent) { continue; }
            isSent[e.id] = true;
            if (old != null) { n.gone.push(e.id); }
            if (!isWithParent) { n.arrivals.push(Arrival { parent: s.parent, rank: world.rankOf(e), text: world.wholeTextOf(e) }); }
        }
        for (let id in known.keys()) { if (now[id] == null) { n.gone.push(id); } }
        known = now;
        changes = world.changes;
        return n;
    }

    // Fait de même dans ce monde-ci.
    method apply(n: News) {
        if (let s = n.sky) { world.sky = s; }
        if (n.gone.length > 0 || n.arrivals.length > 0) { world.rebuilding(() => replace(n)); }
        if (let parts = n.scene) { setParts(world, world.scene(), parts); }
        learn();
    }
    private method replace(n: News) {
        for (let id in n.gone) {
            let e = known[id]?.entity ?? continue;
            if (e.parent() != null || world.tops().contains(e)) { world.delete(e); }
        }
        for (let a in n.arrivals) {
            let holder = if (let id = a.parent) world.find(id) else null;
            if (a.parent != null && holder == null) { continue; }           // celui qui le portait vient de partir
            let room = if (let h = holder) h.children().length else world.tops().length;
            world.fromText(a.text, holder, min(a.rank, room), false);
        }
    }
}

// --- L'état d'un objet ---

private method(PartState[]) partsOf(w: World, e: Entity) { return e.all().map(p => PartState { kind: w.kindOf(p), data: w.dataOf(p) }); }

method(State) stateOf(w: World, e: Entity, hasParts: bool) {
    return State { id: e.id, name: e.name, place: e.position, turn: e.rotation, size: e.scale,
        parts: if (hasParts) partsOf(w, e) else null };
}

// Le met dans cet état.
method setState(w: World, e: Entity, s: State) {
    e.name = s.name;
    e.position = s.place;
    e.rotation = s.turn;
    e.scale = s.size;
    if (let parts = s.parts) { setParts(w, e, parts); }
}
private method setParts(w: World, e: Entity, parts: PartState[]) {
    while (e.all().length > parts.length) { e.replace(e.all().length - 1, null); }
    for (let i, p in parts) {
        if (i == e.all().length) { e.add(w.read(p.kind, p.data)); }
        else if (w.kindOf(e.all()[i]) != p.kind || w.dataOf(e.all()[i]) != p.data) { e.replace(i, w.read(p.kind, p.data)); }
    }
}

// Ce qui est différent entre deux états du même objet ; null si rien ne l'est.
method(Change?) changeOf(a: State, b: State) {
    let c = Change { id: a.id, name: if (a.name != b.name) b.name else null, place: if (a.place != b.place) b.place else null,
        turn: if (a.turn != b.turn) b.turn else null, size: if (a.size != b.size) b.size else null };
    let old = a.parts ?? [];
    let new = b.parts ?? [];
    if (new.length < old.length) {
        // Le premier qui manque, autant de fois qu'il le faut.
        var i = 0;
        let left = old.copy();
        while (left.length > new.length) {
            while (i < new.length && left[i] == new[i]) { i++; }
            c.parts.push(PartChange.Remove(i, left[i].kind));
            left.removeAt(i);
        }
    } else {
        for (let i, p in new) { if (i >= old.length) { c.parts.push(PartChange.Add(p)); } else if (old[i] != p) { c.parts.push(PartChange.Set(i, p)); } }
    }
    return if (c.name == null && c.place == null && c.turn == null && c.size == null && c.parts.length == 0) null else c;
}

// Fait ce changement, sauf ce qui n'a plus de sens : un composant qui n'est plus là.
method applyChange(w: World, e: Entity, c: Change) {
    e.name = c.name ?? e.name;
    e.position = c.place ?? e.position;
    e.rotation = c.turn ?? e.rotation;
    e.scale = c.size ?? e.scale;
    let isThere = (rank: int, kind: string) => rank < e.all().length && w.kindOf(e.all()[rank]) == kind;
    for (let p in c.parts) {
        match (p) {
            Set(rank, part) => { if (isThere(rank, part.kind)) { e.replace(rank, w.read(part.kind, part.data)); } }
            Add(part) => { e.add(w.read(part.kind, part.data)); }
            Remove(rank, kind) => { if (isThere(rank, kind)) { e.replace(rank, null); } }
        }
    }
}
