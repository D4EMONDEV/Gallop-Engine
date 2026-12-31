// Par où deux solides se touchent : dans quelle direction l'un repousse l'autre, et en quels points.
import maths.space;
import physics.gap;
import physics.hull;
import physics.piece;

// Ce que l'on trouve : de quoi remplir un Contact.
class Bag {
    var way: Vec3 = Vec3 { };               // du premier vers le second
    let places: Vec3[] = [];
    let gaps: double[] = [];                // ce qui les sépare en ce point ; en dessous de 0, de combien ils se mêlent
    let marks: int[] = [];                  // de quel coin et de quelle arête il vient : le même point garde sa marque d'un pas à l'autre
    var isRound: bool = false;

    method clear() { places.clear(); gaps.clear(); marks.clear(); isRound = false; }
    method add(p: Vec3, gap: double, mark: int) { places.push(p); gaps.push(gap); marks.push(mark); }
    method(int) count() { return places.length; }

    // N'en garde que quatre, ceux qui tiennent le mieux : les plus écartés.
    method thin() {
        if (places.length <= 4) { return; }
        let u = sideways(way);
        var a = 0; var b = 0; var c = 0; var d = 0;
        var best = -1e300;
        for (let i, p in places) { let s = p.dot(u); if (s > best) { best = s; a = i; } }
        best = -1;
        for (let i, p in places) { let v = p.minus(places[a]); let s = v.dot(v); if (s > best) { best = s; b = i; } }
        let across = way.cross(places[b].minus(places[a]));
        var most = -1e300;
        var least = 1e300;
        for (let i, p in places) {
            let s = p.minus(places[a]).dot(across);
            if (s > most) { most = s; c = i; }
            if (s < least) { least = s; d = i; }
        }
        let kept = [a, b, c, d];
        kept.sort();
        var n = 0;
        for (let i, k in kept) {
            if (i > 0 && kept[i - 1] == k) { continue; }
            places[n] = places[k]; gaps[n] = gaps[k]; marks[n] = marks[k];
            n++;
        }
        while (places.length > n) { places.pop(); gaps.pop(); marks.pop(); }
    }
}

// Une direction en travers de celle-ci, toujours la même pour deux directions voisines.
method(Vec3) sideways(n: Vec3) {
    let v = if (abs(n.x) < 0.57) Vec3 { x: 0, y: n.z, z: -n.y } else Vec3 { x: -n.z, y: 0, z: n.x };
    return v.unit();
}

private method(bool) isSamePlace(a: Vec3, b: Vec3) { return abs(a.x - b.x) + abs(a.y - b.y) + abs(a.z - b.z) < 1e-9; }

private let FACE = 0.002;                   // un choc par une arête ne l'emporte sur un choc par une face que s'il est plus court d'autant, en mètres :
                                            // une boîte posée tient ainsi sur quatre points, et non sur un seul
private let DEEP = 0.02;                    // de combien rentrent les cœurs, au plus
private let FLAT = 0.985;                   // une face à moins de dix degrés de la direction du choc est posée à plat
private let SAME = 0.0005;                  // de même entre deux faces : celle du premier solide sert tant que l'autre ne vaut pas mieux

class Clash {
    let near: Nearest = Nearest { };
    private var shape: Vec3[] = [];         // la face que l'on découpe, et la même un coup de ciseaux plus tard
    private var next: Vec3[] = [];
    private var names: int[] = [];
    private var nextNames: int[] = [];
    let coreA: Core = Core { };
    let coreB: Core = Core { };
    private var found: double = 0;          // ce que rend une recherche : l'écart,
    private var foundWay: Vec3 = Vec3 { };  // la direction,
    private var foundAt: int = 0;           // et la face

    // Remplit `bag` : vide s'ils sont à plus de `margin` l'un de l'autre.
    method meet(a: Piece, b: Piece, margin: double, bag: Bag) {
        bag.clear();
        if (b.hull == null) {
            if (a.hull == null) { rounds(a, b, margin, bag); } else { roundOn(a, b, margin, bag); }
        } else if (a.hull == null) {
            roundOn(b, a, margin, bag);
            bag.way = bag.way.times(-1);
        } else if (a.sort == Sort.Box && b.sort == Sort.Box) { boxes(a, b, margin, bag); }
        else { hulls(a, b, margin, bag); }
        bag.thin();
    }

    // --- Ce qui est rond ---

    // Deux boules ou gélules.
    private method rounds(a: Piece, b: Piece, margin: double, bag: Bag) {
        bag.isRound = true;
        let a0 = a.points[0]; let a1 = a.points.last();
        let b0 = b.points[0]; let b1 = b.points.last();
        let reach = a.radius + b.radius;
        let t = nearestLines(a0, a1, b0, b1);
        let p = a0.mix(a1, t.x);
        let q = b0.mix(b1, t.y);
        let far = p.distance(q);
        if (far - reach > margin) { return; }
        bag.way = q.minus(p).unit(b.middle.minus(a.middle).unit(vec(0, 1, 0)));
        // Deux gélules côte à côte se touchent sur une longueur : par ses deux bouts.
        if (a.sort == Sort.Pill && b.sort == Sort.Pill) {
            let u = a1.minus(a0);
            let v = b1.minus(b0);
            let long = u.length();
            let along = u.times(1 / long);
            if (v.cross(along).length() < SIDE * v.length()) {
                let s0 = b0.minus(a0).dot(along);
                let s1 = b1.minus(a0).dot(along);
                let from = max(0, min(s0, s1));
                let to = min(long, max(s0, s1));
                if (to - from > 0.01) {
                    for (let i, s in [from, to]) {
                        let here = a0.plus(along.times(s));
                        let there = b0.plus(v.times((s - s0) / (s1 - s0)));
                        let gap = there.minus(here).dot(bag.way) - reach;
                        if (gap <= margin) { bag.add(here.plus(bag.way.times(a.radius + gap / 2)), gap, i); }
                    }
                    if (bag.count() > 0) { return; }
                }
            }
        }
        bag.add(p.plus(bag.way.times(a.radius + (far - reach) / 2)), far - reach, 0);
    }

    // Une boule ou une gélule contre un solide qui a des faces.
    private method roundOn(h: Piece, r: Piece, margin: double, bag: Bag) {
        bag.isRound = true;
        h.core(0, coreA);
        r.core(0, coreB);
        let g = near.between(coreA, coreB);
        if (g.far - r.radius > margin) { bag.way = g.b.minus(g.a).times(1 / g.far); return; }
        var face = -1;
        if (g.far > 1e-6) { bag.way = g.b.minus(g.a).times(1 / g.far); }
        else {
            faces(h, r.points);                                     // son milieu est entré dedans : il sort par la face la plus proche
            face = foundAt;
            bag.way = foundWay;
        }
        if (r.sort == Sort.Pill) {
            // Couchée sur une face, elle la touche par ses deux bouts.
            if (face < 0) { for (let i, s in h.sides) { if (s.dot(bag.way) > 0.998) { face = i; } } }
            if (face >= 0) {
                let n = h.sides[face];
                let at = h.points[h.mould.faces[face][0]];
                shape.clear(); names.clear();
                shape.push(r.points[0]); shape.push(r.points[1]); names.push(0); names.push(1);
                trimLine(h, face);
                if (shape.length == 2) {
                    let first = bag.way;
                    bag.way = n;
                    for (let i, p in shape) {
                        let far = p.minus(at).dot(n);
                        if (far - r.radius <= margin) { bag.add(p.minus(n.times((far + r.radius) / 2)), far - r.radius, i); }
                    }
                    if (bag.count() > 0) { return; }
                    bag.way = first;
                }
            }
        }
        if (g.far > 1e-6) { bag.add(g.a.plus(bag.way.times((g.far - r.radius) / 2)), g.far - r.radius, 0); return; }
        let deep = r.points[farthest(r.points, bag.way.times(-1))];
        bag.add(deep.minus(bag.way.times((found + r.radius) / 2)), found - r.radius, 0);
    }

    // Ne garde de ce trait que ce qui est au-dessus de cette face.
    private method trimLine(h: Piece, face: int) {
        let around = h.mould.faces[face];
        for (let i in 0..<around.length) {
            let a = h.points[around[i]];
            let out = h.points[around[(i + 1) % around.length]].minus(a).cross(h.sides[face]);
            let s = shape[0].minus(a).dot(out);
            let t = shape[1].minus(a).dot(out);
            if (s > 0 && t > 0) { shape.clear(); return; }
            if (s > 0) { shape[0] = shape[0].mix(shape[1], s / (s - t)); } else if (t > 0) { shape[1] = shape[1].mix(shape[0], t / (t - s)); }
        }
    }

    // --- Deux solides à faces ---

    // La face de `h` dont ces points sont le plus loin, ou le moins enfoncés.
    private method faces(h: Piece, points: Vec3[]) {
        found = -1e300;
        for (let i, n in h.sides) {
            var least = 1e300;
            for (let p in points) { least = min(least, p.x * n.x + p.y * n.y + p.z * n.z); }
            let far = least - h.points[h.mould.faces[i][0]].dot(n);
            if (far > found) { found = far; foundAt = i; foundWay = n; }
        }
    }

    private method hulls(a: Piece, b: Piece, margin: double, bag: Bag) {
        // Ils se mêlent rarement de plus d'un centimètre : leurs cœurs, rentrés d'un peu plus, sont alors séparés, et leur écart donne la direction.
        a.core(min(DEEP, 0.2 * a.thin), coreA);
        b.core(min(DEEP, 0.2 * b.thin), coreB);
        let g = near.between(coreA, coreB);
        if (g.far > 1e-6) { shallow(a, b, g.b.minus(g.a).times(1 / g.far), g.a.plus(g.b).times(0.5), margin, bag); return; }
        bag.way = Vec3 { };
        faces(a, b.points);
        if (found > margin) { return; }
        let onA = found; let faceA = foundAt;
        faces(b, a.points);
        if (found > margin) { return; }
        let onB = found; let faceB = foundAt;
        // Les arêtes : chaque direction de l'un contre chacune de l'autre.
        var best = max(onA, onB) + FACE;
        var lineA = -1; var lineB = -1;
        var way = Vec3 { };
        for (let i, e in a.mould.edges) {
            let u = a.points[e[1]].minus(a.points[e[0]]).unit();
            for (let j, f in b.mould.edges) {
                let v = b.points[f[1]].minus(b.points[f[0]]).unit();
                let n = u.cross(v);
                let l = n.length();
                if (l < 0.02) { continue; }                          // presque parallèles : une face fera mieux
                let x = n.x / l; let y = n.y / l; let z = n.z / l;
                var la = 1e300; var ha = -1e300; var lb = 1e300; var hb = -1e300;
                for (let p in a.points) { let s = p.x * x + p.y * y + p.z * z; la = min(la, s); ha = max(ha, s); }
                for (let p in b.points) { let s = p.x * x + p.y * y + p.z * z; lb = min(lb, s); hb = max(hb, s); }
                let ahead = lb - ha;
                let behind = la - hb;
                let far = max(ahead, behind);
                if (far > margin) { return; }
                if (far > best) { best = far; lineA = i; lineB = j; way = if (ahead > behind) Vec3 { x: x, y: y, z: z } else Vec3 { x: -x, y: -y, z: -z }; }
            }
        }
        if (lineA >= 0) { crossed(a, b, lineA, lineB, way, best, bag); return; }
        if (onB > onA + SAME) { clip(b, a, faceB, margin, bag); bag.way = bag.way.times(-1); } else { clip(a, b, faceA, margin, bag); }
    }

    // Deux solides à peine mêlés, ou séparés, dans cette direction.
    private method shallow(a: Piece, b: Piece, n: Vec3, at: Vec3, margin: double, bag: Bag) {
        let ha = a.reach(n);
        let lb = -b.reach(n.times(-1));
        if (lb - ha > margin) { bag.way = n; return; }           // cette direction les sépare : on s'en souviendra
        var faceA = 0; var faceB = 0;
        var alikeA = -1.0; var alikeB = -1.0;
        for (let i, s in a.sides) { let d = s.dot(n); if (d > alikeA && !a.isCurved(i)) { alikeA = d; faceA = i; } }
        for (let i, s in b.sides) { let d = -s.dot(n); if (d > alikeB && !b.isCurved(i)) { alikeB = d; faceB = i; } }
        if (max(alikeA, alikeB) > FLAT) {
            if (alikeB > alikeA + 1e-4) { clip(b, a, faceB, margin, bag); bag.way = bag.way.times(-1); } else { clip(a, b, faceA, margin, bag); }
            if (bag.count() > 0) { return; }
        }
        bag.way = n;
        // Deux arêtes parallèles, comme deux tubes couchés côte à côte, se touchent sur une longueur : par ses deux bouts.
        let e = a.ridge(n);
        let f = if (e != null) b.ridge(n.times(-1)) else null;
        if (e != null && f != null) {
            let p = e.a;
            let u = e.b.minus(p);
            let q = f.a;
            let v = f.b.minus(q);
            let long = u.length();
            let way = u.times(1 / long);
            if (v.cross(way).length() < SIDE * v.length()) {
                let s0 = q.minus(p).dot(way);
                let s1 = s0 + v.dot(way);
                let from = max(0, min(s0, s1));
                let to = min(long, max(s0, s1));
                if (to - from > 0.01) {
                    for (let i, s in [from, to]) {
                        let here = p.plus(way.times(s));
                        let gap = q.plus(v.times((s - s0) / (s1 - s0))).minus(here).dot(n);
                        if (gap <= margin) { bag.add(here.plus(n.times(gap / 2)), gap, 2000000 + i); }
                    }
                    if (bag.count() > 0) { return; }
                }
            }
        }
        bag.add(at.plus(n.times((ha + lb) / 2 - at.dot(n))), lb - ha, 1000000);
    }

    // Deux boîtes : la même chose, mais leurs trois directions suffisent.
    private method boxes(a: Piece, b: Piece, margin: double, bag: Bag) {
        let t = b.middle.minus(a.middle);
        let u0 = a.sides[0]; let u1 = a.sides[2]; let u2 = a.sides[4];
        let v0 = b.sides[0]; let v1 = b.sides[2]; let v2 = b.sides[4];
        let ha = a.half; let hb = b.half;
        let r00 = u0.dot(v0); let r01 = u0.dot(v1); let r02 = u0.dot(v2);
        let r10 = u1.dot(v0); let r11 = u1.dot(v1); let r12 = u1.dot(v2);
        let r20 = u2.dot(v0); let r21 = u2.dot(v1); let r22 = u2.dot(v2);
        let a00 = abs(r00); let a01 = abs(r01); let a02 = abs(r02);
        let a10 = abs(r10); let a11 = abs(r11); let a12 = abs(r12);
        let a20 = abs(r20); let a21 = abs(r21); let a22 = abs(r22);
        let t0 = t.dot(u0); let t1 = t.dot(u1); let t2 = t.dot(u2);

        var onA = abs(t0) - ha.x - hb.x * a00 - hb.y * a01 - hb.z * a02;
        var faceA = if (t0 > 0) 0 else 1;
        let s1 = abs(t1) - ha.y - hb.x * a10 - hb.y * a11 - hb.z * a12;
        if (s1 > onA) { onA = s1; faceA = if (t1 > 0) 2 else 3; }
        let s2 = abs(t2) - ha.z - hb.x * a20 - hb.y * a21 - hb.z * a22;
        if (s2 > onA) { onA = s2; faceA = if (t2 > 0) 4 else 5; }
        if (onA > margin) { bag.way = a.sides[faceA]; return; }

        let w0 = t.dot(v0); let w1 = t.dot(v1); let w2 = t.dot(v2);
        var onB = abs(w0) - hb.x - ha.x * a00 - ha.y * a10 - ha.z * a20;
        var faceB = if (w0 < 0) 0 else 1;
        let q1 = abs(w1) - hb.y - ha.x * a01 - ha.y * a11 - ha.z * a21;
        if (q1 > onB) { onB = q1; faceB = if (w1 < 0) 2 else 3; }
        let q2 = abs(w2) - hb.z - ha.x * a02 - ha.y * a12 - ha.z * a22;
        if (q2 > onB) { onB = q2; faceB = if (w2 < 0) 4 else 5; }
        if (onB > margin) { bag.way = b.sides[faceB].times(-1); return; }
        bag.way = Vec3 { };

        // Les neuf façons de croiser deux arêtes.
        found = max(onA, onB) + FACE;
        foundAt = -1;
        edge(0, r00, t2 * r10 - t1 * r20, ha.y * a20 + ha.z * a10 + hb.y * a02 + hb.z * a01);
        edge(1, r01, t2 * r11 - t1 * r21, ha.y * a21 + ha.z * a11 + hb.x * a02 + hb.z * a00);
        edge(2, r02, t2 * r12 - t1 * r22, ha.y * a22 + ha.z * a12 + hb.x * a01 + hb.y * a00);
        edge(3, r10, t0 * r20 - t2 * r00, ha.x * a20 + ha.z * a00 + hb.y * a12 + hb.z * a11);
        edge(4, r11, t0 * r21 - t2 * r01, ha.x * a21 + ha.z * a01 + hb.x * a12 + hb.z * a10);
        edge(5, r12, t0 * r22 - t2 * r02, ha.x * a22 + ha.z * a02 + hb.x * a11 + hb.y * a10);
        edge(6, r20, t1 * r00 - t0 * r10, ha.x * a10 + ha.y * a00 + hb.y * a22 + hb.z * a21);
        edge(7, r21, t1 * r01 - t0 * r11, ha.x * a11 + ha.y * a01 + hb.x * a22 + hb.z * a20);
        edge(8, r22, t1 * r02 - t0 * r12, ha.x * a12 + ha.y * a02 + hb.x * a21 + hb.y * a20);
        if (found > margin && foundAt >= 0) { return; }
        if (foundAt >= 0) {
            let i = foundAt / 3;
            let j = foundAt % 3;
            let n = a.sides[2 * i].cross(b.sides[2 * j]).unit();
            // Le moule d'une boîte range ses arêtes par direction, dans l'ordre où ses faces les donnent.
            crossed(a, b, lineOf(a, i), lineOf(b, j), if (n.dot(t) > 0) n else n.times(-1), found, bag);
            return;
        }
        if (onB > onA + SAME) { clip(b, a, faceB, margin, bag); bag.way = bag.way.times(-1); } else { clip(a, b, faceA, margin, bag); }
    }

    // `r` : ce que ces deux arêtes ont de parallèle ; `far` : l'écart des deux milieux ; `reach` : ce que les deux boîtes en couvrent.
    private method edge(rank: int, r: double, far: double, reach: double) {
        let l = 1 - r * r;
        if (l < 4e-4) { return; }
        let gap = (abs(far) - reach) / sqrt(l);
        if (gap > found) { found = gap; foundAt = rank; }
    }

    // Le rang, dans son moule, des arêtes qui suivent cet axe d'une boîte.
    private method(int) lineOf(b: Piece, axis: int) {
        let bit = if (axis == 0) 1 else if (axis == 1) 2 else 4;
        for (let i, e in b.mould.edges) { if ((e[0] ^ e[1]) == bit) { return i; } }
        return 0;
    }

    // Deux arêtes se croisent : un seul point.
    private method crossed(a: Piece, b: Piece, lineA: int, lineB: int, way: Vec3, gap: double, bag: Bag) {
        let e = outermost(a.points, a.mould.edges[lineA], way);
        let f = outermost(b.points, b.mould.edges[lineB], way.times(-1));
        let ea = a.mould.edges[lineA];
        let eb = b.mould.edges[lineB];
        let p = a.points[ea[e]]; let q = a.points[ea[e + 1]];
        let r = b.points[eb[f]]; let s = b.points[eb[f + 1]];
        let t = nearestLines(p, q, r, s);
        bag.way = way;
        bag.add(p.mix(q, t.x).plus(r.mix(s, t.y)).times(0.5), gap, 1000000 + ((lineA * 64 + e) * 4096) + lineB * 64 + f);
    }
    private method(int) outermost(points: Vec3[], edges: int[], way: Vec3) {
        var best = 0;
        var far = -1e300;
        for (let i in 0..<edges.length by 2) { let d = points[edges[i]].plus(points[edges[i + 1]]).dot(way); if (d > far) { far = d; best = i; } }
        return best;
    }

    // Sur cette face du premier, et pas autrement.
    method onFace(r: Piece, face: int, o: Piece, margin: double, bag: Bag) {
        bag.clear();
        if (o.hull != null) { clip(r, o, face, margin, bag); bag.thin(); return; }
        bag.isRound = true;
        let n = r.sides[face];
        let level = r.points[r.mould.faces[face][0]].dot(n);
        bag.way = n;
        for (let i, p in o.points) {
            let gap = p.dot(n) - level - o.radius;
            if (gap <= margin && isOver(r, face, p)) { bag.add(p.minus(n.times(o.radius + gap / 2)), gap, i); }
        }
    }
    private method(bool) isOver(r: Piece, face: int, p: Vec3) {
        let around = r.mould.faces[face];
        for (let i in 0..<around.length) {
            let a = r.points[around[i]];
            if (p.minus(a).dot(r.points[around[(i + 1) % around.length]].minus(a).cross(r.sides[face])) > 0) { return false; }
        }
        return true;
    }

    // Une face de `r` contre `o` : on découpe la face d'en face à ses bords.
    private method clip(r: Piece, o: Piece, face: int, margin: double, bag: Bag) {
        let n = r.sides[face];
        let other = o.facing(n);
        shape.clear();
        names.clear();
        // Ce qui est rond ne touche que par l'arête qu'il présente.
        if (other < 0) { let l = o.edge(n.times(-1)) ?? return; shape.push(l.a); shape.push(l.b); names.push(0); names.push(ROUND); }
        else { for (let i in o.mould.faces[other]) { shape.push(o.points[i]); names.push(i); } }
        let around = r.mould.faces[face];
        let count = around.length;
        for (let i in 0..<count) {
            let a = r.points[around[i]];
            let out = r.points[around[(i + 1) % count]].minus(a).cross(n);
            let limit = a.dot(out);
            next.clear();
            nextNames.clear();
            var p = shape.last();
            var s = p.dot(out) - limit;
            var name = names.last();
            for (let k, q in shape) {
                let t = q.dot(out) - limit;
                if (s * t < 0) { next.push(p.mix(q, s / (s - t))); nextNames.push(100 + (i * 100 + name % 100) * 100 + names[k] % 100); }
                if (t <= 0) { next.push(q); nextNames.push(names[k]); }
                p = q; s = t; name = names[k];
            }
            let old = shape; shape = next; next = old;
            let oldNames = names; names = nextNames; nextNames = oldNames;
            if (shape.length == 0) { return; }
        }
        bag.way = n;
        let level = r.points[around[0]].dot(n);
        for (let k, p in shape) {
            let gap = p.dot(n) - level;
            if (gap <= margin && !(k > 0 && isSamePlace(p, shape[k - 1]))) { bag.add(p.minus(n.times(gap / 2)), gap, names[k]); }
        }
    }
}
