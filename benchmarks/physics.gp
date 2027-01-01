// Ce que coûte la physique, sans rien dessiner.
//
//     gallop run benchmarks/physics.gp
import maths.space;
import physics;
import physics.rigid;
import platform.input;
import runtime.kinds;
import scene;
import vehicle;

method(World) ground() {
    let w = newWorld(Input { });
    let e = w.add("Sol", vec(0, -0.5, 0));
    e.scale = vec(200, 1, 200);
    e.add(Collider { });
    return w;
}
method(Entity) thing(w: World, form: Form, place: Vec3, size: Vec3) {
    let e = w.add("Objet", place);
    e.scale = size;
    e.add(Shape { form: form });
    e.add(RigidBody { });
    return e;
}

method measure(name: string, w: World, seconds: double) {
    let steps = round(seconds * 60);
    var worst = 0.0;
    var sum = 0.0;
    for (let i in 1..steps) {
        let t = clock();
        w.update(1.0 / 60);
        let d = (clock() - t) * 1000;
        sum += d;
        worst = max(worst, d);
    }
    let t = clock();
    for (let i in 1..20) { w.update(1.0 / 60); }
    println("${name.alignLeft(38)} ${string(round(sum / steps * 100) / 100.0).alignRight(7)} ms par pas, ${string(round(worst * 100) / 100.0).alignRight(7)} au pire, ${string(round((clock() - t) * 5000) / 100.0).alignRight(6)} à la fin");
}

// Autant d'objets jetés en tas, de tailles et de côtés pris au hasard.
method heap(n: int, forms: Form[], seconds: double) {
    seedRandom(1);
    let w = ground();
    let wide = pow(n / 1000.0, 1.0 / 3) * 4;
    for (let i in 0..<n) {
        let size = () => 0.3 + 0.5 * random();
        let k = size();
        let form = forms[i % forms.length];
        let e = thing(w, form, vec((random() * 2 - 1) * wide, 1 + i * 0.12 / wide, (random() * 2 - 1) * wide), if (form == Form.Box) vec(k, size(), size()) else vec(k, k, k));
        e.rotation = vec(random() * 360, random() * 360, random() * 360);
    }
    measure("${n} objets en tas", w, seconds);
    if (w.forces is Rigid(r)) {
        let steps = seconds * 60 + 20;
        println("    par pas : chercher les chocs ${short(r.searching / steps)} ms, les résoudre ${short(r.solving / steps)} ms ; à la fin, ${r.touches} contacts et ${r.things.filter(t => t.mass.isFree() && !t.mass.isAsleep).length} objets éveillés");
    }
}
// Autant de voitures qui accélèrent et tournent.
method race(n: int) {
    let w = ground();
    for (let i in 0..<n) {
        let e = w.add("Voiture", vec((i % 10) * 8 - 40, 0, i / 10 * 12 - 60));
        e.add(RigidBody { shape: ColliderShape.Box, size: vec(1.8, 0.5, 4), center: vec(0, 0.55, 0), mass: 1200, centerOfMass: vec(0, -0.2, 0) });
        e.add(VehicleController { usesInput: false, throttle: 1, steering: 0.3 });
        for (let z in [-1.3, 1.3]) { for (let x in [-0.8, 0.8]) { e.addChild("Roue", vec(x, 0.35, z)).add(WheelCollider { isSteering: z < 0 }); } }
    }
    measure(if (n == 1) "une voiture" else "${n} voitures", w, 5);
}
private method(double) short(seconds: double) { return round(seconds * 100000) / 100.0; }

// Sans rien : tout. Sinon une sorte, box, ball, tube, cone ou mix, combien, et combien de secondes.
method main(args: string[]) {
    let mix = [Form.Box, Form.Box, Form.Sphere, Form.Cylinder, Form.Cone].copy();
    if (args.length > 1) {
        let forms = match (args[0]) { "box" => [Form.Box].copy(); "ball" => [Form.Sphere].copy(); "tube" => [Form.Cylinder].copy(); "cone" => [Form.Cone].copy(); else => mix; };
        heap(args[1].toInt() ?? 300, forms, if (args.length > 2) double(args[2].toInt() ?? 5) else 5);
        return;
    }
    let tower = ground();
    for (let i in 0..<20) { thing(tower, Form.Box, vec(0, 0.5 + i, 0), vec(1, 1, 1)); }
    measure("une tour de 20 caisses", tower, 6);
    let wall = ground();
    for (let y in 0..<20) { for (let x in 0..<20 - y) { thing(wall, Form.Box, vec(x * 1.05 + y * 0.525 - 10, 0.5 + y, 0), vec(1, 1, 1)); } }
    measure("une pyramide de 210 caisses", wall, 6);
    for (let n in [250, 500, 1000, 2000]) { heap(n, mix, 5); }
    for (let n in [1, 10, 100]) { race(n); }
}
