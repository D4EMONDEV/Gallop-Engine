// Un décor : des triangles, creux et bosses compris. Il ne bouge pas de lui-même.
import maths.space;
import physics.hull;

// Un triangle seul, vu comme un solide sans épaisseur.
method(Mould) triangleMould() { return Mould { faces: [[0, 1, 2], [0, 2, 1]], edges: [[0, 1], [1, 2], [2, 0]] }; }

class Mesh {
    let corners: Vec3[];                    // trois par triangle
    // L'arbre : chaque branche coupe ses triangles en deux moitiés. Ses enfants sont en 2i + 1 et 2i + 2.
    private let order: int[] = [];
    private let lows: Vec3[] = [];
    private let highs: Vec3[] = [];
    private let firsts: int[] = [];
    private let counts: int[] = [];
    private let lefts: int[] = [];
    // Pour chaque arête de chaque triangle : false si le triangle d'à côté la prolonge à plat ou en creux. On ne peut pas buter dessus.
    let isSharp: bool[] = [];

    constructor(corners: Vec3[]) {
        this.corners = corners;
        for (let i in 0..<corners.length / 3) { order.push(i); }
        if (order.length > 0) { build(0, order.length); }
        findSharp();
    }

    method(int) count() { return corners.length / 3; }
    method(Vec3) low() { return if (lows.length > 0) lows[0] else Vec3 { }; }
    method(Vec3) high() { return if (highs.length > 0) highs[0] else Vec3 { }; }

    private method(int) build(first: int, count: int) {
        let me = lows.length;
        var l = vec(1e300, 1e300, 1e300);
        var h = vec(-1e300, -1e300, -1e300);
        for (let i in first..<first + count) { for (let k in 0..2) { let p = corners[order[i] * 3 + k]; l = l.low(p); h = h.high(p); } }
        lows.push(l); highs.push(h); firsts.push(first); counts.push(count); lefts.push(-1);
        if (count > 4) {
            let size = h.minus(l);
            let axis = if (size.x > size.y && size.x > size.z) 0 else if (size.y > size.z) 1 else 2;
            let part = order.slice(first, first + count);
            part.sortBy(t => corners[t * 3].at(axis) + corners[t * 3 + 1].at(axis) + corners[t * 3 + 2].at(axis));
            for (let i, t in part) { order[first + i] = t; }
            let half = count / 2;
            build(first, half);
            lefts[me] = build(first + half, count - half);          // l'enfant de gauche suit aussitôt ; on retient l'autre
        }
        return me;
    }

    // Les triangles dont la boîte touche celle-ci.
    method find(low: Vec3, high: Vec3, found: int[]) { if (lows.length > 0) { gather(0, low, high, found); } }
    private method gather(n: int, low: Vec3, high: Vec3, found: int[]) {
        let l = lows[n];
        let h = highs[n];
        if (l.x > high.x || h.x < low.x || l.y > high.y || h.y < low.y || l.z > high.z || h.z < low.z) { return; }
        if (lefts[n] >= 0) { gather(n + 1, low, high, found); gather(lefts[n], low, high, found); return; }
        for (let i in firsts[n]..<firsts[n] + counts[n]) {
            let t = order[i] * 3;
            let a = corners[t]; let b = corners[t + 1]; let c = corners[t + 2];
            let tl = a.low(b).low(c);
            let th = a.high(b).high(c);
            if (tl.x > high.x || th.x < low.x || tl.y > high.y || th.y < low.y || tl.z > high.z || th.z < low.z) { continue; }
            found.push(order[i]);
        }
    }

    private method findSharp() {
        // Deux triangles sont voisins quand ils ont deux coins au même endroit, au dixième de millimètre près.
        let name = (p: Vec3) => "${round(p.x * 10000)} ${round(p.y * 10000)} ${round(p.z * 10000)}";
        let ids: int[string] = [];
        let id: int[] = [];
        for (let p in corners) { let n = name(p); let i = ids[n] ?? ids.length; ids[n] = i; id.push(i); }
        let owner: int[int] = [];                       // l'arête d'un triangle, par ses deux coins
        for (let e in 0..<corners.length) { owner[id[e] * ids.length + id[nextOf(e)]] = e; }
        for (let e in 0..<corners.length) {
            let other = owner[id[nextOf(e)] * ids.length + id[e]];
            if (other == null) { isSharp.push(true); continue; }
            let tip = corners[nextOf(nextOf(other))];   // le troisième coin du voisin est-il sous notre triangle ?
            let n = sideOf(e / 3);
            let depth = tip.minus(corners[e]).dot(n);
            isSharp.push(depth < -0.01 * tip.distance(corners[e]));
        }
    }
    private static method(int) nextOf(e: int) { return if (e % 3 == 2) e - 2 else e + 1; }

    method(Vec3) sideOf(t: int) {
        let a = corners[t * 3];
        return corners[t * 3 + 1].minus(a).cross(corners[t * 3 + 2].minus(a)).unit(vec(0, 1, 0));
    }
}
