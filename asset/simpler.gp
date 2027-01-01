// Le même modèle, avec bien moins de triangles : pour le dessiner tout petit.
import asset.model;
import asset.shapes;
import maths.space;

private let ENOUGH = 60;                    // une partie de moins de triangles reste comme elle est

// Les triangles qui restent, avec les mêmes coins : les parties se suivent.
class Simpler {
    let faces: int[] = [];
    let firsts: int[] = [];                 // pour chaque partie, son premier coin dans `faces`,
    let counts: int[] = [];                 // et combien elle en a ; 0 : elle n'a rien à y gagner
}

// Le modèle est coupé en `cells` tranches, dans chaque sens. Tous les coins d'un même petit cube qui regardent du même côté n'en font plus qu'un : celui qui est
// le plus près de leur milieu.
method(Simpler) simpler(m: ModelData, cells: int) {
    let found = Simpler { };
    let size = max(m.reach, 1e-9) * 2 / cells;
    for (let p in m.parts) {
        found.firsts.push(found.faces.length);
        if (p.count / 3 < ENOUGH) { found.counts.push(0); continue; }
        let cubes: int[int] = [];           // le numéro de chaque cube où il y a un coin
        let homes: int[int] = [];           // et celui du cube de chaque coin
        let sums: Vec3[] = [];
        let counts: int[] = [];
        for (let i in p.first..<p.first + p.count) {
            let c = m.faces[i];
            if (homes[c] != null) { continue; }
            let key = keyOf(m, c, size, cells);
            let home = cubes[key] ?? sums.length;
            if (home == sums.length) { cubes[key] = home; sums.push(Vec3 { }); counts.push(0); }
            homes[c] = home;
            sums[home] = sums[home].plus(placeOf(m, c));
            counts[home]++;
        }
        let best = [-1; sums.length];
        let gaps = [1e300; sums.length];
        for (let c, home in homes) {
            let d = placeOf(m, c).minus(sums[home].times(1.0 / counts[home]));
            let gap = d.dot(d);
            if (gap < gaps[home] || gap == gaps[home] && c < best[home]) { gaps[home] = gap; best[home] = c; }
        }
        let first = found.faces.length;
        for (let i in p.first..<p.first + p.count by 3) {
            let a = best[homes[m.faces[i]]!];
            let b = best[homes[m.faces[i + 1]]!];
            let c = best[homes[m.faces[i + 2]]!];
            if (a != b && b != c && a != c) { found.faces.pushAll([a, b, c]); }
        }
        let count = found.faces.length - first;
        // Trop peu de gagné, ou plus rien à voir : autant garder les vrais triangles.
        if (count == 0 || count * 3 > p.count * 2) {
            while (found.faces.length > first) { found.faces.pop(); }
            found.counts.push(0);
        } else { found.counts.push(count); }
    }
    return found;
}

private method(Vec3) placeOf(m: ModelData, corner: int) { let k = corner * 8; return vec(double(m.corners[k]), double(m.corners[k + 1]), double(m.corners[k + 2])); }

// Le petit cube où est ce coin, et de quel côté il regarde : sans cela, l'arête d'une boîte deviendrait ronde.
private method(int) keyOf(m: ModelData, corner: int, size: double, cells: int) {
    let k = corner * 8;
    var key = 0;
    for (let i in 0..2) { key = key * (cells + 1) + max(0, min(cells, floor((double(m.corners[k + i]) + m.reach) / size))); }
    let side = vec(double(m.corners[k + 3]), double(m.corners[k + 4]), double(m.corners[k + 5]));
    let a = vec(abs(side.x), abs(side.y), abs(side.z));
    let way = if (a.x >= a.y && a.x >= a.z) (if (side.x > 0) 0 else 1) else if (a.y >= a.z) (if (side.y > 0) 2 else 3) else if (side.z > 0) 4 else 5;
    return key * 6 + way;
}

test "une boule garde sa forme avec bien moins de triangles" {
    let m = ballModel();
    let s = simpler(m, 8);
    check(s.counts.length == 1 && s.counts[0] > 300 && s.counts[0] * 3 < m.faces.length);
    let less = simpler(m, 4);
    check(less.counts[0] > 100 && less.counts[0] * 3 < s.counts[0]);
    check(s.faces.length == s.counts[0]);
    // Ses coins sont toujours sur la boule, de tous les côtés.
    var low = vec(9, 9, 9);
    var high = vec(-9, -9, -9);
    for (let c in s.faces) {
        let p = placeOf(m, c);
        check(abs(p.length() - 0.5) < 1e-6);
        low = vec(min(low.x, p.x), min(low.y, p.y), min(low.z, p.z));
        high = vec(max(high.x, p.x), max(high.y, p.y), max(high.z, p.z));
    }
    for (let i in 0..2) { check(low.at(i) < -0.47 && high.at(i) > 0.47); }
}

test "un modèle déjà simple reste comme il est" {
    let s = simpler(cubeModel(), 8);
    check(s.counts == [0] && s.faces.length == 0);
}
