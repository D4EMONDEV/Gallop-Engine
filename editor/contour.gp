// Les traits du contour de ce qui se touche : un solide, un corps, une zone, un marcheur, une roue.
import asset.files;
import maths.space;
import physics;
import physics.wheel;
import scene;
import vehicle;

// Donne chacun de ses traits à `line`, dans le monde. Rien pour un décor de triangles immobile : son contour est ce que l'on voit déjà.
method contourOf(p: Touchable, files: Files, line: (Vec3, Vec3) => void) {
    let e = p.entity();
    if (p is CharacterController(w)) {
        let radius = min(w.body.x, w.body.z) / 2;
        pill(e.worldPosition(), vec(radius, 0, 0), vec(0, max(w.body.y / 2, radius), 0), vec(0, 0, radius), radius, line);
        return;
    }
    if (p is Skin(s)) {
        var form = s.shape;
        var middle = s.center;
        var size = s.size;
        if (form == ColliderShape.Same) {
            form = ColliderShape.Box;
            if (let shape = e.get<Shape>()) {
                match (shape.form) {
                    Sphere => form = ColliderShape.Sphere;
                    Cylinder => form = ColliderShape.Cylinder;
                    Cone => form = ColliderShape.Cone;
                    Plane => size.y = 0;
                    else => { }
                }
            } else if (let f = e.get<Model>()) {
                if (p is Collider && !(p is RigidBody)) { return; }
                let m = files.model(f.file) ?? return;
                middle = middle.plus(vec(0, m.height / 2, 0).scaled(size));
                size = size.scaled(vec(m.width, m.height, m.depth));
            }
        }
        let pose = e.pose();
        let at = pose.point(middle);
        let x = pose.right.times(size.x / 2);
        let y = pose.up.times(size.y / 2);
        let z = pose.back.times(size.z / 2);
        match (form) {
            Sphere => { loop(at, x, y, line); loop(at, y, z, line); loop(at, x, z, line); }
            Cylinder => {
                loop(at.plus(y), x, z, line);
                loop(at.minus(y), x, z, line);
                for (let v in [x, z, x.times(-1), z.times(-1)]) { line(at.plus(v).plus(y), at.plus(v).minus(y)); }
            }
            Cone => {
                loop(at.minus(y), x, z, line);
                for (let v in [x, z, x.times(-1), z.times(-1)]) { line(at.plus(v).minus(y), at.plus(y)); }
            }
            Capsule => { pill(at, x, y, z, min(x.length(), z.length()), line); }
            else => {
                let corner = (i: int) => at.plus(x.times(if ((i & 1) == 0) -1 else 1)).plus(y.times(if ((i & 2) == 0) -1 else 1)).plus(z.times(if ((i & 4) == 0) -1 else 1));
                for (let i in 0..7) { for (let bit in [1, 2, 4]) { if ((i & bit) == 0) { line(corner(i), corner(i | bit)); } } }
            }
        }
    }
}

// D'une roue : son tour, et de combien elle peut monter et descendre.
method contourOf(w: WheelCollider, files: Files, line: (Vec3, Vec3) => void) {
    var car = w.entity();
    while (car.get<RigidBody>() == null) { car = car.parent() ?? break; }
    let pose = car.pose();
    let up = pose.up.unit();
    let ahead = pose.back.unit().times(-1);
    let across = pose.right.unit().times(0.06);
    let at = w.entity().worldPosition();
    let r = radiusOf(w, up, files);
    loop(at, ahead.times(r), up.times(r), line);
    let top = at.plus(up.times(w.suspensionDistance));
    let low = at.minus(up.times(min(w.suspensionDistance, w.sag())));
    line(low, top);
    for (let p in [low, top]) { line(p.minus(across), p.plus(across)); line(p.minus(ahead.times(0.06)), p.plus(ahead.times(0.06))); }
}

private let TURNS = 24;

private method loop(middle: Vec3, a: Vec3, b: Vec3, line: (Vec3, Vec3) => void) { arc(middle, a, b, TURNS, line); }

// Le début d'un rond, dont `a` et `b` sont deux rayons : tant de vingt-quatrièmes.
private method arc(middle: Vec3, a: Vec3, b: Vec3, count: int, line: (Vec3, Vec3) => void) {
    let at = (i: int) => middle.plus(a.times(cos(i * 2 * PI / TURNS))).plus(b.times(sin(i * 2 * PI / TURNS)));
    for (let i in 0..<count) { line(at(i), at(i + 1)); }
}

private method pill(at: Vec3, x: Vec3, y: Vec3, z: Vec3, radius: double, line: (Vec3, Vec3) => void) {
    let up = y.unit();
    let r = x.unit().times(radius);
    let s = z.unit().times(radius);
    let half = up.times(max(0, y.length() - radius));
    for (let k in [1.0, -1.0]) {
        let end = at.plus(half.times(k));
        loop(end, r, s, line);
        arc(end, r, up.times(radius * k), TURNS / 2, line);
        arc(end, s, up.times(radius * k), TURNS / 2, line);
    }
    for (let v in [r, s, r.times(-1), s.times(-1)]) { line(at.plus(v).plus(half), at.plus(v).minus(half)); }
}
