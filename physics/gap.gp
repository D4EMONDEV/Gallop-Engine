// L'écart entre deux solides sans creux : où sont leurs deux points les plus proches. C'est la méthode de Gilbert, Johnson et Keerthi : la différence des
// deux solides est elle-même un solide sans creux, et l'on y marche vers (0, 0, 0), un point, un bord ou un triangle après l'autre.
import maths.space;

struct Gap {
    far: double;                            // 0 s'ils se mêlent
    a: Vec3;                                // le point du premier
    b: Vec3;                                // celui du second
}

private let SMALL = 1e-18;                  // le carré d'une longueur que l'on tient pour nulle

// Ce que l'on mesure : des points et tout ce qui est entre eux ; ou un vrai rond, tube ou cône, sans aucun pan.
class Core {
    var points: Vec3[] = [];
    var isRound: bool = false;
    var low: Vec3 = Vec3 { };               // le milieu de ses deux bouts,
    var high: Vec3 = Vec3 { };
    var axis: Vec3 = Vec3 { };              // la direction de l'un à l'autre, de longueur 1,
    var lowRadius: double = 0;              // et leurs rayons : celui du haut est nul pour un cône
    var highRadius: double = 0;

    // Devient cet autre, décalé d'autant.
    method copy(o: Core, by: Vec3) {
        isRound = o.isRound;
        if (isRound) { low = o.low.plus(by); high = o.high.plus(by); axis = o.axis; lowRadius = o.lowRadius; highRadius = o.highRadius; return; }
        while (points.length > o.points.length) { points.pop(); }
        for (let i, p in o.points) { if (i < points.length) { points[i] = p.plus(by); } else { points.push(p.plus(by)); } }
    }

    // La boîte droite où il tient.
    method(Box) box() {
        if (isRound) { let r = max(lowRadius, highRadius); let m = vec(r, r, r); return Box { low: low.low(high).minus(m), high: low.high(high).plus(m) }; }
        var b = Box { low: points[0], high: points[0] };
        for (let p in points) { b.low = b.low.low(p); b.high = b.high.high(p); }
        return b;
    }

    // Son point le plus loin dans cette direction.
    method(Vec3) tip(way: Vec3) {
        if (!isRound) { return points[farthest(points, way)]; }
        let e = way.along(axis);
        let l = e.length();
        let side = if (l > 1e-12) e.times(1 / l) else Vec3 { };
        let p = low.plus(side.times(lowRadius));
        let q = high.plus(side.times(highRadius));
        return if (p.dot(way) > q.dot(way)) p else q;
    }
}

method(Core) coreOf(points: Vec3[]) { return Core { points: points }; }

class Nearest {
    private var p: Vec3[4] = [Vec3 { }; 4];         // jusqu'à quatre points de la différence,
    private var pa: Vec3[4] = [Vec3 { }; 4];        // d'où ils viennent dans chaque solide,
    private var pb: Vec3[4] = [Vec3 { }; 4];
    private var part: double[4] = [0.0; 4];         // et ce que chacun compte dans le point le plus proche de (0, 0, 0)
    private var count: int = 0;

    method(Gap) between(a: Core, b: Core) {
        count = 1;
        pa[0] = if (a.isRound) a.low else a.points[0];
        pb[0] = if (b.isRound) b.low else b.points[0];
        p[0] = pa[0].minus(pb[0]);
        part[0] = 1;
        var near = p[0];
        for (let turn in 1..40) {
            let square = near.dot(near);
            if (square < SMALL) { return Gap { far: 0, a: Vec3 { }, b: Vec3 { } }; }
            let x = a.tip(near.times(-1));
            let y = b.tip(near);
            let next = x.minus(y);
            if (square - near.dot(next) <= 1e-8 * square || has(next)) { break; }           // rien n'est plus près
            p[count] = next;
            pa[count] = x;
            pb[count] = y;
            count++;
            if (count == 2) { shrinkLine(); } else if (count == 3) { shrinkTriangle(); } else if (!shrinkPyramid()) { return Gap { far: 0, a: Vec3 { }, b: Vec3 { } }; }
            near = Vec3 { };
            for (let k in 0..<count) { near = near.plus(p[k].times(part[k])); }
        }
        var x = Vec3 { };
        var y = Vec3 { };
        for (let k in 0..<count) { x = x.plus(pa[k].times(part[k])); y = y.plus(pb[k].times(part[k])); }
        return Gap { far: near.length(), a: x, b: y };
    }

    private method(bool) has(q: Vec3) {
        for (let k in 0..<count) { let d = p[k].minus(q); if (d.dot(d) < SMALL) { return true; } }
        return false;
    }

    // Ne garde que ces points-là, chacun avec sa part.
    private method keep(from: int, to: int, value: double) { p[to] = p[from]; pa[to] = pa[from]; pb[to] = pb[from]; part[to] = value; }

    private method shrinkLine() {
        let d = p[1].minus(p[0]);
        let t = -p[0].dot(d);
        let square = d.dot(d);
        if (t <= 0) { count = 1; part[0] = 1; }
        else if (t >= square) { keep(1, 0, 1); count = 1; }
        else { part[1] = t / square; part[0] = 1 - part[1]; }
    }

    private method shrinkTriangle() {
        let t = onTriangle(p[0], p[1], p[2]);
        take(0, 1, 2, t);
    }

    // Les points i, j, k, avec ces parts : ceux qui ne comptent pas s'en vont.
    private method take(i: int, j: int, k: int, t: Vec3) {
        var n = 0;
        if (t.x > 0) { keep(i, n, t.x); n++; }
        if (t.y > 0) { keep(j, n, t.y); n++; }
        if (t.z > 0) { keep(k, n, t.z); n++; }
        count = n;
    }

    // false si (0, 0, 0) est dedans.
    private method(bool) shrinkPyramid() {
        var best = 1e300;
        var parts = Vec3 { };
        var face = -1;
        for (let f in 0..3) {
            let i = if (f == 3) 1 else 0;                       // les faces 012, 023, 031 et 132
            let j = if (f == 0) 1 else if (f == 1) 2 else 3;
            let k = if (f == 0) 2 else if (f == 1) 3 else if (f == 2) 1 else 2;
            let other = 6 - i - j - k;
            let side = p[j].minus(p[i]).cross(p[k].minus(p[i]));
            let here = -p[i].dot(side);
            let there = p[other].minus(p[i]).dot(side);
            if (here * there > 0 && there * there > SMALL * side.dot(side)) { continue; }           // du même côté que le dernier point
            let t = onTriangle(p[i], p[j], p[k]);
            let near = p[i].times(t.x).plus(p[j].times(t.y)).plus(p[k].times(t.z));
            let square = near.dot(near);
            if (square < best) { best = square; parts = t; face = f; }
        }
        if (face < 0) { return false; }
        // `take` range les points devant : l'ordre croissant évite d'écraser celui que l'on va lire.
        if (face == 0) { take(0, 1, 2, parts); }
        else if (face == 1) { take(0, 2, 3, parts); }
        else if (face == 2) { take(0, 1, 3, vec(parts.x, parts.z, parts.y)); }
        else { take(1, 2, 3, vec(parts.x, parts.z, parts.y)); }
        return true;
    }
}

// Le rang du point le plus loin dans cette direction.
method(int) farthest(points: Vec3[], way: Vec3) {
    var best = 0;
    var far = -1e300;
    for (let i, p in points) { let d = p.dot(way); if (d > far) { far = d; best = i; } }
    return best;
}

// Ce que compte chaque coin de ce triangle dans son point le plus proche de (0, 0, 0).
private method(Vec3) onTriangle(a: Vec3, b: Vec3, c: Vec3) {
    let ab = b.minus(a);
    let ac = c.minus(a);
    let d1 = -ab.dot(a);
    let d2 = -ac.dot(a);
    if (d1 <= 0 && d2 <= 0) { return vec(1, 0, 0); }
    let d3 = -ab.dot(b);
    let d4 = -ac.dot(b);
    if (d3 >= 0 && d4 <= d3) { return vec(0, 1, 0); }
    let vc = d1 * d4 - d3 * d2;
    if (vc <= 0 && d1 >= 0 && d3 <= 0) { let v = d1 / (d1 - d3); return vec(1 - v, v, 0); }
    let d5 = -ab.dot(c);
    let d6 = -ac.dot(c);
    if (d6 >= 0 && d5 <= d6) { return vec(0, 0, 1); }
    let vb = d5 * d2 - d1 * d6;
    if (vb <= 0 && d2 >= 0 && d6 <= 0) { let w = d2 / (d2 - d6); return vec(1 - w, 0, w); }
    let va = d3 * d6 - d5 * d4;
    if (va <= 0 && d4 - d3 >= 0 && d5 - d6 >= 0) { let w = (d4 - d3) / (d4 - d3 + d5 - d6); return vec(0, 1 - w, w); }
    let k = 1 / (va + vb + vc);
    return vec(1 - vb * k - vc * k, vb * k, vc * k);
}

// Les deux points les plus proches de ces deux traits : ce que l'on parcourt de chacun, de 0 à 1.
method(Vec2) nearestLines(a: Vec3, b: Vec3, c: Vec3, d: Vec3) {
    let u = b.minus(a);
    let v = d.minus(c);
    let w = a.minus(c);
    let uu = u.dot(u);
    let vv = v.dot(v);
    let uv = u.dot(v);
    let uw = u.dot(w);
    let vw = v.dot(w);
    let area = uu * vv - uv * uv;
    var s = if (area > 1e-12 * uu * vv) max(0, min(1, (uv * vw - uw * vv) / area)) else 0.0;
    var t = if (vv > SMALL) (uv * s + vw) / vv else 0.0;
    if (t < 0) { t = 0; s = if (uu > SMALL) max(0, min(1, -uw / uu)) else 0; }
    else if (t > 1) { t = 1; s = if (uu > SMALL) max(0, min(1, (uv - uw) / uu)) else 0; }
    return vec(s, t);
}

test "l'écart de deux boîtes, par un coin, un bord ou une face" {
    let box = (x: double, y: double, z: double) => { let l: Vec3[] = []; for (let i in 0..7) { l.push(vec(x + (i & 1), y + (i >> 1 & 1), z + (i >> 2 & 1))); } return coreOf(l); };
    let n = Nearest { };
    let g = n.between(box(0, 0, 0), box(3, 0.5, 0.2));
    check(abs(g.far - 2) < 1e-9 && abs(g.a.x - 1) < 1e-9 && abs(g.b.x - 3) < 1e-9 && abs(g.a.y - g.b.y) < 1e-9);
    check(abs(n.between(box(0, 0, 0), box(2, 3, 0)).far - sqrt(5)) < 1e-9);
    check(abs(n.between(box(0, 0, 0), box(2, 3, 4)).far - sqrt(14)) < 1e-9);
    check(n.between(box(0, 0, 0), box(0.5, 0.9, -0.3)).far == 0);
    check(n.between(box(0, 0, 0), coreOf([vec(0.5, 0.5, 0.5)])).far == 0);
    check(abs(n.between(coreOf([vec(-1, 1.5, 0.5), vec(3, 1.5, 0.5)]), box(0, 0, 0)).far - 0.5) < 1e-9);
}

// Deux nuages de points au hasard : aucun autre plan ne les sépare mieux que celui des deux points trouvés.
test "l'écart trouvé est bien le plus petit" {
    seedRandom(5);
    let n = Nearest { };
    var apart = 0;
    for (let turn in 1..3000) {
        let cloud = (x: double) => { let l: Vec3[] = []; for (let i in 1..random(1..12)) { l.push(vec(x + random(), random(), random())); } return l; };
        let a = cloud(0);
        let b = cloud(random() * 2);
        let g = n.between(coreOf(a), coreOf(b));
        if (g.far == 0) { continue; }
        apart++;
        let way = g.b.minus(g.a).unit();
        let gap = b[farthest(b, way.times(-1))].dot(way) - a[farthest(a, way)].dot(way);
        check(abs(gap - g.far) < 1e-6 && abs(g.a.distance(g.b) - g.far) < 1e-9);
    }
    check(apart > 1000 && apart < 3000);
}

test "un tube est un vrai rond" {
    let n = Nearest { };
    let tube = Core { isRound: true, low: vec(0, 0, 0), high: vec(0, 0, 4), axis: vec(0, 0, 1), lowRadius: 1, highRadius: 1 };
    let other = Core { isRound: true, low: vec(3 * cos(0.3), 3 * sin(0.3), 1), high: vec(3 * cos(0.3), 3 * sin(0.3), 3), axis: vec(0, 0, 1), lowRadius: 1, highRadius: 1 };
    let g = n.between(tube, other);
    check(abs(g.far - 1) < 1e-6 && g.b.minus(g.a).unit().distance(vec(cos(0.3), sin(0.3), 0)) < 1e-3);
}

test "deux traits" {
    let t = nearestLines(vec(0, 0, 0), vec(2, 0, 0), vec(1, 1, -1), vec(1, 1, 3));
    check(abs(t.x - 0.5) < 1e-9 && abs(t.y - 0.25) < 1e-9);
    check(nearestLines(vec(0, 0, 0), vec(1, 0, 0), vec(2, 0, 1), vec(5, 0, 1)) == vec(1, 0));
}
