// Bâtit le stade : « gallop run batir.gp », dans ce dossier, refait les fichiers de modeles/ à partir des mesures ci-dessous.
//
// Vu de dessus, c'est un rectangle aux coins ronds ; le long de ce tour, le sol remonte en courbe jusqu'au mur, et le mur se courbe jusqu'au plafond.
// Une voiture ne rencontre ainsi aucune arête, sauf à l'entrée des buts.
import engine;

let WIDE = 45.0;                            // du milieu au mur, sur les côtés, en mètres
let LONG = 60.0;                            // et du milieu au mur des buts
let HIGH = 20.0;                            // le plafond
let CORNER = 16.0;                          // le rayon des quatre coins, vus de dessus
let CURVE = 6.0;                            // le rayon de la courbe entre le sol et le mur,
let TOP = 5.0;                              // et entre le mur et le plafond
let GOAL_WIDE = 10.0;                       // du milieu d'un but à son poteau
let GOAL_HIGH = 7.0;
let GOAL_DEEP = 8.0;
private let BEND = 2.5;                     // la courbe au fond d'un but, en bas et en haut,
private let NOOK = 3.5;                     // et le rayon de ses deux coins, vus de dessus

private let CUTS = 20;                      // en combien de facettes se fait un quart de tour : plus il y en a, plus on y roule doucement
private let PI_2 = PI / 2;

// --- Un fichier .glb ---

// Une matière : sa couleur, telle qu'on la voit, et ce que la lumière y fait.
struct Matter {
    name: string;
    color: Color;
    rough: double = 0.6;
    metallic: double = 0;
    glow: double = 0;                       // la lumière qu'elle donne elle-même
}

// Des triangles d'une même matière.
class Surface {
    let matter: Matter;
    let points: Vec3[] = [];
    let sides: Vec3[] = [];                 // vers où regarde chaque point
    let faces: int[] = [];

    method(int) point(p: Vec3, side: Vec3) { points.push(p); sides.push(side); return points.length - 1; }

    // Quatre coins, dans l'ordre où on les voit tourner vers la gauche.
    method four(a: int, b: int, c: int, d: int) { faces.pushAll([a, b, c, a, c, d]); }

    // Un morceau plat, entre quatre points.
    method flat(a: Vec3, b: Vec3, c: Vec3, d: Vec3) {
        let side = c.minus(a).cross(d.minus(b)).unit();
        four(point(a, side), point(b, side), point(c, side), point(d, side));
    }

    // Une boîte bien droite.
    method box(low: Vec3, high: Vec3) {
        let at = (i: int) => vec(if (i & 1 == 0) low.x else high.x, if (i & 2 == 0) low.y else high.y, if (i & 4 == 0) low.z else high.z);
        for (let f in [[0, 4, 6, 2], [1, 3, 7, 5], [0, 1, 5, 4], [2, 6, 7, 3], [0, 2, 3, 1], [4, 5, 7, 6]]) { flat(at(f[0]), at(f[1]), at(f[2]), at(f[3])); }
    }
}

private method four(to: int[], n: int) { for (let k in 0..3) { to.push(n >> 8 * k & 255); } }

// Un nombre à virgule sur quatre octets, comme les veut ce format.
private method real(to: int[], x: double) {
    var left = abs(x);
    if (left < 1e-30) { four(to, 0); return; }
    var power = 0;
    while (left >= 2) { left /= 2; power++; }
    while (left < 1) { left *= 2; power--; }
    var part = round((left - 1) * 8388608);
    if (part == 8388608) { part = 0; power++; }
    four(to, (if (x < 0) 1 << 31 else 0) | power + 127 << 23 | part);
}

method(int[]) glb(all: Surface[]) {
    let bytes: int[] = [];
    let views: string[] = [];
    let reads: string[] = [];
    let shapes: string[] = [];
    let matters: string[] = [];
    let view = (from: int) => { views.push("{\"buffer\":0,\"byteOffset\":${from},\"byteLength\":${bytes.length - from}}"); return views.length - 1; };
    for (let s in all) {
        var from = bytes.length;
        var low = s.points[0];
        var high = low;
        for (let p in s.points) { real(bytes, p.x); real(bytes, p.y); real(bytes, p.z); low = low.low(p); high = high.high(p); }
        reads.push("{\"bufferView\":${view(from)},\"componentType\":5126,\"count\":${s.points.length},\"type\":\"VEC3\",\"min\":[${low.x},${low.y},${low.z}],\"max\":[${high.x},${high.y},${high.z}]}");
        from = bytes.length;
        for (let p in s.sides) { real(bytes, p.x); real(bytes, p.y); real(bytes, p.z); }
        reads.push("{\"bufferView\":${view(from)},\"componentType\":5126,\"count\":${s.sides.length},\"type\":\"VEC3\"}");
        from = bytes.length;
        for (let i in s.faces) { four(bytes, i); }
        reads.push("{\"bufferView\":${view(from)},\"componentType\":5125,\"count\":${s.faces.length},\"type\":\"SCALAR\"}");
        let n = reads.length;
        shapes.push("{\"attributes\":{\"POSITION\":${n - 3},\"NORMAL\":${n - 2}},\"indices\":${n - 1},\"material\":${matters.length}}");
        let m = s.matter;
        let light = (c: int) => round(pow(c / 255.0, 2.2) * 100000) / 100000.0;
        let c = [light(m.color.red()), light(m.color.green()), light(m.color.blue())];
        var text = "{\"name\":\"${m.name}\",\"pbrMetallicRoughness\":{\"baseColorFactor\":[${c[0]},${c[1]},${c[2]},${m.color.alpha() / 255.0}],\"metallicFactor\":${m.metallic},\"roughnessFactor\":${m.rough}}";
        if (m.color.alpha() < 255) { text += ",\"alphaMode\":\"BLEND\""; }
        if (m.glow > 0) { text += ",\"emissiveFactor\":[${c[0]},${c[1]},${c[2]}],\"extensions\":{\"KHR_materials_emissive_strength\":{\"emissiveStrength\":${m.glow}}}"; }
        matters.push(text + "}");
    }
    let json = ("{\"asset\":{\"version\":\"2.0\"},\"scene\":0,\"scenes\":[{\"nodes\":[0]}],\"nodes\":[{\"mesh\":0}],\"meshes\":[{\"primitives\":[${shapes.join(",")}]}],"
        + "\"materials\":[${matters.join(",")}],\"accessors\":[${reads.join(",")}],\"bufferViews\":[${views.join(",")}],\"buffers\":[{\"byteLength\":${bytes.length}}]}").toBytes();
    while (json.length % 4 != 0) { json.push(32); }
    let file = "glTF".toBytes();
    four(file, 2);
    four(file, 28 + json.length + bytes.length);
    four(file, json.length);
    file.pushAll("JSON".toBytes());
    file.pushAll(json);
    four(file, bytes.length);
    file.pushAll("BIN".toBytes());
    file.push(0);
    file.pushAll(bytes);
    return file;
}

// --- Le tour du stade ---

// Un point du tour, au pied du mur, et vers où regarde le mur : vers l'intérieur.
struct Step { place: Vec3; way: Vec3; }

// Le tour, en partant du milieu du mur de droite, vers la gauche vu de dessus. Il passe par les poteaux, et par le milieu du terrain, où la couleur change.
method(Step[]) around() {
    let all: Step[] = [];
    let w = WIDE - CORNER;
    let l = LONG - CORNER;
    let line = (from: Vec3, to: Vec3, cuts: int, way: Vec3) => { for (let i in 0..<cuts) { all.push(Step { place: from.mix(to, double(i) / cuts), way: way }); } };
    let turn = (x: double, z: double, from: double) => {
        for (let i in 0..<CUTS) { let a = from + PI_2 * i / CUTS; all.push(Step { place: vec(x + cos(a) * CORNER, 0, z - sin(a) * CORNER), way: vec(-cos(a), 0, sin(a)) }); }
    };
    line(vec(WIDE, 0, 0), vec(WIDE, 0, -l), 6, vec(-1, 0, 0));
    turn(w, -l, 0);
    line(vec(w, 0, -LONG), vec(GOAL_WIDE, 0, -LONG), 3, vec(0, 0, 1));
    line(vec(GOAL_WIDE, 0, -LONG), vec(-GOAL_WIDE, 0, -LONG), 4, vec(0, 0, 1));
    line(vec(-GOAL_WIDE, 0, -LONG), vec(-w, 0, -LONG), 3, vec(0, 0, 1));
    turn(-w, -l, PI_2);
    line(vec(-WIDE, 0, -l), vec(-WIDE, 0, 0), 6, vec(1, 0, 0));
    line(vec(-WIDE, 0, 0), vec(-WIDE, 0, l), 6, vec(1, 0, 0));
    turn(-w, l, PI);
    line(vec(-w, 0, LONG), vec(-GOAL_WIDE, 0, LONG), 3, vec(0, 0, -1));
    line(vec(-GOAL_WIDE, 0, LONG), vec(GOAL_WIDE, 0, LONG), 4, vec(0, 0, -1));
    line(vec(GOAL_WIDE, 0, LONG), vec(w, 0, LONG), 3, vec(0, 0, -1));
    turn(w, l, 3 * PI_2);
    line(vec(WIDE, 0, l), vec(WIDE, 0, 0), 6, vec(-1, 0, 0));
    return all;
}

// Le mur vu de côté, de bas en haut : à quelle distance de son pied, à quelle hauteur, et vers où il regarde.
struct Level { inside: double; high: double; away: double; up: double; }
method(Level[]) levels() {
    let all: Level[] = [];
    for (let i in 0..CUTS) { let a = PI_2 * i / CUTS; all.push(Level { inside: CURVE - sin(a) * CURVE, high: CURVE - cos(a) * CURVE, away: sin(a), up: cos(a) }); }
    for (let h in [GOAL_HIGH, (GOAL_HIGH + HIGH - TOP) / 2]) { all.push(Level { inside: 0, high: h, away: 1, up: 0 }); }
    for (let i in 0..CUTS) { let a = PI_2 * i / CUTS; all.push(Level { inside: TOP - cos(a) * TOP, high: HIGH - TOP + sin(a) * TOP, away: cos(a), up: -sin(a) }); }
    return all;
}

method(Vec3) onWall(s: Step, l: Level) { return s.place.plus(s.way.times(l.inside)).plus(vec(0, l.high, 0)); }
method(Vec3) sideOf(s: Step, l: Level) { return s.way.times(l.away).plus(vec(0, l.up, 0)); }

// Ce bout du tour est-il devant un but ?
private method(bool) isGoal(a: Step, b: Step) { let m = a.place.mix(b.place, 0.5); return abs(m.x) < GOAL_WIDE && abs(m.z) > LONG - 0.01; }

// Les murs, entre ces deux rangées, dans la matière de chaque camp.
private method wall(blue: Surface, orange: Surface, from: int, to: int) {
    let tour = around();
    let rows = levels();
    for (let i, a in tour) {
        let b = tour[(i + 1) % tour.length];
        let s = if (a.place.z + b.place.z > 0) blue else orange;
        for (let k in from..<to) {
            let low = rows[k]; let high = rows[k + 1];
            if (isGoal(a, b) && high.high <= GOAL_HIGH + 0.001) { continue; }
            s.four(s.point(onWall(a, low), sideOf(a, low)), s.point(onWall(b, low), sideOf(b, low)), s.point(onWall(b, high), sideOf(b, high)), s.point(onWall(a, high), sideOf(a, high)));
        }
    }
}

// L'intérieur d'un but ; `end` : 1 pour le nôtre, -1 pour l'autre.
private method goal(s: Surface, end: double) {
    let z = (far: double) => end * (LONG + far);
    for (let x in [-GOAL_WIDE, GOAL_WIDE]) {
        // Vu de l'intérieur, chaque côté tourne dans l'autre sens à l'autre bout.
        let side = (a: Vec3, b: Vec3, c: Vec3, d: Vec3) => { if (x * end < 0) { s.flat(a, b, c, d); } else { s.flat(d, c, b, a); } };
        // Sous la courbe du mur, qui s'arrête au poteau.
        for (let i in 0..<CUTS) {
            let at = (k: int) => { let a = PI_2 * k / CUTS; return [sin(a) * CURVE - CURVE, CURVE - cos(a) * CURVE]; };
            let p = at(i); let q = at(i + 1);
            side(vec(x, 0, z(q[0])), vec(x, 0, z(p[0])), vec(x, p[1], z(p[0])), vec(x, q[1], z(q[0])));
        }
    }
    // Ses côtés et son fond, d'un poteau à l'autre. Droits à l'entrée, ils se courbent peu à peu en haut et en bas : une voiture y monte de partout.
    let tour: Step[] = [];
    let bends: double[] = [];
    let to = (x: double, far: double, way: Vec3, part: double) => { tour.push(Step { place: vec(end * x, 0, z(far)), way: way.times(end) }); bends.push(max(0.05, BEND * part)); };
    let cuts = CUTS / 2;
    let g = GOAL_WIDE;
    let straight = GOAL_DEEP - NOOK;
    let soft = (k: double) => k * k * (3 - 2 * k);
    for (let i in 0..<cuts) { let k = double(i) / cuts; to(-g, straight * k, vec(1, 0, 0), soft(k)); }
    for (let i in 0..cuts) { let a = PI_2 * i / cuts; to(-g + NOOK - cos(a) * NOOK, straight + sin(a) * NOOK, vec(cos(a), 0, -sin(a)), 1); }
    for (let i in 0..cuts) { let a = PI_2 * i / cuts; to(g - NOOK + sin(a) * NOOK, straight + cos(a) * NOOK, vec(-sin(a), 0, -cos(a)), 1); }
    for (let i in 1..cuts) { let k = 1 - double(i) / cuts; to(g, straight * k, vec(-1, 0, 0), soft(k)); }
    let rows = bends.map(r => {
        let all: Level[] = [];
        for (let i in 0..cuts) { let a = PI_2 * i / cuts; all.push(Level { inside: r - sin(a) * r, high: r - cos(a) * r, away: sin(a), up: cos(a) }); }
        for (let i in 0..cuts) { let a = PI_2 * i / cuts; all.push(Level { inside: r - cos(a) * r, high: GOAL_HIGH - r + sin(a) * r, away: cos(a), up: -sin(a) }); }
        return all;
    });
    let put = (i: int, k: int) => s.point(onWall(tour[i], rows[i][k]), sideOf(tour[i], rows[i][k]));
    for (let i in 0..<tour.length - 1) { for (let k in 0..<rows[i].length - 1) { s.four(put(i, k), put(i + 1, k), put(i + 1, k + 1), put(i, k + 1)); } }
    // Son plafond.
    let down = vec(0, -1, 0);
    let middle = s.point(vec(0, GOAL_HIGH, z(2)), down);
    let last = rows[0].length - 1;
    for (let i in 0..<tour.length) {
        let j = (i + 1) % tour.length;
        s.faces.pushAll([s.point(onWall(tour[j], rows[j][last]), down), s.point(onWall(tour[i], rows[i][last]), down), middle]);
    }
}

// --- Ce qui habille le stade, et que rien ne touche ---

// Une bande le long du mur, de cette rangée à celle-là, large d'autant, un peu devant lui.
private method rib(s: Surface, at: Step, width: double, from: int, to: int) {
    let rows = levels();
    let aside = vec(at.way.z, 0, -at.way.x).times(width);
    let put = (l: Level, k: int) => s.point(onWall(at, l).plus(aside.times(k - 0.5)).plus(sideOf(at, l).times(0.04)), sideOf(at, l));
    var a = put(rows[from], 0);
    var b = put(rows[from], 1);
    for (let i in from + 1..to) { let c = put(rows[i], 0); let d = put(rows[i], 1); s.four(a, b, d, c); a = c; b = d; }
}

// Un liseré à cette hauteur, tout autour, sauf devant les buts s'il passe trop bas.
private method band(blue: Surface, orange: Surface, high: double, tall: double) {
    let tour = around();
    for (let i, a in tour) {
        let b = tour[(i + 1) % tour.length];
        if (isGoal(a, b) && high < GOAL_HIGH) { continue; }
        let s = if (a.place.z + b.place.z > 0) blue else orange;
        let put = (p: Step, h: double) => s.point(p.place.plus(p.way.times(0.05)).plus(vec(0, h, 0)), p.way);
        s.four(put(a, high), put(b, high), put(b, high + tall), put(a, high + tall));
    }
}

// Un rectangle peint sur le sol.
private method paint(s: Surface, x: double, z: double, toX: double, toZ: double, high: double) {
    s.flat(vec(min(x, toX), high, max(z, toZ)), vec(max(x, toX), high, max(z, toZ)), vec(max(x, toX), high, min(z, toZ)), vec(min(x, toX), high, min(z, toZ)));
}

// Du milieu au bord du terrain, à cet endroit de sa longueur.
private method(double) reach(z: double) {
    let over = abs(z) - (LONG - CORNER);
    return WIDE - CORNER + (if (over <= 0) CORNER else sqrt(max(0, CORNER * CORNER - over * over)));
}

private method(Surface[]) ground() {
    let dark = Surface { matter: Matter { name: "Herbe", color: rgb(52, 104, 62), rough: 0.9 } };
    let clear = Surface { matter: Matter { name: "Herbe claire", color: rgb(62, 120, 72), rough: 0.9 } };
    let lines = Surface { matter: Matter { name: "Lignes", color: rgb(235, 240, 245), rough: 0.7 } };
    let pieces = 96;
    for (let i in 0..<pieces) {
        let z = LONG - 2 * LONG * i / pieces;
        let next = LONG - 2 * LONG * (i + 1) / pieces;
        (if (i / 8 % 2 == 0) dark else clear).flat(vec(-reach(z), 0, z), vec(reach(z), 0, z), vec(reach(next), 0, next), vec(-reach(next), 0, next));
    }
    for (let end in [-1.0, 1.0]) {
        paint(dark, -GOAL_WIDE, end * LONG, GOAL_WIDE, end * (LONG + GOAL_DEEP), 0);
        paint(lines, -GOAL_WIDE, end * (LONG - 0.15), GOAL_WIDE, end * (LONG + 0.15), 0.02);
        // La surface devant le but.
        let x = GOAL_WIDE + 7;
        let z = LONG - 16;
        paint(lines, -x, end * z, x, end * (z + 0.25), 0.02);
        for (let side in [-1.0, 1.0]) { paint(lines, side * x, end * z, side * (x + 0.25), end * (LONG - CURVE), 0.02); }
    }
    paint(lines, -WIDE + CURVE, -0.125, WIDE - CURVE, 0.125, 0.02);
    let round = 64;
    for (let i in 0..<round) {
        let at = (k: int, far: double) => vec(cos(2 * PI * k / round) * far, 0.02, -sin(2 * PI * k / round) * far);
        lines.flat(at(i, 9), at(i, 9.25), at(i + 1, 9.25), at(i + 1, 9));
        lines.flat(at(0, 0), at(i, 0.5), at(i + 1, 0.5), at(i + 1, 0.5));
    }
    return [dark, clear, lines];
}

// Le plafond : une vitre, et des poutres d'un mur à l'autre. C'est le plafond de la scène qui arrête le ballon.
private method(Surface[]) roof(beams: Surface) {
    let blue = Surface { matter: Matter { name: "Plafond bleu", color: rgb(110, 165, 255, 22), rough: 0.1 } };
    let orange = Surface { matter: Matter { name: "Plafond orange", color: rgb(255, 175, 115, 22), rough: 0.1 } };
    let far = LONG - TOP;
    let wide = (z: double) => { let over = max(0, abs(z) - (LONG - CORNER)); let r = CORNER - TOP; return WIDE - CORNER + sqrt(max(0, r * r - over * over)); };
    // Vu d'en bas.
    let sheet = (s: Surface, x: double, z: double, toX: double, toZ: double, h: double) => { s.flat(vec(x, h, z), vec(toX, h, z), vec(toX, h, toZ), vec(x, h, toZ)); };
    let pieces = 44;
    for (let i in 0..<pieces) {
        let z = -far + 2 * far * i / pieces;
        let next = -far + 2 * far * (i + 1) / pieces;
        (if (z + next > 0) blue else orange).flat(vec(-wide(z), HIGH, z), vec(wide(z), HIGH, z), vec(wide(next), HIGH, next), vec(-wide(next), HIGH, next));
    }
    for (let i in -3..3) { let z = (LONG - CORNER) / 3 * i; sheet(beams, -wide(z), z - 0.11, wide(z), z + 0.11, HIGH - 0.05); }
    for (let x in [-20.0, 0, 20]) { sheet(beams, x - 0.11, -far, x + 0.11, far, HIGH - 0.06); }
    return [blue, orange];
}

private method(Surface[]) frame(blue: Color, orange: Color) {
    let white = Surface { matter: Matter { name: "Montants", color: rgb(214, 222, 232), rough: 0.35, metallic: 0.6 } };
    let cold = Surface { matter: Matter { name: "Lumière bleue", color: blue, glow: 2.5 } };
    let warm = Surface { matter: Matter { name: "Lumière orange", color: orange, glow: 2.5 } };
    let last = levels().length - 1;
    for (let i, s in around()) { if (!(abs(s.place.x) < GOAL_WIDE + 0.1 && abs(s.place.z) > LONG - 0.01) && (i % 2 == 0 && abs(s.way.x * s.way.z) < 0.001 || i % 5 == 1)) { rib(white, s, 0.12, CUTS, last); } }
    band(cold, warm, CURVE, 0.18);
    band(cold, warm, HIGH - TOP, 0.18);
    // Le tour des buts : le long de la courbe, puis du poteau, puis de la barre.
    for (let end in [-1.0, 1.0]) {
        let s = if (end > 0) cold else warm;
        for (let x in [-1.0, 1.0]) { rib(s, Step { place: vec(x * (GOAL_WIDE + 0.25), 0, end * LONG), way: vec(0, 0, -end) }, 0.5, 0, CUTS + 1); }
        let z = end * (LONG - 0.05);
        let g = (GOAL_WIDE + 0.5) * end;
        s.flat(vec(g, GOAL_HIGH, z), vec(-g, GOAL_HIGH, z), vec(-g, GOAL_HIGH + 0.5, z), vec(g, GOAL_HIGH + 0.5, z));
    }
    return [white, cold, warm] + roof(white);
}

// Les gradins, dehors, et ceux qui regardent.
private method(Surface[]) stands() {
    let stone = Surface { matter: Matter { name: "Gradins", color: rgb(58, 66, 82), rough: 0.95 } };
    let crowd = [rgb(70, 130, 220), rgb(240, 140, 50), rgb(225, 228, 232), rgb(180, 50, 60), rgb(240, 200, 80), rgb(40, 46, 60)].map(c => Surface { matter: Matter { name: "Public", color: c, rough: 0.9 } });
    let tour = around();
    let far = (s: Step, d: double, h: double) => s.place.minus(s.way.times(d)).plus(vec(0, h, 0));
    var seed = 7;
    let luck = () => { seed = (seed * 1103515245 + 12345) % 2147483648; return double(seed) / 2147483648.0; };
    for (let k in 0..9) {
        let near = GOAL_DEEP + 4 + k * 2.0;
        let high = 1.0 + k * 1.3;
        for (let i, a in tour) {
            let b = tour[(i + 1) % tour.length];
            stone.flat(far(b, near, high - 1.3), far(a, near, high - 1.3), far(a, near, high), far(b, near, high));
            stone.flat(far(b, near, high), far(a, near, high), far(a, near + 2, high), far(b, near + 2, high));
            let wide = far(a, near + 1, 0).distance(far(b, near + 1, 0));
            for (let n in 0..<int(wide / 1.1)) {
                if (luck() < 0.25) { continue; }
                let p = far(a, near + 1, high).mix(far(b, near + 1, high), (n + luck()) * 1.1 / wide);
                let way = a.way.plus(b.way).unit();
                let aside = vec(-way.z, 0, way.x).times(0.28);
                let tall = vec(0, 0.9 + 0.35 * luck(), 0);
                crowd[int(luck() * 5.999)].flat(p.minus(aside), p.plus(aside), p.plus(aside).plus(tall), p.minus(aside).plus(tall));
            }
        }
    }
    return [stone] + crowd;
}

private method keep(name: string, all: Surface[]) {
    let file = "modeles/${name}.glb";
    let bytes = glb(all);
    if (!writeBytes(file, bytes)) { println("Impossible d'écrire ${file}"); return; }
    println("${file} : ${all.map(s => s.faces.length / 3).sum()} triangles, ${bytes.length / 1024} Ko");
}

method main() {
    let blue = rgb(60, 130, 255);
    let orange = rgb(255, 130, 40);
    let low = [Surface { matter: Matter { name: "Courbe bleue", color: rgb(38, 62, 108), rough: 0.45 } }, Surface { matter: Matter { name: "Courbe orange", color: rgb(116, 62, 34), rough: 0.45 } }];
    let glass = [Surface { matter: Matter { name: "Vitre bleue", color: rgb(110, 165, 255, 34), rough: 0.1 } }, Surface { matter: Matter { name: "Vitre orange", color: rgb(255, 175, 115, 34), rough: 0.1 } }];
    let nets = [Surface { matter: Matter { name: "But bleu", color: rgb(30, 60, 130), rough: 0.5 } }, Surface { matter: Matter { name: "But orange", color: rgb(140, 64, 24), rough: 0.5 } }];
    wall(low[0], low[1], 0, CUTS);
    wall(glass[0], glass[1], CUTS, levels().length - 1);
    goal(nets[0], 1);
    goal(nets[1], -1);
    keep("murs", low + nets + glass);
    keep("sol", ground());
    keep("montants", frame(blue, orange));
    keep("gradins", stands());
}
