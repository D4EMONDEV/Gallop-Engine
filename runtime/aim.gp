// Viser : quel objet est sous la souris, ou devant quelqu'un.
import asset.files;
import maths.space;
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
            isRound = s.form == Form.Ball;
        } else if (seen is Figure(f)) {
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
