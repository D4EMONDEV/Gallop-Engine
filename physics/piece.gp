// Une masse et ce qui la compose. Une masse est immobile, ou tombe, ou va où le jeu la mène ; ses morceaux sont des boules, des gélules, des boîtes, d'autres
// solides sans creux, ou les triangles d'un décor.
import maths.space;
import physics.gap;
import physics.hull;
import physics.mesh;
import scene;

enum Sort { Ball, Pill, Box, Hull, Mesh }

// Ce qui bouge d'un bloc.
class Mass {
    let pieces: Piece[] = [];

    // Où elle est, et comment elle va, dans le monde.
    var place: Vec3 = Vec3 { };             // son centre de gravité
    var turn: Turn = Turn { };
    var vx: double = 0; var vy: double = 0; var vz: double = 0;         // en mètres par seconde
    var wx: double = 0; var wy: double = 0; var wz: double = 0;         // en radians par seconde

    // Ce dont elle a bougé depuis le début du pas.
    var dx: double = 0; var dy: double = 0; var dz: double = 0;
    var ax: double = 0; var ay: double = 0; var az: double = 0;

    // L'inverse de son poids, et de ce qui résiste à la faire tourner : 0 pour ce que rien ne pousse.
    var ease: double = 0;
    var local: double[6] = [0.0; 6];
    var xx: double = 0; var yy: double = 0; var zz: double = 0;
    var xy: double = 0; var xz: double = 0; var yz: double = 0;

    var gravity: double = 1;
    var drag: double = 0;
    var pull: Vec3 = Vec3 { };              // ce qui la tire en plus de la pesanteur, en mètres par seconde à chaque seconde : l'air qui plaque une voiture
    var thin: double = 0;                   // du centre au bord le plus proche : de quoi savoir si elle peut traverser un mur en un pas
    var wide: double = 0;                   // et au plus loin
    var path: double = 0;                   // tout ce qu'elle a parcouru, à son bord : de quoi savoir si l'on doit y regarder de nouveau
    var isAsleep: bool = false;
    var isMoving: bool = false;             // le jeu la mène
    var calm: double = 0;                   // depuis combien de temps elle ne bouge presque plus
    var isCrowded: bool = false;            // elle touche quelqu'un que le jeu mène : elle ne s'endort pas
    var island: int = 0;                    // le groupe avec lequel elle s'est endormie
    var link: Mass? = null;                 // pour trouver ces groupes

    method(bool) isFree() { return ease > 0; }

    // La vitesse de ce point du monde.
    method(Vec3) speedAt(p: Vec3) {
        let x = p.x - place.x; let y = p.y - place.y; let z = p.z - place.z;
        return Vec3 { x: vx + wy * z - wz * y, y: vy + wz * x - wx * z, z: vz + wx * y - wy * x };
    }

    // La pousse à ce point du monde : tant de kilos, à telle vitesse.
    method push(way: Vec3, at: Vec3) {
        let r = at.minus(place);
        vx += way.x * ease; vy += way.y * ease; vz += way.z * ease;
        spin(r.cross(way));
    }
    method spin(t: Vec3) {
        wx += xx * t.x + xy * t.y + xz * t.z;
        wy += xy * t.x + yy * t.y + yz * t.z;
        wz += xz * t.x + yz * t.y + zz * t.z;
    }

    // De combien elle se laisse tourner par un effort de ce côté.
    method(double) yielding(t: Vec3) {
        return t.x * (xx * t.x + xy * t.y + xz * t.z) + t.y * (xy * t.x + yy * t.y + yz * t.z) + t.z * (xz * t.x + yz * t.y + zz * t.z);
    }

    // À refaire quand elle a tourné : ce qui résiste, vu du monde.
    method aim() {
        if (ease == 0) { return; }
        let a = turn.apply(vec(1, 0, 0));
        let b = turn.apply(vec(0, 1, 0));
        let c = turn.apply(vec(0, 0, 1));
        let la = a.times(local[0]).plus(b.times(local[3])).plus(c.times(local[4]));
        let lb = a.times(local[3]).plus(b.times(local[1])).plus(c.times(local[5]));
        let lc = a.times(local[4]).plus(b.times(local[5])).plus(c.times(local[2]));
        xx = la.x * a.x + lb.x * b.x + lc.x * c.x;
        yy = la.y * a.y + lb.y * b.y + lc.y * c.y;
        zz = la.z * a.z + lb.z * b.z + lc.z * c.z;
        xy = la.x * a.y + lb.x * b.y + lc.x * c.y;
        xz = la.x * a.z + lb.x * b.z + lc.x * c.z;
        yz = la.y * a.z + lb.y * b.z + lc.y * c.z;
    }

    // S'arrête net.
    method stop() {
        vx = 0; vy = 0; vz = 0; wx = 0; wy = 0; wz = 0;
        dx = 0; dy = 0; dz = 0; ax = 0; ay = 0; az = 0;
    }

    method wake() { isAsleep = false; calm = 0; }
}

let SIDE = 0.1;                             // deux arêtes à moins de six degrés l'une de l'autre se touchent sur leur longueur

struct Line { a: Vec3; b: Vec3; }

class Piece {
    let sort: Sort;
    let mass: Mass;
    let part: Component;                    // son Collider, son RigidBody, son Trigger ou son CharacterController
    var home: Entity? = null;               // l'objet qui a ce composant,
    var whole: Entity? = null;              // et celui qui tombe d'un seul morceau : la table, pour chacun de ses pieds
    var id: int = 0;
    let hull: Hull?;                        // vu de la masse, ses points comptés à partir du centre de gravité
    let ends: Vec3[];                       // le milieu d'une boule, ou les deux bouts d'une gélule
    let radius: double;                     // pour ces deux-là ; ou celui d'un tube ou d'un cône bien rond, sinon 0
    let half: Vec3;                         // pour une boîte, la moitié de ses côtés
    let mould: Mould;
    let mesh: Mesh? = null;
    var isGhost: bool = false;              // une zone : elle n'arrête rien
    var isWalker: bool = false;             // quelqu'un que l'on dirige : il s'arrête de lui-même, et touche même ce qui ne bouge pas
    let met: int[Entity] = [];              // ceux qu'elle touche, si c'est une zone ou le morceau d'un corps
    var grip: double = 0.6;
    var bounce: double = 0;

    // Dans le monde, à ce pas.
    var points: Vec3[];
    let inner: Vec3[] = [];                 // les mêmes, un peu rentrés : voir core
    var sides: Vec3[];
    var middle: Vec3 = Vec3 { };
    var low: Vec3 = Vec3 { };
    var high: Vec3 = Vec3 { };
    var thin: double = 0;                   // du milieu à la face la plus proche
    var node: int = -1;                     // sa feuille dans l'arbre
    var isLively: bool = false;             // et lequel des deux : celui de ce qui bouge


    // Met ses points là où est la masse.
    method settle() {
        let p = mass.place;
        let t = mass.turn;
        // Une rotation appliquée à beaucoup de points va plus vite par ses trois directions.
        let a = t.apply(Vec3 { x: 1, y: 0, z: 0 });
        let b = t.apply(Vec3 { x: 0, y: 1, z: 0 });
        let c = t.apply(Vec3 { x: 0, y: 0, z: 1 });
        var lx = 1e300; var ly = 1e300; var lz = 1e300;
        var hx = -1e300; var hy = -1e300; var hz = -1e300;
        let from = hull?.points ?? ends;
        for (let i, q in from) {
            let x = p.x + a.x * q.x + b.x * q.y + c.x * q.z;
            let y = p.y + a.y * q.x + b.y * q.y + c.y * q.z;
            let z = p.z + a.z * q.x + b.z * q.y + c.z * q.z;
            points[i] = Vec3 { x: x, y: y, z: z };
            lx = min(lx, x); ly = min(ly, y); lz = min(lz, z);
            hx = max(hx, x); hy = max(hy, y); hz = max(hz, z);
        }
        middle = Vec3 { x: (lx + hx) / 2, y: (ly + hy) / 2, z: (lz + hz) / 2 };
        if (let h = hull) {
            for (let i, q in h.sides) {
                sides[i] = Vec3 { x: a.x * q.x + b.x * q.y + c.x * q.z, y: a.y * q.x + b.y * q.y + c.y * q.z, z: a.z * q.x + b.z * q.y + c.z * q.z };
            }
            low = Vec3 { x: lx, y: ly, z: lz };
            high = Vec3 { x: hx, y: hy, z: hz };
        } else {
            low = Vec3 { x: lx - radius, y: ly - radius, z: lz - radius };
            high = Vec3 { x: hx + radius, y: hy + radius, z: hz + radius };
        }
    }

    // Le tour d'un tube ou d'un cône est rond : ses pans ne sont pas de vraies faces, au contraire de ses bouts.
    method(bool) isCurved(face: int) { return radius > 0 && face < ROUND; }

    // L'arête qui va le plus loin dans cette direction. Pour un tube ou un cône, celle de son vrai rond : couché, il roule sans aller de pan en pan.
    method(Line?) edge(n: Vec3) {
        if (radius > 0) {
            let base = centerOf(0);
            let isTube = points.length == 2 * ROUND;
            let tip = if (isTube) centerOf(ROUND) else points[ROUND];
            let axis = tip.minus(base);
            let e = n.along(axis.unit());
            if (e.dot(e) < 0.01) { return null; }                    // debout
            let p = base.plus(e.unit().times(radius));
            return Line { a: p, b: if (isTube) p.plus(axis) else tip };
        }
        let i = farthest(points, n);
        var j = i;
        var next = -1e300;
        for (let k, q in points) { let d = q.dot(n); if (k != i && d > next) { next = d; j = k; } }
        return Line { a: points[i], b: points[j] };
    }

    // La même, si elle y va tout entière ; null s'il ne présente qu'un coin.
    method(Line?) ridge(n: Vec3) {
        let l = edge(n) ?? return null;
        return if (abs(l.b.minus(l.a).dot(n)) < SIDE * l.b.distance(l.a)) l else null;
    }

    // De ces faces qui regardent à l'opposé de `n`, la plus tournée vers lui ; -1 si c'est son tour, pour ce qui est rond.
    method(int) facing(n: Vec3) {
        var best = -1;
        var least = 1e300;
        for (let i in (if (radius > 0) ROUND else 0)..<sides.length) { let d = sides[i].dot(n); if (d < least) { least = d; best = i; } }
        if (radius > 0) {
            let axis = sides.last();
            let along = axis.dot(n);
            if (sqrt(max(0, n.dot(n) - along * along)) > -least) { return -1; }
        }
        return best;
    }

    // Jusqu'où il va dans cette direction.
    method(double) reach(n: Vec3) {
        if (sort == Sort.Box) { return middle.dot(n) + half.x * abs(sides[0].dot(n)) + half.y * abs(sides[2].dot(n)) + half.z * abs(sides[4].dot(n)); }
        if (hull == null) { return max(points[0].dot(n), points.last().dot(n)) + radius; }
        if (radius > 0) {
            let base = centerOf(0);
            let isTube = points.length == 2 * ROUND;
            let tip = if (isTube) centerOf(ROUND) else points[ROUND];
            let up = tip.minus(base).unit().dot(n);
            let wide = radius * sqrt(max(0, n.dot(n) - up * up));
            return max(base.dot(n) + wide, tip.dot(n) + (if (isTube) wide else 0));
        }
        return points[farthest(points, n)].dot(n);
    }

    // Ce solide, chaque face rentrée de cette longueur.
    method core(depth: double, to: Core) {
        to.isRound = radius > 0 && hull != null;
        if (to.isRound) {
            let isTube = points.length == 2 * ROUND;
            let base = centerOf(0);
            let tip = if (isTube) centerOf(ROUND) else points[ROUND];
            let long = tip.distance(base);
            let up = tip.minus(base).times(1 / long);
            // La pointe d'un cône rentre plus que ses côtés.
            let down = if (isTube) depth else depth * sqrt(radius * radius + long * long) / radius;
            to.axis = up;
            to.low = base.plus(up.times(depth));
            to.high = tip.minus(up.times(down));
            to.lowRadius = max(0, if (isTube) radius - depth else radius * (long - depth - down) / long);
            to.highRadius = if (isTube) to.lowRadius else 0;
            return;
        }
        if (depth <= 0) { to.points = points; return; }
        to.points = inner;
        if (sort == Sort.Box) {
            let x = sides[0].times(max(0, half.x - depth));
            let y = sides[2].times(max(0, half.y - depth));
            let z = sides[4].times(max(0, half.z - depth));
            for (let i in 0..7) {
                let p = if ((i & 1) == 0) middle.minus(x) else middle.plus(x);
                let q = if ((i & 2) == 0) p.minus(y) else p.plus(y);
                inner[i] = if ((i & 4) == 0) q.minus(z) else q.plus(z);
            }
            return;
        }
        for (let i, p in points) { inner[i] = middle.plus(p.minus(middle).times(0.9)); }
    }

    private method(Vec3) centerOf(first: int) { return points[first].plus(points[first + ROUND / 2]).times(0.5); }
}

method(Piece) roundPiece(mass: Mass, part: Component, ends: Vec3[], radius: double) {
    return Piece { sort: if (ends.length == 1) Sort.Ball else Sort.Pill, mass: mass, part: part, hull: null, ends: ends, radius: radius, half: Vec3 { },
        mould: Mould { faces: [], edges: [] }, points: ends.copy(), sides: [] };
}

method(Piece) hullPiece(mass: Mass, part: Component, hull: Hull, half: Vec3?, radius: double) {
    var middle = Vec3 { };
    for (let p in hull.points) { middle = middle.plus(p.times(1.0 / hull.points.length)); }
    var thin = 1e300;
    for (let i, n in hull.sides) { thin = min(thin, hull.points[hull.mould.faces[i][0]].minus(middle).dot(n)); }
    return Piece { sort: if (half == null) Sort.Hull else Sort.Box, thin: max(0, thin), mass: mass, part: part, hull: hull, ends: [], radius: radius, half: half ?? Vec3 { },
        mould: hull.mould, inner: hull.points.copy(), points: hull.points.copy(), sides: hull.sides.copy() };
}
