// Des solides pleins et sans creux : leurs points, leurs faces, leurs arêtes, et ce qu'ils pèsent.
import maths.space;

// Comment les points d'un solide sont reliés. Toutes les boîtes ont le même moule, quelle que soit leur taille.
class Mould {
    let faces: int[][];                     // les points de chaque face, dans le sens inverse des aiguilles d'une montre pour qui la regarde de dehors
    let edges: int[][];                     // les arêtes, rangées par direction : deux points chacune, et toutes celles d'un rang sont parallèles
}

// Un solide sans creux, vu de l'objet qui le porte.
class Hull {
    let mould: Mould;
    let points: Vec3[];
    let sides: Vec3[];                      // vers où regarde chaque face

    constructor(mould: Mould, points: Vec3[]) {
        this.mould = mould;
        this.points = points;
        sides = mould.faces.map(f => sideOf(points, f));
    }
}

private method(Vec3) sideOf(points: Vec3[], face: int[]) {
    var sum = Vec3 { };
    let a = points[face[0]];
    for (let i in 2..<face.length) { sum = sum.plus(points[face[i - 1]].minus(a).cross(points[face[i]].minus(a))); }
    return sum.unit(vec(0, 1, 0));
}

method(Mould) mouldOf(points: Vec3[], faces: int[][]) {
    let edges: int[][] = [];
    let ways: Vec3[] = [];
    for (let f in faces) {
        for (let i in 0..<f.length) {
            let a = f[i];
            let b = f[(i + 1) % f.length];
            if (a > b) { continue; }                                // chaque arête est à deux faces : on la prend une seule fois
            let way = points[b].minus(points[a]).unit();
            var rank = ways.length;
            for (let j, w in ways) { if (abs(w.dot(way)) > 1 - 1e-9) { rank = j; } }
            if (rank == ways.length) { ways.push(way); edges.push([]); }
            edges[rank].pushAll([a, b]);
        }
    }
    return Mould { faces: faces, edges: edges };
}

// --- Les formes, larges d'un mètre et centrées ---

// Le point i est du côté droit si son bit 1 est mis, en haut pour le bit 2, vers nous pour le bit 4. Les faces vont par deux : x, y, z.
method(Hull) boxHull() {
    let points: Vec3[] = [];
    for (let i in 0..7) { points.push(vec(if ((i & 1) == 0) -0.5 else 0.5, if ((i & 2) == 0) -0.5 else 0.5, if ((i & 4) == 0) -0.5 else 0.5)); }
    return Hull(mouldOf(points, [[1, 3, 7, 5], [0, 4, 6, 2], [2, 6, 7, 3], [0, 1, 5, 4], [4, 5, 7, 6], [0, 2, 3, 1]]), points);
}

let ROUND = 16;                             // en combien de pans se découpe ce qui est rond

// Les points de 0 à ROUND - 1 font le tour du bas, les suivants celui du haut.
method(Hull) tubeHull() {
    let points: Vec3[] = [];
    for (let y in [-0.5, 0.5]) { for (let i in 0..<ROUND) { points.push(vec(ACROSS[i] / 2, y, AHEAD[i] / 2)); } }
    let faces: int[][] = [];
    for (let i in 0..<ROUND) { let j = (i + 1) % ROUND; faces.push([i, ROUND + i, ROUND + j, j]); }
    let low: int[] = [];
    let high: int[] = [];
    for (let i in 0..<ROUND) { low.push(i); high.push(2 * ROUND - 1 - i); }
    faces.push(low);
    faces.push(high);
    return Hull(mouldOf(points, faces), points);
}

// Les points de 0 à ROUND - 1 font le tour du bas, le dernier est la pointe.
method(Hull) coneHull() {
    let points: Vec3[] = [];
    for (let i in 0..<ROUND) { points.push(vec(ACROSS[i] / 2, -0.5, AHEAD[i] / 2)); }
    points.push(vec(0, 0.5, 0));
    let faces: int[][] = [];
    let low: int[] = [];
    for (let i in 0..<ROUND) { faces.push([i, ROUND, (i + 1) % ROUND]); low.push(i); }
    faces.push(low);
    return Hull(mouldOf(points, faces), points);
}

// Le tour, en ROUND pas : cos et sin de chacun.
let ACROSS = [1.0, 0.9238795325112867, 0.7071067811865476, 0.3826834323650898, 0.0, -0.3826834323650897, -0.7071067811865475, -0.9238795325112867, -1.0, -0.9238795325112868, -0.7071067811865477, -0.3826834323650903, 0.0, 0.38268343236509, 0.7071067811865474, 0.9238795325112865];
let AHEAD = [0.0, 0.3826834323650898, 0.7071067811865475, 0.9238795325112867, 1.0, 0.9238795325112867, 0.7071067811865476, 0.3826834323650899, 0.0, -0.3826834323650897, -0.7071067811865475, -0.9238795325112865, -1.0, -0.9238795325112866, -0.7071067811865477, -0.3826834323650904];

// Une boule de quatre-vingts triangles : pour celles que l'on a aplaties. Une vraie boule se passe de points.
method(Hull) roundHull() {
    let g = (1 + sqrt(5)) / 2;
    let points: Vec3[] = [vec(-1, g, 0), vec(1, g, 0), vec(-1, -g, 0), vec(1, -g, 0), vec(0, -1, g), vec(0, 1, g), vec(0, -1, -g), vec(0, 1, -g),
        vec(g, 0, -1), vec(g, 0, 1), vec(-g, 0, -1), vec(-g, 0, 1)].map(p => p.unit().times(0.5));
    let first = [[0, 11, 5], [0, 5, 1], [0, 1, 7], [0, 7, 10], [0, 10, 11], [1, 5, 9], [5, 11, 4], [11, 10, 2], [10, 7, 6], [7, 1, 8],
        [3, 9, 4], [3, 4, 2], [3, 2, 6], [3, 6, 8], [3, 8, 9], [4, 9, 5], [2, 4, 11], [6, 2, 10], [8, 6, 7], [9, 8, 1]];
    let faces: int[][] = [];
    let known: int[int] = [];
    let half = (a: int, b: int) => {
        let key = min(a, b) * 100 + max(a, b);
        return known[key] ?? { points.push(points[a].plus(points[b]).unit().times(0.5)); known[key] = points.length - 1; give points.length - 1; };
    };
    for (let f in first) {
        let a = half(f[0], f[1]);
        let b = half(f[1], f[2]);
        let c = half(f[2], f[0]);
        faces.pushAll([[f[0], a, c], [f[1], b, a], [f[2], c, b], [a, b, c]]);
    }
    return Hull(mouldOf(points, faces), points);
}

// --- Le poids ---

// Ce qu'il faut savoir d'un solide pour le faire tourner : son volume, son milieu, et comment sa matière est répartie autour. Plusieurs s'ajoutent.
class Heft {
    var volume: double = 0;
    var first: Vec3 = Vec3 { };             // la somme des places de sa matière
    var xx: double = 0; var yy: double = 0; var zz: double = 0;         // et celles de leurs carrés
    var xy: double = 0; var xz: double = 0; var yz: double = 0;

    method(Vec3) middle() { return if (volume > 0) first.times(1 / volume) else Vec3 { }; }

    private method spread(p: Vec3, k: double) {
        xx += k * p.x * p.x; yy += k * p.y * p.y; zz += k * p.z * p.z;
        xy += k * p.x * p.y; xz += k * p.x * p.z; yz += k * p.y * p.z;
    }

    // Un solide sans creux : une pyramide par triangle, dont la pointe est en (0, 0, 0).
    method add(h: Hull) {
        for (let f in h.mould.faces) {
            let a = h.points[f[0]];
            for (let i in 2..<f.length) {
                let b = h.points[f[i - 1]];
                let c = h.points[f[i]];
                let v = a.dot(b.cross(c)) / 6;
                let sum = a.plus(b).plus(c);
                volume += v;
                first = first.plus(sum.times(v / 4));
                spread(sum, v / 20); spread(a, v / 20); spread(b, v / 20); spread(c, v / 20);
            }
        }
    }

    // Une boule, ou une gélule si ses deux bouts sont écartés.
    method add(a: Vec3, b: Vec3, radius: double) {
        let long = b.minus(a);
        let l = long.length();
        let way = long.unit();
        let ball = 4 * PI * radius * radius * radius / 3;
        let tube = PI * radius * radius * l;
        let middle = a.plus(b).times(0.5);
        volume += ball + tube;
        first = first.plus(middle.times(ball + tube));
        spread(middle, ball + tube);
        let across = ball * radius * radius / 5 + tube * radius * radius / 4;
        let length = ball * (radius * radius / 5 + l * l / 4 + 3 * l * radius / 8) + tube * l * l / 12;
        xx += across; yy += across; zz += across;
        spread(way, length - across);
    }

    // Ce qui résiste à le faire tourner autour de son milieu, pour cette masse : xx, yy, zz, xy, xz, yz.
    method(double[]) inertia(mass: double) {
        let m = middle();
        let k = mass / volume;
        let x = (xx - volume * m.x * m.x) * k;
        let y = (yy - volume * m.y * m.y) * k;
        let z = (zz - volume * m.z * m.z) * k;
        return [y + z, x + z, x + y, -(xy - volume * m.x * m.y) * k, -(xz - volume * m.x * m.z) * k, -(yz - volume * m.y * m.z) * k];
    }
}

// L'inverse d'un tel tableau.
method(double[]) inverted(t: double[]) {
    let a = t[1] * t[2] - t[5] * t[5];
    let b = t[4] * t[5] - t[3] * t[2];
    let c = t[3] * t[5] - t[4] * t[1];
    let d = 1 / (t[0] * a + t[3] * b + t[4] * c);
    return [a * d, (t[0] * t[2] - t[4] * t[4]) * d, (t[0] * t[1] - t[3] * t[3]) * d, b * d, c * d, (t[3] * t[4] - t[0] * t[5]) * d];
}

private method(bool) isNear(a: double, b: double) { return abs(a - b) < 1e-9 * max(1, abs(b)); }

test "chaque face regarde dehors, et chaque arête sert deux fois" {
    for (let h in [boxHull(), tubeHull(), coneHull(), roundHull()]) {
        for (let i, f in h.mould.faces) { check(h.sides[i].dot(h.points[f[0]]) > 0.1); }
        let edges = h.mould.edges.map(e => e.length / 2).sum();
        check(h.points.length - edges + h.mould.faces.length == 2);
    }
    check(boxHull().mould.edges.length == 3 && tubeHull().mould.edges.length == 1 + ROUND / 2);
}

test "le poids d'une boîte, d'une boule et d'une gélule" {
    let box = Heft { };
    let h = boxHull();
    box.add(Hull(h.mould, h.points.map(p => p.scaled(vec(1, 2, 3)).plus(vec(5, 6, 7)))));
    check(isNear(box.volume, 6) && box.middle().distance(vec(5, 6, 7)) < 1e-9);
    let i = box.inertia(12);
    check(isNear(i[0], 13) && isNear(i[1], 10) && isNear(i[2], 5) && isNear(i[3] + 1, 1) && isNear(i[4] + 1, 1));
    let ball = Heft { };
    ball.add(vec(1, 2, 3), vec(1, 2, 3), 2);
    check(isNear(ball.inertia(5)[0], 8) && isNear(ball.inertia(5)[4] + 1, 1));
    // Une gélule pèse un peu moins qu'un tube de la même longueur, et résiste donc un peu moins.
    let pill = Heft { };
    pill.add(vec(0, -1, 0), vec(0, 1, 0), 0.5);
    let p = pill.inertia(1);
    check(isNear(p[0], p[2]) && p[1] < 0.125 && p[1] > 0.1 && p[0] > 0.5 && p[0] < 0.8125);
    let v = inverted([4.0, 5, 6, 1, 0.5, 0.2]);
    check(isNear(4 * v[0] + 1 * v[3] + 0.5 * v[4], 1) && isNear(1 + 1 * v[0] + 5 * v[3] + 0.2 * v[4], 1));
}
