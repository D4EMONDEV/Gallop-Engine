// Le squelette d'un personnage : ses os, ses mouvements, et la pose qu'il prend à chaque moment.
import core;

// Une rotation, en quatre nombres.
struct Turn {
    x: double; y: double; z: double; w: double;

    // Entre celle-ci et une autre, par le chemin le plus court.
    method(Turn) toward(t: Turn, share: double) {
        let near = x * t.x + y * t.y + z * t.z + w * t.w;
        let k = if (near < 0) -share else share;
        var a = 1 - share; var b = k;
        if (abs(near) < 0.9995) {
            let angle = acos(min(abs(near), 1));
            a = sin((1 - share) * angle) / sin(angle);
            b = sin(share * angle) / sin(angle) * (if (near < 0) -1 else 1);
        }
        return Turn { x: x * a + t.x * b, y: y * a + t.y * b, z: z * a + t.z * b, w: w * a + t.w * b }.unit();
    }
    method(Turn) unit() {
        let s = sqrt(x * x + y * y + z * z + w * w);
        return if (s < 1e-12) Turn { x: 0, y: 0, z: 0, w: 1 } else Turn { x: x / s, y: y / s, z: z / s, w: w / s };
    }
}

// Où est un os par rapport à celui qui le porte.
struct Joint {
    place: Vec3; turn: Turn; size: Vec3;

    method(Joint) toward(j: Joint, share: double) {
        return Joint { place: place.plus(j.place.minus(place).times(share)), turn: turn.toward(j.turn, share), size: size.plus(j.size.minus(size).times(share)) };
    }

    // La même chose en trois lignes de quatre nombres.
    method(double[12]) lines() {
        let x = turn.x; let y = turn.y; let z = turn.z; let w = turn.w;
        return [(1 - 2 * (y * y + z * z)) * size.x, 2 * (x * y - w * z) * size.y, 2 * (x * z + w * y) * size.z, place.x,
            2 * (x * y + w * z) * size.x, (1 - 2 * (x * x + z * z)) * size.y, 2 * (y * z - w * x) * size.z, place.y,
            2 * (x * z - w * y) * size.x, 2 * (y * z + w * x) * size.y, (1 - 2 * (x * x + y * y)) * size.z, place.z];
    }
}

let NOWHERE: double[12] = [1, 0, 0, 0, 0, 1, 0, 0, 0, 0, 1, 0];

private method(double[12]) after(a: double[12], b: double[12]) {
    var r: double[12] = [0; 12];
    for (let i in 0..8 by 4) {
        for (let j in 0..3) { r[i + j] = a[i] * b[j] + a[i + 1] * b[4 + j] + a[i + 2] * b[8 + j]; }
        r[i + 3] += a[i + 3];
    }
    return r;
}

enum Moved { Place, Turn, Size }

// Ce qui arrive à un os pendant un mouvement : des moments, et ce qu'il est à chacun.
class Track {
    let node: int;
    let what: Moved;
    let times: double[];
    let values: double[];
    let kind: string;                       // LINEAR, STEP ou CUBICSPLINE

    // Sa valeur au moment `t`, sur l'os `j`.
    method(Joint) on(j: Joint, t: double) {
        var low = 0;
        var high = times.length - 1;
        while (high - low > 1) { let m = (low + high) / 2; if (times[m] <= t) { low = m; } else { high = m; } }
        let step = times[high] - times[low];
        let share = if (step <= 0) 0.0 else max(0.0, min((t - times[low]) / step, 1.0));
        if (kind == "STEP") { return put(j, if (share >= 1) high else low, high, 0, step); }
        return put(j, low, high, share, step);
    }

    private method(double) value(at: int, k: int) { return values[at + k]; }

    private method(Joint) put(j: Joint, low: int, high: int, share: double, step: double) {
        let wide = if (what == Moved.Turn) 4 else 3;
        if (kind == "CUBICSPLINE") {
            // Entre deux moments, une courbe : chaque valeur est entourée de ses deux pentes.
            let t2 = share * share; let t3 = t2 * share;
            let curve = (k: int) => (2 * t3 - 3 * t2 + 1) * value((low * 3 + 1) * wide, k) + step * (t3 - 2 * t2 + share) * value((low * 3 + 2) * wide, k)
                + (3 * t2 - 2 * t3) * value((high * 3 + 1) * wide, k) + step * (t3 - t2) * value(high * 3 * wide, k);
            return with(j, [curve(0), curve(1), curve(2), if (wide == 4) curve(3) else 0]);
        }
        let a = low * wide; let b = high * wide;
        if (what == Moved.Turn) {
            let from = Turn { x: values[a], y: values[a + 1], z: values[a + 2], w: values[a + 3] };
            return j with { turn: from.toward(Turn { x: values[b], y: values[b + 1], z: values[b + 2], w: values[b + 3] }, share) };
        }
        let between = (k: int) => values[a + k] + (values[b + k] - values[a + k]) * share;
        return with(j, [between(0), between(1), between(2), 0]);
    }

    private method(Joint) with(j: Joint, v: double[4]) {
        return match (what) {
            Place => j with { place: vec(v[0], v[1], v[2]) };
            Turn => j with { turn: Turn { x: v[0], y: v[1], z: v[2], w: v[3] }.unit() };
            Size => j with { size: vec(v[0], v[1], v[2]) };
        };
    }
}

class Move {
    let name: string;
    let tracks: Track[];
    let length: double;                     // en secondes
}

// Un mouvement demandé : où il en est, et sa part s'il se mêle aux autres.
struct Play { what: Move; time: double; share: double; isOnce: bool; }

// Un os, et où il était quand le modèle a été fait.
struct Bone { node: int; inverse: double[12]; }

class Skeleton {
    let joints: Joint[];                    // la pose de départ
    let parents: int[];                     // qui porte chacun, -1 si personne
    let order: int[];                       // ceux qui portent avant ceux qui sont portés
    let bones: Bone[];
    let moves: Move[];

    method(string[]) names() { return moves.map(m => m.name); }

    method(Move) named(name: string) {
        return moves.find(m => m.name == name) ?? throw EngineError { message: if (moves.length == 0) "ce modèle n'a aucun mouvement" else "ce modèle n'a pas de mouvement « ${name} » ; il a : ${names().join(", ")}" };
    }

    // Ajoute les os de cette pose, douze nombres chacun.
    method pose(plays: Play[], to: float[]) {
        var now = joints;
        for (let i, p in plays) {
            let m = p.what;
            let t = if (m.length <= 0) 0.0 else if (p.isOnce) max(0.0, min(p.time, m.length)) else p.time - floor(p.time / m.length) * m.length;
            let next = joints.copy();
            for (let k in m.tracks) { next[k.node] = k.on(next[k.node], t); }
            now = if (i == 0 || p.share >= 1) next else mixed(now, next, p.share);
        }
        let all = placed(now);
        for (let b in bones) { for (let x in after(all[b.node], b.inverse)) { to.push(float(x)); } }
    }

    private method(Joint[]) mixed(a: Joint[], b: Joint[], share: double) {
        let all: Joint[] = [];
        for (let i, j in a) { all.push(j.toward(b[i], share)); }
        return all;
    }

    // Où est chaque os dans le modèle.
    method(double[12][]) placed(now: Joint[]) {
        let all: double[12][] = [];
        for (let j in now) { all.push(NOWHERE); }
        for (let n in order) {
            let own = now[n].lines();
            all[n] = if (parents[n] < 0) own else after(all[parents[n]], own);
        }
        return all;
    }
}
