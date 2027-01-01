// Les objets d'un monde qui se touchent : à chaque pas, ce que le jeu a changé, qui rencontre qui, puis où chacun se retrouve.
import asset.files;
import maths.space;
import physics;
import physics.clash;
import physics.gap;
import physics.hull;
import physics.mesh;
import physics.pair;
import physics.piece;
import physics.shapes;
import physics.solver;
import physics.tree;
import physics.wheel;
import scene;
import vehicle;

private let NEAR = 0.02;                    // on prépare un contact un peu avant que deux masses se touchent
private let TOUCH = 0.005;                  // elles se touchent,
private let APART = 0.02;                   // et ne se touchent plus
private let REACH = 0.03;                   // un marcheur touche ce qui est à cette distance de lui
private let LAZY = 0.002;                   // un pas plus court attend le suivant
private let CALM = 0.05;                    // en dessous de cette vitesse, une masse finit par s'endormir,
private let PATIENCE = 0.5;                 // au bout de ce temps
private let STAY = 0.001;                   // deux masses qui ont bougé de moins que cela se touchent encore de la même façon
private let SPOT = 0.04;                    // deux points plus proches que cela, d'un pas à l'autre, n'en font qu'un
private let CRATE = 100.0;                  // ce que pèse un mètre cube, quand le jeu ne dit rien
private let DEEP = 0.01;                    // ce qu'une masse très rapide peut entrer dans un mur, avant que le choc ne l'en fasse sortir
private let LEAP = 1.0;                     // un objet que le jeu déplace de plus d'un mètre en un pas y saute, sans rien pousser

// Un objet qui se touche, et tout ce qui en fait partie.
class Thing {
    let entity: Entity;
    let mass: Mass = Mass { };
    let body: RigidBody?;                   // null s'il ne tombe pas
    let parts: Touchable[] = [];
    let next: Touchable[] = [];             // les mêmes, relus quand le monde change
    let looks: Look[] = [];
    let met: int[Entity] = [];              // ceux qu'il touche, et par combien de morceaux
    var center: Vec3 = Vec3 { };            // son centre de gravité, vu de l'objet
    var place: Vec3 = Vec3 { };             // où l'objet était au dernier pas, vu de celui qui le porte,
    var turn: Vec3 = Vec3 { };
    var world: Vec3 = Vec3 { };             // et dans le monde
    var worldTurn: Turn = Turn { };
    var velocity: Vec3 = Vec3 { };
    var spin: Vec3 = Vec3 { };
    var target: Vec3 = Vec3 { };            // où le jeu le mène, pendant ce pas
    var targetTurn: Turn = Turn { };
    var weight: double = 0;
    var lowered: Vec3 = Vec3 { };           // de combien le jeu a décalé son centre de gravité
}

// Ce dont dépend la forme d'un morceau : s'il change, on le refait.
private struct Look { size: Vec3; middle: Vec3; whole: Vec3; outline: ColliderShape; form: Form?; shape: Shape?; }

// Ce qu'un solide en mouvement rencontre.
struct Cast {
    far: double;                            // ce qu'il parcourt avant de toucher
    side: Vec3;                             // vers où l'obstacle repousse
    place: Vec3;
    piece: Piece;
}

private struct Event { to: Entity; other: Entity; isStart: bool; }

class Rigid implements Forces {
    let files: Files;
    var things: Thing[] = [];
    private var thingOf: Thing[Entity] = [];
    private let shapes: Shapes;
    private let still: Tree = Tree { };
    private let lively: Tree = Tree { };
    private var pairs: Pair[] = [];
    private let pairOf: Pair[int] = [];
    private let clash: Clash = Clash { };
    private let bag: Bag = Bag { };
    private let solver: Solver = Solver { };
    private let found: Piece[] = [];
    private let facets: int[] = [];
    private let body: Core = Core { };      // ce que l'on fait avancer : une masse très rapide,
    private let probe: Core = Core { };     // une boule ou une gélule,
    private let mover: Core = Core { };     // et l'un ou l'autre, là où il en est
    private let facet: Piece;               // le triangle d'un décor que l'on regarde
    private let walkers: Piece;             // une gélule d'essai
    private let events: Event[] = [];
    private let busy: Pair[] = [];          // les paires qui se touchent, ou presque, à ce pas
    private var idle: Touchable[] = [];     // ceux qui ne servent pas en ce moment
    private var changes: int = -1;          // ce que valait world.changes
    private var lastId: int = 0;
    private var lastIsland: int = 0;
    private var owed: double = 0;
    private var age: int = 0;
    private let rollers: Roller[] = [];
    private var idleWheels: WheelCollider[] = [];           // celles qui ne servent pas en ce moment
    private let links: Link[] = [];         // ce qui tient des masses ensemble, à ce pas
    var searching: double = 0;              // ce qu'ont pris, en secondes, la recherche des chocs
    var solving: double = 0;                // et leur calcul
    var touches: int = 0;                   // combien de contacts

    constructor(files: Files) {
        this.files = files;
        shapes = Shapes { files: files };
        let m = Mass { };
        let none = Trigger { };
        facet = hullPiece(m, none, Hull(triangleMould(), [vec(0, 0, 0), vec(1, 0, 0), vec(0, 1, 0)]), null, 0);
        walkers = roundPiece(m, none, [vec(0, 0, 0), vec(0, 1, 0)], 0.5);
    }

    // Une masse et ses morceaux se tiennent l'un l'autre : sans cela, ils resteraient en mémoire.
    destructor() { for (let t in things) { t.mass.pieces.clear(); } }

    // --- Ce que le jeu a changé ---

    // Retrouve qui se touche, si des objets ou des composants sont arrivés ou partis.
    method refresh(world: World) {
        if (changes == world.changes && !hasStirred()) { return; }
        changes = world.changes;
        let before = thingOf;
        let all: Thing[] = [];
        let now: Thing[Entity] = [];
        idle = [];
        for (let p in world.group<Touchable>()) {
            if (!p.isPlaying()) { idle.push(p); continue; }
            let body = bodyOf(p);
            let e = body?.entity() ?? p.entity();
            let t = now[e] ?? {
                let old = before[e];
                let t = if (old != null && old.body == body) old else Thing { entity: e, body: body };
                t.next.clear();
                now[e] = t;
                all.push(t);
                give t;
            };
            t.next.push(p);
        }
        for (let t in things) { if (now[t.entity] != t) { drop(t); } }
        things = all;
        thingOf = now;
        for (let t in all) { if (t.parts != t.next) { t.parts.clear(); t.parts.pushAll(t.next); build(t); } else { for (let i, p in t.parts) { if (lookOf(p).shape != t.looks[i].shape) { build(t); break; } } } }
        findWheels(world);
    }

    // Les roues, et la voiture de chacune.
    private method findWheels(world: World) {
        let before = rollers.copy();
        rollers.clear();
        idleWheels = [];
        for (let w in world.group<WheelCollider>()) {
            let t = if (w.isPlaying()) carOf(w) else null;
            if (t == null) { idleWheels.push(w); continue; }
            let known = before.find(r => r.wheel == w && r.whole == t);
            if (known != null) { rollers.push(known); continue; }
            for (let r in before) { if (r.wheel == w) { r.release(); } }
            let r = Roller { wheel: w, whole: t };
            r.settle(files);
            rollers.push(r);
            wake(t.mass);
        }
        for (let r in before) { if (idleWheels.contains(r.wheel)) { r.release(); } }
        for (let r in rollers) { r.count = rollers.filter(o => o.whole == r.whole).length; }
    }
    private method(Thing?) carOf(w: WheelCollider) {
        var e = w.entity().parent();
        while (e != null) { if (let t = thingOf[e]) { if (t.body != null) { return t; } } e = e.parent(); }
        return null;
    }
    method(Roller?) rollerOf(w: WheelCollider) { return rollers.find(r => r.wheel == w); }

    // Un composant que l'on vient d'éteindre ou de rallumer ne change pas le nombre d'objets.
    private method(bool) hasStirred() {
        for (let p in idle) { if (p.isPlaying()) { return true; } }
        for (let w in idleWheels) { if (w.isPlaying() && carOf(w) != null) { return true; } }
        for (let r in rollers) { if (!r.wheel.isPlaying()) { return true; } }
        for (let t in things) { for (let p in t.parts) { if (!p.isPlaying()) { return true; } } }
        return false;
    }

    // Le corps dont ce solide fait partie : le sien, ou celui de l'objet le plus proche qui le porte.
    private static method(RigidBody?) bodyOf(p: Touchable) {
        if (p is RigidBody(b)) { return b; }
        if (p is CharacterController) { return null; }
        var e: Entity? = p.entity();
        while (e != null) {
            if (let b = e.get<RigidBody>()) { if (b.isPlaying()) { return b; } }
            e = e.parent();
        }
        return null;
    }

    private method drop(t: Thing) {
        for (let p in t.mass.pieces) { forget(p); }
        t.mass.pieces.clear();
        t.met.clear();
    }

    private method forget(p: Piece) {
        for (let q in pairs) { if (q.a == p || q.b == p) { part(q); } }
        for (let r in rollers) { if (r.ground == p) { r.ground = null; wake(r.whole.mass); } }
        pairs = pairs.filter(q => q.a != p && q.b != p);
        if (p.node >= 0) { treeOf(p).remove(p.node); p.node = -1; }
    }

    // Deux morceaux ne se rencontrent plus.
    private method part(q: Pair) {
        pairOf.remove(q.key);
        if (q.contacts.length > 0) { wake(q.a.mass); wake(q.b.mass); }
        if (q.isTouching) { tell(q, false); }
    }

    private method(Tree) treeOf(p: Piece) { return if (p.isLively) lively else still; }

    // Refait ses morceaux.
    private method build(t: Thing) {
        let m = t.mass;
        for (let p in m.pieces) { forget(p); }
        m.pieces.clear();
        t.looks.clear();
        readPose(t);
        m.place = t.world;
        m.turn = t.worldTurn;
        let free = t.body != null;
        let pieces: Piece[] = [];
        for (let p in t.parts) {
            t.looks.push(lookOf(p));
            if (p is CharacterController(w)) {
                let radius = min(w.body.x, w.body.z) / 2;
                let half = max(0, w.body.y / 2 - radius);
                let q = roundPiece(m, p, if (half > 0) [vec(0, -half, 0), vec(0, half, 0)] else [vec(0, 0, 0)], radius);
                q.isWalker = true;
                q.isLively = true;
                pieces.push(q);
            } else if (p is Skin(s)) {
                let q = shapes.make(m, s, t.world, t.worldTurn, !free && p is Collider) ?? continue;
                q.isGhost = p is Trigger;
                if (p is Collider(solid)) { q.grip = solid.friction; q.bounce = solid.bounce; }
                q.isLively = free;
                pieces.push(q);
            }
        }
        if (let b = t.body) { weigh(t, b, pieces); }
        for (let p in pieces) {
            lastId++;
            p.id = lastId;
            p.home = p.part.entity();
            p.whole = t.entity;
            m.pieces.push(p);
            if (p.sort != Sort.Mesh) { p.settle(); }
            track(p, 0);
        }
        wake(m);
    }

    // Son centre de gravité, et ce qui résiste à le faire tourner. Ses morceaux sont ensuite comptés à partir de ce centre.
    private method weigh(t: Thing, b: RigidBody, pieces: Piece[]) {
        let w = Heft { };
        for (let p in pieces) { if (!p.isGhost) { if (let h = p.hull) { w.add(h); } else { w.add(p.ends[0], p.ends.last(), p.radius); } } }
        let m = t.mass;
        t.lowered = b.centerOfMass;
        t.center = w.middle().plus(t.worldTurn.back().apply(t.entity.pose().way(b.centerOfMass)));
        for (let i, p in pieces) {
            let shift = (q: Vec3) => q.minus(t.center);
            let moved = if (let h = p.hull) hullPiece(m, p.part, Hull(h.mould, h.points.map(shift)), if (p.sort == Sort.Box) p.half else null, p.radius)
                else roundPiece(m, p.part, p.ends.map(shift), p.radius);
            moved.isGhost = p.isGhost; moved.grip = p.grip; moved.bounce = p.bounce; moved.isLively = true;
            pieces[i] = moved;
        }
        m.place = t.world.plus(t.worldTurn.apply(t.center));
        t.weight = if (b.mass > 0) b.mass else max(1e-3, w.volume * CRATE);
        m.ease = 1 / t.weight;
        if (b.freezeRotation || w.volume <= 0) { m.local = [0.0; 6]; } else { let i = inverted(w.inertia(t.weight)); for (let k in 0..5) { m.local[k] = i[k]; } }
        m.aim();
        m.thin = 1e300;
        m.wide = 0;
        for (let p in pieces) {
            if (p.isGhost) { continue; }
            if (let h = p.hull) {
                for (let i, n in h.sides) { m.thin = min(m.thin, max(1e-3, h.points[h.mould.faces[i][0]].dot(n))); }
                for (let q in h.points) { m.wide = max(m.wide, q.length()); }
            } else { m.thin = min(m.thin, p.radius); for (let q in p.ends) { m.wide = max(m.wide, q.length() + p.radius); } }
        }
        if (m.wide == 0) { m.thin = 0.1; m.wide = 0.1; }
    }

    private static method(Look) lookOf(p: Touchable) {
        let e = p.entity();
        if (p is Skin(s)) {
            let shape = if (s.shape == ColliderShape.Same) e.get<Shape>() else null;
            return Look { size: s.size, middle: s.center, whole: e.scale, outline: s.shape, form: shape?.form, shape: shape };
        }
        return Look { size: if (p is CharacterController(w)) w.body else Vec3 { }, middle: Vec3 { }, whole: e.scale, outline: ColliderShape.Same, form: null, shape: null };
    }

    // Sa forme dépend-elle encore de ce que l'on avait vu ?
    private static method(bool) isAlike(p: Touchable, l: Look) {
        if (p.entity().scale != l.whole) { return false; }
        if (p is Skin(s)) { return s.size == l.size && s.center == l.middle && s.shape == l.outline && l.shape?.form == l.form; }
        return if (p is CharacterController(w)) w.body == l.size else true;
    }

    private static method readPose(t: Thing) {
        let e = t.entity;
        t.place = e.position;
        t.turn = e.rotation;
        t.world = e.worldPosition();
        t.worldTurn = turnOfEntity(e);
    }

    // Ce que le jeu a déplacé, réglé ou agrandi depuis le dernier pas.
    private method read(t: Thing, seconds: double) {
        let e = t.entity;
        let m = t.mass;
        for (let i, p in t.parts) { if (!isAlike(p, t.looks[i])) { build(t); break; } }
        let isMoved = e.position != t.place || e.rotation != t.turn || e.parent() != null && (e.worldPosition().distance(t.world) > 1e-9 || differs(turnOfEntity(e), t.worldTurn));
        if (let b = t.body) {
            m.gravity = b.gravityScale;
            m.drag = b.drag;
            for (let p in m.pieces) { if (p.part is Collider(s)) { p.grip = s.friction; p.bounce = s.bounce; } }
            if (b.mass > 0 && b.mass != t.weight || b.centerOfMass != t.lowered) { build(t); }
            if (isMoved) {
                readPose(t);
                m.turn = t.worldTurn;
                m.place = t.world.plus(m.turn.apply(t.center));
                m.aim();
                for (let p in m.pieces) { p.settle(); }
                wake(m);
            }
            if (b.velocity != t.velocity) { m.vx = b.velocity.x; m.vy = b.velocity.y; m.vz = b.velocity.z; wake(m); }
            if (b.angularVelocity != t.spin) { m.wx = radians(b.angularVelocity.x); m.wy = radians(b.angularVelocity.y); m.wz = radians(b.angularVelocity.z); wake(m); }
            return;
        }
        if (!isMoved) { if (m.isMoving) { m.isMoving = false; m.stop(); } return; }
        readPose(t);
        m.isMoving = true;
        t.target = t.world;
        t.targetTurn = t.worldTurn;
        let way = t.target.minus(m.place);
        if (way.length() > LEAP) { m.stop(); arrive(t); return; }
        m.vx = way.x / seconds; m.vy = way.y / seconds; m.vz = way.z / seconds;
        let turned = m.turn.back().then(t.targetTurn);
        let w = turned.axis().times(radians(turned.degrees()) / seconds);
        m.wx = w.x; m.wy = w.y; m.wz = w.z;
    }

    // Un objet que le jeu mène arrive où il doit être.
    private method arrive(t: Thing) {
        let m = t.mass;
        m.place = t.target;
        m.turn = t.targetTurn;
        for (let i, p in m.pieces) {
            if (p.sort != Sort.Mesh) { p.settle(); track(p, 0); continue; }
            let q = (if (p.part is Skin(s)) shapes.make(m, s, t.target, t.targetTurn, true) else null) ?? continue;
            forget(p);
            q.id = p.id; q.home = p.home; q.whole = p.whole; q.grip = p.grip; q.bounce = p.bounce; q.isGhost = p.isGhost;
            m.pieces[i] = q;
            track(q, 0);
        }
    }

    // --- Qui rencontre qui ---

    // Range ce morceau dans son arbre, s'il est sorti de la place qu'il y avait, et cherche ses nouveaux voisins.
    private method track(p: Piece, ahead: double) {
        let tree = treeOf(p);
        let size = p.high.minus(p.low);
        let margin = min(if (p.isLively) 0.05 else 0.1, 0.02 + 0.2 * max(size.x, max(size.y, size.z))) + ahead;
        if (p.node >= 0) {
            let l = tree.low(p.node);
            let h = tree.high(p.node);
            let a = p.low;
            let b = p.high;
            let k = NEAR + min(ahead, margin) / 2;
            if (a.x - k >= l.x && a.y - k >= l.y && a.z - k >= l.z && b.x + k <= h.x && b.y + k <= h.y && b.z + k <= h.z) { return; }
        }
        let m = vec(margin, margin, margin);
        let low = p.low.minus(m);
        let high = p.high.plus(m);
        if (p.node < 0) { p.node = tree.insert(p, low, high); } else { tree.move(p.node, low, high); }
        found.clear();
        lively.find(low, high, found);
        if (p.isLively) { still.find(low, high, found); }
        for (let q in found) { meet(p, q); }
    }

    private method meet(p: Piece, q: Piece) {
        if (p.mass == q.mass || p.isGhost && q.isGhost) { return; }
        if (!p.isWalker && !q.isWalker && !p.mass.isFree() && !q.mass.isFree()) { return; }
        // Un décor vient toujours en premier ; sinon, le plus ancien.
        let isFirst = if (q.sort == Sort.Mesh) false else if (p.sort == Sort.Mesh) true else p.id < q.id;
        let a = if (isFirst) p else q;
        let b = if (isFirst) q else p;
        let key = a.id * 4294967296 + b.id;
        if (pairOf[key] != null) { return; }
        let pair = Pair { a: a, b: b, key: key };
        pairOf[key] = pair;
        pairs.push(pair);
    }

    private method(bool) isApart(q: Pair) {
        let al = treeOf(q.a).low(q.a.node); let ah = treeOf(q.a).high(q.a.node);
        let bl = treeOf(q.b).low(q.b.node); let bh = treeOf(q.b).high(q.b.node);
        return al.x > bh.x || bl.x > ah.x || al.y > bh.y || bl.y > ah.y || al.z > bh.z || bl.z > ah.z;
    }

    // Cherche où ces deux morceaux se touchent.
    private method update(q: Pair, seconds: double) {
        let a = q.a;
        let b = q.b;
        q.age = age;
        if (a.isGhost || b.isGhost) {
            let isIn = a.sort != Sort.Mesh && b.sort != Sort.Mesh && isMixed(a, b);
            if (isIn != q.isTouching) { q.isTouching = isIn; tell(q, isIn); }
            return;
        }
        let ma = a.mass;
        let mb = b.mass;
        if (q.contacts.length > 0 && ma.path - q.seenA + mb.path - q.seenB < STAY) {
            for (let c in q.contacts) { c.age = age; }
            judge(q);
            return;
        }
        q.seenA = ma.path;
        q.seenB = mb.path;
        let x = mb.vx - ma.vx; let y = mb.vy - ma.vy; let z = mb.vz - ma.vz;
        let margin = (if (a.isWalker || b.isWalker) APART + REACH else NEAR) + min(sqrt(x * x + y * y + z * z) * seconds, max(ma.thin, mb.thin));
        let al = a.low; let ah = a.high; let bl = b.low; let bh = b.high;
        let isFar = al.x > bh.x + margin || bl.x > ah.x + margin || al.y > bh.y + margin || bl.y > ah.y + margin || al.z > bh.z + margin || bl.z > ah.z + margin;
        if (a.sort == Sort.Mesh) { if (!isFar) { onMesh(q, margin); } }
        else if (!isFar && !(q.contacts.length == 0 && q.way != Vec3 { } && -b.reach(q.way.times(-1)) - a.reach(q.way) > margin)) {
            // Sinon, la direction qui les séparait au pas d'avant les sépare encore.
            bag.way = q.way;
            clash.meet(a, b, margin, bag);
            q.way = bag.way;
            if (bag.count() > 0) { keep(q, 0); }
        }
        // Ceux que l'on n'a pas revus ne sont plus.
        var n = 0;
        for (let i, c in q.contacts) { if (c.age == age) { if (n < i) { q.contacts[n] = c; } n++; } }
        while (q.contacts.length > n) { q.contacts.pop(); }
        judge(q);
    }

    // Se touchent-ils, maintenant ?
    private method judge(q: Pair) {
        var least = 1e300;
        for (let c in q.contacts) { for (let i in 0..<c.count) { least = min(least, c.spots[i].gap); } }
        // Un marcheur garde un peu de place entre lui et ce qu'il touche ou qu'il pousse.
        let more = if (q.a.isWalker || q.b.isWalker) REACH else 0.0;
        let isIn = least < more + (if (q.isTouching) APART else TOUCH);
        if (isIn != q.isTouching) { q.isTouching = isIn; tell(q, isIn); }
    }

    private method(Gap) gap(p: Piece, other: Core) { p.core(0, clash.coreA); return clash.near.between(clash.coreA, other); }
    private method(Core) coreB(p: Piece) { p.core(0, clash.coreB); return clash.coreB; }

    private method(bool) isMixed(a: Piece, b: Piece) {
        if (a.low.x > b.high.x || b.low.x > a.high.x || a.low.y > b.high.y || b.low.y > a.high.y || a.low.z > b.high.z || b.low.z > a.high.z) { return false; }
        return gap(a, coreB(b)).far <= rim(a) + rim(b);
    }

    // Retient ce que contient `bag`, avec ce qui tenait déjà ces deux masses.
    private method keep(q: Pair, key: int) {
        let c = q.contacts.find(x => x.key == key) ?? {
            let c = Contact { a: q.a.mass, b: q.b.mass, key: key };
            q.contacts.push(c);
            give c;
        };
        // Chaque point retrouve ce qui le tenait : par sa marque, sinon par l'endroit où il est.
        let pushes = [0.0; 4];
        let from = [-1; 4];
        for (let i in 0..<bag.count()) { for (let k in 0..<c.count) { if (c.spots[k].mark == bag.marks[i]) { from[i] = k; } } }
        for (let i in 0..<bag.count()) {
            if (from[i] < 0) {
                var best = SPOT * SPOT;
                for (let k in 0..<c.count) {
                    let way = c.spots[k].place.minus(bag.places[i]);
                    let far = way.dot(way);
                    if (far < best && k != from[0] && k != from[1] && k != from[2] && k != from[3]) { best = far; from[i] = k; }
                }
            }
            if (from[i] >= 0) { pushes[i] = c.spots[from[i]].push; }
        }
        let isNew = c.count == 0;
        c.count = bag.count();
        for (let i in 0..<c.count) {
            let s = c.spots[i];
            s.mark = bag.marks[i];
            s.place = bag.places[i];
            s.gap = bag.gaps[i];
            s.push = pushes[i];
        }
        c.age = age;
        c.way = bag.way;
        c.u = sideways(bag.way);
        c.v = bag.way.cross(c.u);
        if (isNew) { c.slideU = 0; c.slideV = 0; c.driftU = 0; c.driftV = 0; c.twist = 0; c.roll = Vec3 { }; }
        c.grip = sqrt(q.a.grip * q.b.grip);
        c.bounce = max(q.a.bounce, q.b.bounce);
        c.radius = if (q.a.radius > 0) q.a.radius else q.b.radius;
    }

    // Contre un décor, un triangle après l'autre.
    private method onMesh(q: Pair, margin: double) {
        let mesh = q.a.mesh ?? return;
        let b = q.b;
        let m = vec(margin, margin, margin);
        facets.clear();
        mesh.find(b.low.minus(m), b.high.plus(m), facets);
        for (let t in facets) {
            let p = mesh.corners[t * 3]; let r = mesh.corners[t * 3 + 1]; let s = mesh.corners[t * 3 + 2];
            var n = mesh.sideOf(t);
            let isUnder = b.middle.minus(p).dot(n) < 0;
            if (isUnder) { n = n.times(-1); }
            facet.points[0] = p; facet.points[1] = r; facet.points[2] = s;
            facet.sides[0] = if (isUnder) n.times(-1) else n;
            facet.sides[1] = if (isUnder) n else n.times(-1);
            facet.middle = p.plus(r).plus(s).times(1.0 / 3);
            bag.way = n;
            clash.meet(facet, b, margin, bag);
            if (bag.count() == 0) { continue; }
            if (bag.way.dot(n) < 0.999 && !onSharp(mesh, t)) {
                // Le bord entre deux triangles à plat n'est pas un obstacle.
                clash.onFace(facet, if (isUnder) 1 else 0, b, margin, bag);
                if (bag.count() == 0) { continue; }
            }
            keep(q, t);
        }
    }

    // Le bord de ce triangle le plus proche de ce que l'on touche dépasse-t-il ?
    private method(bool) onSharp(mesh: Mesh, t: int) {
        var p = Vec3 { };
        for (let q in bag.places) { p = p.plus(q); }
        p = p.times(1.0 / bag.count());
        var best = 1e300;
        var isSharp = true;
        for (let k in 0..2) {
            let a = facet.points[k];
            let way = facet.points[(k + 1) % 3].minus(a);
            let far = p.minus(a).cross(way).length() / way.length();
            if (far < best) { best = far; isSharp = mesh.isSharp[t * 3 + k]; }
        }
        return isSharp;
    }

    // --- Un pas ---

    method step(world: World, seconds: double) {
        refresh(world);
        owed += seconds;
        if (owed < LAZY || things.length == 0) { return; }
        let time = min(owed, 0.05);
        owed = 0;
        age++;
        let start = clock();
        for (let t in things) { read(t, time); }

        for (let t in things) {
            let m = t.mass;
            if (!m.isMoving && (!m.isFree() || m.isAsleep)) { continue; }
            let ahead = 2 * time * sqrt(m.vx * m.vx + m.vy * m.vy + m.vz * m.vz);
            for (let p in m.pieces) { track(p, ahead); }
        }

        for (let r in rollers) { if (r.hasToWake()) { wake(r.whole.mass); } }

        // Ce qui s'est éveillé peut en éveiller d'autres.
        var hasWoken = true;
        while (hasWoken) {
            hasWoken = false;
            for (let r in rollers) {
                if (r.age == age || r.whole.mass.isAsleep || !r.whole.mass.isFree()) { continue; }
                r.age = age;
                r.seek(this, time);
                if (let g = r.ground) { if (g.mass.isFree() && g.mass.isAsleep) { wake(g.mass); } }
            }
            for (let q in pairs) {
                if (q.age == age || !q.isAwake()) { continue; }
                let wasTouching = q.isTouching;
                update(q, time);
                let ma = q.a.mass;
                let mb = q.b.mass;
                if (q.a.isGhost || q.b.isGhost) { continue; }
                if ((ma.isAsleep || mb.isAsleep) && (wasTouching || isPressing(q))) { wake(ma); wake(mb); hasWoken = true; }
            }
        }
        let count = pairs.length;
        for (let i in 1..count) { let q = pairs[count - i]; if (q.age == age && isApart(q)) { part(q); pairs[count - i] = pairs.last(); pairs.pop(); } }

        let moving: Mass[] = [];
        for (let t in things) { let m = t.mass; if (m.isMoving || m.isFree() && !m.isAsleep) { moving.push(m); m.link = null; m.isCrowded = false; } }
        let held: Contact[] = [];
        busy.clear();
        for (let q in pairs) { if (q.contacts.length > 0 && q.age == age) { busy.push(q); } }
        for (let q in busy) {
            let ma = q.a.mass;
            let mb = q.b.mass;
            if (!ma.isFree() && !mb.isFree() || ma.isAsleep || mb.isAsleep) { continue; }
            for (let c in q.contacts) { held.push(c); }
        }
        links.clear();
        for (let r in rollers) { if (r.age == age) { links.push(r); } }
        let middle = clock();
        solver.solve(moving, held, links, time, world.gravity);
        for (let q in busy) { if (!q.isTouching && hasHit(q)) { q.isTouching = true; tell(q, true); } }
        for (let m in moving) { m.pull = Vec3 { }; }            // à redemander à chaque pas : une conduite que l'on éteint ne plaque plus rien
        searching += middle - start;
        solving += clock() - middle;
        touches = held.length;

        for (let t in things) {
            let m = t.mass;
            if (m.isMoving) { arrive(t); } else if (m.isFree() && !m.isAsleep) { land(t, time); }
        }
        for (let r in rollers) { if (r.age == age) { r.show(time); } }
        rest(moving, time);
        tellAll(world);
    }

    // Celui qui est éveillé arrive-t-il sur l'autre ? Ceux qui se touchaient déjà dorment et s'éveillent ensemble.
    private method(bool) isPressing(q: Pair) {
        for (let c in q.contacts) {
            for (let i in 0..<c.count) {
                let s = c.spots[i];
                if (s.gap < TOUCH) { return true; }
                if (c.b.speedAt(s.place).minus(c.a.speedAt(s.place)).dot(c.way) < -CALM) { return true; }
            }
        }
        return false;
    }

    // Se sont-ils cognés pendant ce pas ? Un choc rapide peut y commencer et y finir : au début et à la fin, ils sont loin l'un de l'autre.
    private method(bool) hasHit(q: Pair) {
        if (!q.a.mass.isFree() && !q.b.mass.isFree() || q.a.mass.isAsleep || q.b.mass.isAsleep) { return false; }
        for (let c in q.contacts) { for (let i in 0..<c.count) { if (c.spots[i].most > 0) { return true; } } }
        return false;
    }

    // Met une masse où le calcul l'a menée, et son objet avec.
    private method land(t: Thing, seconds: double) {
        let m = t.mass;
        let way = vec(m.dx, m.dy, m.dz);
        // Assez vite pour traverser un mur : on regarde ce qu'elle rencontre en chemin.
        m.place = m.place.plus(if (way.length() > 0.5 * m.thin) flown(m, way) else way);
        let turn = vec(m.ax, m.ay, m.az);
        let angle = turn.length();
        if (angle > 1e-12) { m.turn = m.turn.then(turnAround(turn, degrees(angle))).unit(); m.aim(); }
        for (let p in m.pieces) { p.settle(); }
        write(t);
    }

    // De combien une masse avance vraiment : ce que rien ne pousse l'arrête, et elle glisse le long.
    private method(Vec3) flown(m: Mass, wanted: Vec3) {
        var done = Vec3 { };
        var left = wanted;
        for (let turn in 1..4) {
            let far = left.length();
            if (far < 1e-6) { break; }
            let way = left.times(1 / far);
            var limit = far;
            var side = Vec3 { };
            for (let p in m.pieces) {
                if (p.isGhost) { continue; }
                let isRound = p.hull == null;                       // une boule ou une gélule rentre par son rayon
                p.core(if (isRound) 0 else DEEP, body);
                if (let c = cast(body, done, if (isRound) p.radius - DEEP else 0, way, limit, m, true)) { limit = c.far; side = c.side; }
            }
            done = done.plus(way.times(limit));
            if (limit == far) { break; }
            left = left.times(1 - limit / far);
            left = left.minus(side.times(min(0, left.dot(side))));
            if (left.dot(wanted) <= 0) { break; }                    // un coin
        }
        return done;
    }

    private method write(t: Thing) {
        let m = t.mass;
        let e = t.entity;
        t.world = m.place.minus(m.turn.apply(t.center));
        t.worldTurn = m.turn;
        if (let h = e.parent()) {
            e.moveTo(t.world);
            let back = turnOfEntity(h).back();
            e.rotation = m.turn.then(back).angles();
        } else {
            e.position = t.world;
            e.rotation = m.turn.angles();
        }
        t.place = e.position;
        t.turn = e.rotation;
        let b = t.body ?? return;
        b.velocity = vec(m.vx, m.vy, m.vz);
        b.angularVelocity = vec(degrees(m.wx), degrees(m.wy), degrees(m.wz));
        t.velocity = b.velocity;
        t.spin = b.angularVelocity;
    }

    // --- Dormir ---

    // Une masse immobile depuis un moment, avec toutes celles qu'elle touche, ne coûte plus rien jusqu'à ce que l'on y touche.
    private method rest(moving: Mass[], seconds: double) {
        for (let q in busy) {
            if (!q.isTouching) { continue; }
            let a = q.a.mass;
            let b = q.b.mass;
            if (a.isFree() && b.isFree()) { join(a, b); }
            else if (a.isMoving) { b.isCrowded = true; } else if (b.isMoving) { a.isCrowded = true; }
        }
        for (let l in links) {
            if (l.first().isFree() && l.second().isFree()) { join(l.first(), l.second()); }
            else if (l.first().isMoving) { l.second().isCrowded = true; }
        }
        for (let m in moving) {
            if (!m.isFree()) { continue; }
            let speed = m.vx * m.vx + m.vy * m.vy + m.vz * m.vz + (m.wx * m.wx + m.wy * m.wy + m.wz * m.wz) * m.wide * m.wide;
            m.calm = if (speed < CALM * CALM && !m.isCrowded) m.calm + seconds else 0;
        }
        for (let m in moving) { if (m.isFree()) { let r = head(m); if (r != m) { r.calm = min(r.calm, m.calm); } } }
        for (let m in moving) {
            if (!m.isFree() || head(m).calm < PATIENCE) { continue; }
            let r = head(m);
            if (r.island <= 0 || r == m) { lastIsland++; r.island = lastIsland; }
        }
        for (let m in moving) {
            if (!m.isFree() || head(m).calm < PATIENCE) { continue; }
            m.isAsleep = true;
            m.island = head(m).island;
            m.stop();
        }
        for (let t in things) { if (t.mass.isAsleep && t.velocity != Vec3 { }) { write(t); } }
        for (let m in moving) { m.link = null; }
    }
    private static method(Mass) head(m: Mass) { var h = m; while (h.link != null) { h = h.link ?? h; } return h; }
    private static method join(a: Mass, b: Mass) { let x = head(a); let y = head(b); if (x != y) { x.link = y; } }

    private method wake(m: Mass) {
        if (!m.isAsleep) { m.calm = 0; return; }
        m.wake();
        if (m.island == 0) { return; }
        for (let t in things) { if (t.mass.isAsleep && t.mass.island == m.island) { t.mass.wake(); } }
        m.island = 0;
    }

    // --- Dire qui se touche ---

    private method tell(q: Pair, isStart: bool) {
        tellOne(q.a, q.b, isStart);
        tellOne(q.b, q.a, isStart);
    }
    private method tellOne(p: Piece, by: Piece, isStart: bool) {
        let whole = wholeOf(p) ?? return;
        let own = p.home ?? return;
        let other = (if (by.isGhost) by.home else by.whole) ?? return;
        if (!p.isGhost) { count(whole.met, whole.entity, other, isStart); }
        if (p.isGhost || own != whole.entity) { count(p.met, own, other, isStart); }
    }
    private method count(met: int[Entity], to: Entity, other: Entity, isStart: bool) {
        let n = (met[other] ?? 0) + (if (isStart) 1 else -1);
        if (n <= 0) { met.remove(other); } else { met[other] = n; }
        if (if (isStart) n == 1 else n == 0) { events.push(Event { to: to, other: other, isStart: isStart }); }
    }
    private method(Thing?) wholeOf(p: Piece) { let e = p.whole ?? return null; return thingOf[e]; }

    private method tellAll(world: World) {
        if (events.length == 0) { return; }
        let all = events.copy();
        events.clear();
        for (let e in all) {
            for (let p in e.to.all().copy()) {
                if (!p.isPlaying()) { continue; }
                world.acting = p;
                if (p is Trigger(t)) { (if (e.isStart) t.entered else t.exited).send(e.other); }
                if (e.isStart) { p.touched(e.other); } else { p.left(e.other); }
            }
        }
        world.acting = null;
    }

    // --- Regarder devant soi ---

    // Ce que rencontre une boule (un seul point) ou une gélule (deux) qui avance dans cette direction, de longueur 1. Elle ignore cette masse, et les zones ;
    // `isHard` : ne s'arrête que sur ce que rien ne pousse.
    method(Cast?) sweep(ends: Vec3[], radius: double, way: Vec3, far: double, me: Mass?, isHard: bool) {
        probe.points = ends;
        return cast(probe, Vec3 { }, radius, way, far, me, isHard);
    }

    // De même pour n'importe quel solide sans creux, décalé de `by` et gonflé de `radius`.
    method(Cast?) cast(solid: Core, by: Vec3, radius: double, way: Vec3, far: double, me: Mass?, isHard: bool) {
        let box = solid.box();
        let middle = box.middle().plus(by);
        let wide = radius + box.size().length() / 2;
        found.clear();
        still.along(middle, way, far, wide, found);
        lively.along(middle, way, far, wide, found);
        let near = found.copy();
        var best: Cast? = null;
        var limit = far;
        for (let p in near) {
            if (p.isGhost || p.mass == me || isHard && (p.mass.isFree() || p.isWalker)) { continue; }
            if (let m = p.mesh) {
                facets.clear();
                let r = vec(wide, wide, wide);
                let to = middle.plus(way.times(limit));
                m.find(middle.low(to).minus(r), middle.high(to).plus(r), facets);
                for (let t in facets) {
                    for (let k in 0..2) { facet.points[k] = m.corners[t * 3 + k]; }
                    facet.core(0, clash.coreA);
                    if (let c = advance(p, 0, solid, by, radius, way, limit)) { best = c; limit = c.far; }
                }
                continue;
            }
            p.core(0, clash.coreA);
            if (let c = advance(p, rim(p), solid, by, radius, way, limit)) { best = c; limit = c.far; }
        }
        return best;
    }

    // Avance d'autant que l'écart avec clash.coreA le permet, jusqu'à toucher.
    private method(Cast?) advance(p: Piece, reach: double, solid: Core, by: Vec3, radius: double, way: Vec3, far: double) {
        var t = 0.0;
        var last: Cast? = null;
        mover.copy(solid, by);
        for (let turn in 1..32) {
            let g = clash.near.between(clash.coreA, mover);
            if (g.far == 0) { return last; }                        // au départ, il est déjà dedans : on en sort librement ; sinon, il vient d'y arriver
            let side = g.b.minus(g.a).times(1 / g.far);
            let gap = g.far - reach - radius;
            let speed = -way.dot(side);
            if (gap < 1e-5) { return if (speed > 1e-6) Cast { far: t, side: side, place: g.a.plus(side.times(reach)), piece: p } else null; }
            if (speed < 1e-9) { return null; }
            t += gap / speed;
            if (t > far) { return null; }
            last = Cast { far: t, side: side, place: g.a.plus(side.times(reach)), piece: p };
            mover.copy(solid, by.plus(way.times(t)));
        }
        return null;
    }

    method(Pair[]) pairsOf(m: Mass) { return pairs.filter(q => q.a.mass == m || q.b.mass == m); }

    method(int) countPairs() { return pairs.length; }

    // La masse de cet objet ; null s'il ne se touche pas.
    method(Mass?) massOf(e: Entity) { return thingOf[e]?.mass; }

    // Quelqu'un vient de la pousser : elle s'éveille, et son composant connaît sa nouvelle vitesse.
    method stir(m: Mass) {
        let x = m.vx; let y = m.vy; let z = m.vz;
        wake(m);
        for (let p in m.pieces) {
            let t = wholeOf(p) ?? continue;
            let b = t.body ?? continue;
            b.velocity = b.velocity.plus(vec(x, y, z).minus(t.velocity));
            b.angularVelocity = b.angularVelocity.plus(vec(degrees(m.wx), degrees(m.wy), degrees(m.wz)).minus(t.spin));
            t.velocity = b.velocity;
            t.spin = b.angularVelocity;
            break;
        }
    }

    // De combien sortir de ce qu'une gélule traverse.
    method(Vec3) freed(ends: Vec3[], radius: double, me: Mass?) {
        var move = Vec3 { };
        for (let turn in 1..4) {
            var deep = 0.0;
            var way = Vec3 { };
            let r = vec(radius, radius, radius);
            let a = ends[0].plus(move);
            let b = ends.last().plus(move);
            found.clear();
            still.find(a.low(b).minus(r), a.high(b).plus(r), found);
            lively.find(a.low(b).minus(r), a.high(b).plus(r), found);
            for (let p in found.copy()) {
                if (p.isGhost || p.isWalker || p.mass == me || p.mesh != null) { continue; }
                let g = gap(p, coreOf([a, b]));
                if (g.far > radius + rim(p)) { continue; }
                walkers.points[0] = a; walkers.points[1] = b;
                let probe = roundPiece(walkers.mass, walkers.part, [a, b], radius);
                probe.middle = a.plus(b).times(0.5);
                bag.way = Vec3 { };
                clash.meet(p, probe, 0, bag);
                for (let i in 0..<bag.count()) { if (bag.gaps[i] < deep) { deep = bag.gaps[i]; way = bag.way; } }
            }
            if (deep > -1e-4) { break; }
            move = move.plus(way.times(-deep));
        }
        return move;
    }

    // La première chose que rencontre ce rayon.
    method(Hit?) ray(world: World, from: Vec3, way: Vec3, far: double) {
        refresh(world);
        let w = way.unit();
        let c = sweep([from], 0, w, far, null, false) ?? return null;
        return Hit { entity: c.piece.whole ?? return null, point: from.plus(w.times(c.far)), normal: c.side, distance: c.far };
    }

    // Tous ceux dont un morceau est à moins de cette distance.
    method(Entity[]) near(world: World, place: Vec3, radius: double) {
        refresh(world);
        let r = vec(radius, radius, radius);
        found.clear();
        still.find(place.minus(r), place.plus(r), found);
        lively.find(place.minus(r), place.plus(r), found);
        let all: Entity[] = [];
        for (let p in found) {
            if (p.isGhost || p.mesh != null) { continue; }
            let e = p.whole ?? continue;
            if (!all.contains(e) && gap(p, coreOf([place])).far <= radius + rim(p)) { all.push(e); }
        }
        return all;
    }
}

// De combien ce morceau dépasse de ses points.
private method(double) rim(p: Piece) { return if (p.hull == null) p.radius else 0; }

private method(bool) differs(a: Turn, b: Turn) { return abs(a.x * b.x + a.y * b.y + a.z * b.z + a.w * b.w) < 1 - 1e-14; }

// Comment un objet est tourné dans le monde, avec tous ceux qui le portent.
method(Turn) turnOfEntity(e: Entity) {
    var t = turnBy(e.rotation);
    var p = e.parent();
    while (p != null) { t = t.then(turnBy(p.rotation)); p = p.parent(); }
    return t;
}
