// Les images que voient le soleil et les lampes, pour savoir ce qu'ils n'éclairent pas. Le soleil en a plusieurs : une très précise pour ce qui est tout près
// de nous, et d'autres de plus en plus larges.
import core;
import maths.space;
import render.sight;

let SUN_SIDE = 2048;                        // la taille habituelle de chaque image du soleil, en pixels ; celles d'une lampe sont quatre fois plus petites
let SUN_PARTS = 4;
let LAMP_TILES = 64;

private let FARTHEST = 160;                 // les ombres du soleil ne vont pas plus loin de nous
private let SMALL = 10;                     // une scène plus petite tient dans une seule image
private let LAMP_START = 0.03;              // une lampe ne voit pas ce qui la touche, à cette distance ou à un centième de ce qu'elle éclaire

// --- Le soleil ---

// Une des images du soleil : un carré de côté 2 × reach, dont le milieu est en (x, y) vu du soleil.
struct SunPart { x: double; y: double; reach: double; pixels: int; }

class SunView {
    let side: Vec3;                         // vus du soleil : vers la droite, vers le haut,
    let over: Vec3;
    let sun: Vec3;                          // et vers lui
    let parts: SunPart[] = [];
    var middle: double = 0;                 // le milieu de la scène, et ce qu'elle mesure, vers le soleil
    var depth: double = 1;

    // Quatre lignes : ce point du monde, en mètres vu du soleil, et de 0 à 1 du plus près au plus loin de lui.
    method(double[]) lines() {
        return [side.x, side.y, side.z, 0, over.x, over.y, over.z, 0, -sun.x / depth, -sun.y / depth, -sun.z / depth, 0.5 + middle / depth, 0, 0, 0, 1];
    }

    // De même, mais de -1 à 1 dans l'image de cette part.
    method(double[]) lines(p: SunPart) {
        let k = 1 / p.reach;
        return [side.x * k, side.y * k, side.z * k, -p.x * k, over.x * k, over.y * k, over.z * k, -p.y * k,
            -sun.x / depth, -sun.y / depth, -sun.z / depth, 0.5 + middle / depth, 0, 0, 0, 1];
    }

    // Ce qui peut y faire de l'ombre. Rien n'est trop haut pour cela.
    method(Sight) sight(p: SunPart) {
        let s = Sight { };
        s.walls.pushAll([Wall { way: side, gap: p.reach - p.x }, Wall { way: side.times(-1), gap: p.reach + p.x },
            Wall { way: over, gap: p.reach - p.y }, Wall { way: over.times(-1), gap: p.reach + p.y }]);
        return s;
    }
}

// La taille d'un pixel des ombres dans cette part.
method(double) stepOf(p: SunPart) { return p.reach * 2 / p.pixels; }

// Arrondi à un nombre qui change rarement : sinon, les ombres trembleraient quand la scène ou la caméra bouge un peu.
private method(double) steady(x: double) { return pow(2, ceil(log(max(x, 0.01)) / log(2) * 2) / 2.0); }

// Découpe ce que voit la caméra. La scène entière tient dans une boule, de ce milieu et de ce rayon. `pixels` : la taille de chaque image.
method(SunView) sunView(sun: Vec3, c: Viewpoint, width: double, height: double, center: Vec3, whole: double, pixels: int) {
    let side = sun.cross(if (abs(sun.y) > 0.99) vec(1, 0, 0) else vec(0, 1, 0)).unit(vec(1, 0, 0));
    let v = SunView { side: side, over: side.cross(sun), sun: sun };
    v.middle = sun.dot(center);
    v.depth = 2 * max(whole, 0.01);
    if (whole <= SMALL) {
        v.parts.push(placed(v, center, max(whole, 0.01), pixels));
        return v;
    }
    // D'où à où va ce qui compte : une caméra très haute ne voit rien tout près d'elle.
    let gap = center.minus(c.position).length();
    let start = if (gap - whole > 4) steady((gap - whole) / 2) else 0.0;
    let end = min(steady(gap + whole), start + FARTHEST);
    let high = halfOf(c);
    let slope = high * high * (1 + pow(width / height, 2));         // le carré de ce qui s'écarte du milieu à un mètre, dans les coins
    let front = c.front();
    var from = start;
    for (let i in 1..SUN_PARTS) {
        // Entre des parts toutes égales, trop larges de près, et d'autres qui doublent, trop fines de près.
        let even = start + (end - start) * i / SUN_PARTS;
        let first = max(start, 1);
        let to = 0.1 * even + 0.9 * first * pow(end / first, double(i) / SUN_PARTS);
        // La plus petite boule qui contient les huit coins de cette part.
        let middle = min((from + to) / 2 * (1 + slope), to);
        let reach = sqrt(max(pow(to - middle, 2) + to * to * slope, pow(middle - from, 2) + from * from * slope));
        v.parts.push(placed(v, c.position.plus(front.times(middle)), reach, pixels));
        from = to * 0.9;                    // elles se recouvrent un peu, pour passer de l'une à l'autre en douceur
    }
    return v;
}

// Par pas entiers, pour que le bord des ombres ne tremble pas quand la caméra bouge.
private method(SunPart) placed(v: SunView, p: Vec3, reach: double, pixels: int) {
    let wide = reach * 1.02;                // le bord n'est pas regardé
    let step = wide * 2 / pixels;
    return SunPart { x: round(v.side.dot(p) / step) * step, y: round(v.over.dot(p) / step) * step, reach: wide, pixels: pixels };
}

// --- Les lampes ---

// Ce que voit une lampe d'un côté : `front`, et de combien elle s'ouvre.
struct LampView {
    place: Vec3;
    front: Vec3;
    side: Vec3;
    over: Vec3;
    open: double;                           // la moitié de ce qu'elle voit à un mètre
    reach: double;

    // Quatre lignes : ce point du monde, dans son image.
    method(double[]) lines() {
        let start = max(LAMP_START, reach / 100);
        let a = reach / (reach - start);
        let k = 1 / open;
        return [side.x * k, side.y * k, side.z * k, -side.dot(place) * k, over.x * k, over.y * k, over.z * k, -over.dot(place) * k,
            front.x * a, front.y * a, front.z * a, -(front.dot(place) + start) * a, front.x, front.y, front.z, -front.dot(place)];
    }
    method(Sight) sight() { return sightFrom(place, front, side, over, open, open); }
}

// Un peu plus que demandé : les pixels du bord regardent leurs voisins.
private let MARGIN = 1.015;

// Une lampe qui éclaire tout autour voit six côtés, dans l'ordre de lamps.glsl ; un projecteur, un seul. `angle` : son ouverture, en degrés.
method(LampView[]) lampViews(place: Vec3, way: Vec3, angle: double, reach: double) {
    let far = max(reach, LAMP_START * 2);
    if (angle > 0) { return [looking(place, way.unit(vec(0, -1, 0)), tan(radians(angle / 2)) * MARGIN, far)]; }
    return [vec(1, 0, 0), vec(-1, 0, 0), vec(0, 1, 0), vec(0, -1, 0), vec(0, 0, 1), vec(0, 0, -1)].map(f => looking(place, f, MARGIN, far));
}
private method(LampView) looking(place: Vec3, front: Vec3, open: double, reach: double) {
    let side = front.cross(if (abs(front.y) > 0.99) vec(1, 0, 0) else vec(0, 1, 0)).unit();
    return LampView { place: place, front: front, side: side, over: side.cross(front), open: open, reach: reach };
}

// --- Essais ---

// Où ces lignes placent ce point.
private method(Vec3) through(l: double[], p: Vec3) {
    let at = (i: int) => l[i] * p.x + l[i + 1] * p.y + l[i + 2] * p.z + l[i + 3];
    return vec(at(0), at(4), at(8)).times(1 / at(12));
}
private method(bool) isInside(p: Vec3) { return abs(p.x) <= 1 && abs(p.y) <= 1 && p.z >= 0 && p.z <= 1; }

test "chaque point que l'on voit est dans une des images du soleil, et les plus proches dans la plus fine" {
    let c = Viewpoint { position: vec(3, 2, 8), yaw: 25, pitch: -12, fieldOfView: 65 };
    let v = sunView(vec(0.4, 0.8, 0.3).unit(), c, 1600, 900, vec(0, 0, 0), 150, SUN_SIDE);
    check(v.parts.length == SUN_PARTS);
    for (let i in 1..<v.parts.length) { check(v.parts[i].reach > v.parts[i - 1].reach * 1.3); }
    check(stepOf(v.parts[0]) < 0.01);
    seedRandom(4);
    for (let i in 0..<400) {
        let far = 0.1 + random() * 140;
        let p = c.position.plus(c.toward(random() * 1600, random() * 900, 1600, 900).times(far));
        let at = v.parts.map(x => isInside(through(v.lines(x), p)) || p.minus(vec(0, 0, 0)).length() > 150);
        check(at.contains(true) && (far > 2 || at[0]));
        // Et la même chose en deux temps, comme le fait le shader.
        let far4 = v.parts[3];
        let once = through(v.lines(), p);
        let twice = through(v.lines(far4), p);
        check(abs((once.x - far4.x) / far4.reach - twice.x) < 1e-9 && abs((once.y - far4.y) / far4.reach - twice.y) < 1e-9 && once.z == twice.z);
    }
}

test "les ombres ne tremblent pas quand la caméra avance un peu" {
    let see = (x: double) => sunView(vec(0, 1, 1).unit(), Viewpoint { position: vec(x, 2, 0) }, 100, 100, vec(0, 0, 0), 60, SUN_SIDE).parts[1];
    let a = see(0);
    let b = see(0.37);
    check(a.reach == b.reach);
    let steps = (b.x - a.x) / stepOf(a);
    check(steps != 0 && abs(steps - round(steps)) < 1e-6);
}

test "une petite scène tient dans une seule image, et une grande laisse de côté ce qui est loin" {
    let sun = vec(0, 1, 0);
    let small = sunView(sun, Viewpoint { position: vec(0, 0, 5) }, 100, 100, vec(1, 0, 0), 3, SUN_SIDE);
    check(small.parts.length == 1 && abs(small.parts[0].reach - 3.06) < 1e-9);
    let s = small.sight(small.parts[0]);
    check(s.sees(vec(1, 0, 0), 0) && s.sees(vec(1, 500, 0), 0) && !s.sees(vec(6, 0, 0), 1) && s.sees(vec(6, 0, 0), 3));
}

test "une lampe voit tout autour d'elle, et un projecteur devant lui" {
    let at = vec(1, 2, 3);
    let all = lampViews(at, Vec3 { }, 0, 10);
    check(all.length == 6);
    seedRandom(9);
    for (let i in 0..<200) {
        let way = vec(random() - 0.5, random() - 0.5, random() - 0.5).unit(vec(1, 0, 0));
        let p = at.plus(way.times(0.2 + random() * 9));
        let big = max(abs(way.x), max(abs(way.y), abs(way.z)));
        let face = if (abs(way.x) == big) (if (way.x > 0) 0 else 1) else if (abs(way.y) == big) (if (way.y > 0) 2 else 3) else if (way.z > 0) 4 else 5;
        check(isInside(through(all[face].lines(), p)) && all[face].sight().sees(p, 0));
        check(all.filter(v => v.sight().sees(p, 0)).length <= 3);
    }
    let spot = lampViews(at, vec(0, -1, 0), 60, 10);
    check(spot.length == 1 && isInside(through(spot[0].lines(), at.plus(vec(1.6, -3, 0)))) && !spot[0].sight().sees(at.plus(vec(4, -3, 0)), 0.5));
}
