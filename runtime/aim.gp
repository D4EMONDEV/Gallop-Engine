// Viser : quel objet est sous la souris, ou devant quelqu'un.
import asset.files;
import core;
import maths.space;
import particles;
import scene;

// À quelle distance ce rayon touche un objet ; null s'il passe à côté.
method(double?) hit(e: Entity, from: Vec3, way: Vec3, files: Files) {
    let pose = e.pose();
    var nearest: double? = null;
    for (let p in e.all()) {
        var low = vec(-0.5, -0.5, -0.5);
        var high = vec(0.5, 0.5, 0.5);
        var isRound = false;
        let seen = shown(p);
        if (seen is Shape(s)) {
            if (s.form == Form.Plane) { low.y = -0.01; high.y = 0.01; }
            isRound = s.form == Form.Sphere;
        } else if (seen is Model(f)) {
            let m = files.model(f.file) ?? continue;
            low = vec(-m.width / 2, 0, -m.depth / 2);
            high = vec(m.width / 2, m.height, m.depth / 2);
        } else { continue; }
        let at = pose.within(from) ?? continue;
        let d = pose.backward(way) ?? continue;
        let t = (if (isRound) toBall(at, d) else toBox(at, d, low, high)) ?? continue;
        if (nearest == null || t < nearest) { nearest = t; }
    }
    return nearest;
}

// La boîte qui contient un objet et tous ceux qu'il porte, le long des axes du monde.
struct Bounds {
    low: Vec3 = Vec3 { x: 1e30, y: 1e30, z: 1e30 };
    high: Vec3 = Vec3 { x: -1e30, y: -1e30, z: -1e30 };

    method(bool) isEmpty() { return low.x > high.x; }
    method(Vec3) middle() { return low.plus(high).times(0.5); }
    // Du milieu à un coin.
    method(double) radius() { return high.minus(low).length() / 2; }

    method add(pose: Pose, a: Vec3, b: Vec3) {
        for (let i in 0..7) {
            let p = pose.point(vec(if ((i & 1) == 0) a.x else b.x, if ((i & 2) == 0) a.y else b.y, if ((i & 4) == 0) a.z else b.z));
            low = low.low(p);
            high = high.high(p);
        }
    }
    // `isAll` compte aussi ceux qu'il porte.
    method add(e: Entity, files: Files, isAll: bool) {
        for (let p in e.all()) {
            let seen = shown(p);
            if (seen is Shape(s)) { let h = if (s.form == Form.Plane) 0.0 else 0.5; add(e.pose(), vec(-0.5, -h, -0.5), vec(0.5, h, 0.5)); }
            else if (seen is Model(f)) { let m = files.model(f.file) ?? continue; add(e.pose(), vec(-m.width / 2, 0, -m.depth / 2), vec(m.width / 2, m.height, m.depth / 2)); }
        }
        if (isAll) { for (let c in e.children()) { add(c, files, true); } }
    }
}

// Le bas de cet objet dans le monde, avec ceux qu'il porte : de quoi le poser sur le sol.
method(double) bottomOf(e: Entity, files: Files) {
    var b = Bounds { };
    b.add(e, files, true);
    return if (b.isEmpty()) e.worldPosition().y else b.low.y;
}

// D'où regarder ce monde pour le voir en entier.
method(Viewpoint) wholeView(world: World, files: Files, angle: double) {
    var b = Bounds { };
    for (let e in world.tops()) { b.add(e, files, true); }
    // Un feu, une explosion : rien de solide, mais de quoi voir.
    if (b.isEmpty()) {
        for (let p in world.group<ParticleSystem>()) {
            let isSpread = p.spread > 60;
            let half = p.reach() * (if (isSpread) 0.4 else 0.25);
            let side = vec(half, half, half);
            let from = p.entity().worldPosition().plus(if (isSpread) vec(0, 0, 0) else p.entity().pose().way(vec(0, 1, 0)).unit().times(half * 1.5));
            b.add(posed(from, Vec3 { }, vec(1, 1, 1)), side.times(-1), side);
        }
    }
    let c = Viewpoint { yaw: 35, pitch: -22, fieldOfView: angle };
    let far = (if (b.isEmpty()) 1 else max(0.05, b.radius())) / sin(radians(angle) / 2) * 1.05;
    return c with { position: (if (b.isEmpty()) vec(0, 0, 0) else b.middle()).minus(c.front().times(far)) };
}

private method(double?) toBall(at: Vec3, way: Vec3) {
    let a = way.dot(way);
    let b = at.dot(way);
    let c = at.dot(at) - 0.25;
    let d = b * b - a * c;
    if (d < 0) { return null; }
    let t = (-b - sqrt(d)) / a;
    return if (t > 0) t else null;
}

private method(double?) toBox(at: Vec3, way: Vec3, low: Vec3, high: Vec3) {
    var first = -1e30;
    var last = 1e30;
    for (let i in 0..2) {
        if (abs(way.at(i)) < 1e-12) { if (at.at(i) < low.at(i) || at.at(i) > high.at(i)) { return null; } continue; }
        let a = (low.at(i) - at.at(i)) / way.at(i);
        let b = (high.at(i) - at.at(i)) / way.at(i);
        first = max(first, min(a, b));
        last = min(last, max(a, b));
    }
    return if (first > last || last < 0 || first < 0) null else first;
}
