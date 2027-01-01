// Ce qui roule : les roues, leurs suspensions, et la conduite.
import maths.space;
import physics;
import physics.rigid;
import platform.input;
import runtime.kinds;
import scene;
import vehicle;

private method(World) ground() {
    let w = newWorld(Input { });
    slab(w, vec(0, -0.5, 0), vec(600, 1, 600), vec(0, 0, 0));
    return w;
}
private method(Entity) slab(w: World, at: Vec3, size: Vec3, turn: Vec3) {
    let e = w.add("Sol", at);
    e.scale = size;
    e.rotation = turn;
    e.add(Collider { });
    return e;
}
private method(Entity) car(w: World, at: Vec3) {
    let e = w.add("Voiture", at);
    e.add(RigidBody { shape: ColliderShape.Box, size: vec(1.8, 0.5, 4), center: vec(0, 0.55, 0), mass: 1200, centerOfMass: vec(0, -0.2, 0) });
    e.add(VehicleController { usesInput: false });
    for (let z in [-1.3, 1.3]) {
        for (let x in [-0.8, 0.8]) {
            let r = e.addChild("Roue", vec(x, 0.35, z));
            r.scale = vec(0.7, 0.25, 0.7);
            r.rotation = vec(0, 0, 90);
            r.add(Shape { form: Form.Cylinder });
            r.add(WheelCollider { isSteering: z < 0 });
        }
    }
    return e;
}
private method(VehicleController) drive(e: Entity) { return e.get<VehicleController>()!; }
private method(RigidBody) body(e: Entity) { return e.get<RigidBody>()!; }
private method pass(w: World, seconds: double) { for (let i in 1..round(seconds * 60)) { w.update(1.0 / 60); } }
private method(bool) isNear(a: double, b: double, by: double) { return abs(a - b) <= by; }
private method(int) awake(w: World) { return if (w.forces is Rigid(r)) r.things.filter(t => t.mass.isFree() && !t.mass.isAsleep).length else -1; }

test "une voiture se tient sur ses roues là où on l'a posée, et s'endort" {
    let w = ground();
    let e = car(w, vec(0, 0, 0));
    pass(w, 3);
    check(e.position.length() < 0.005 && e.rotation.length() < 0.05 && awake(w) == 0);
    let all = drive(e).wheels();
    check(all.length == 4 && all.all(r => r.isGrounded() && r.ground()?.name == "Sol" && isNear(r.size(), 0.35, 1e-6) && isNear(r.entity().position.y, 0.35, 0.005)));
    // Ensemble, elles portent son poids.
    check(isNear(all.map(r => r.load()).sum(), 1200 * 9.81, 300));
    // Lâchée de plus haut, elle se balance, puis revient au même endroit.
    e.position = vec(0, 0.5, 0);
    pass(w, 0.2);
    check(all.all(r => !r.isGrounded() && r.entity().position.y < 0.3));
    pass(w, 4);
    check(isNear(e.position.y, 0, 0.005) && awake(w) == 0);
}

test "elle accélère jusqu'à sa vitesse, freine droit, puis recule" {
    let w = ground();
    let e = car(w, vec(0, 0, 200));
    let d = drive(e);
    pass(w, 1);
    d.throttle = 1;
    pass(w, 1);
    check(d.speed() > 5.5 && d.wheels().all(r => r.slip() < 0.5));
    pass(w, 9);
    check(d.speed() > 26 && d.speed() < 30.5 && abs(e.position.x) < 0.1);
    // Ses roues tournent comme elle roule.
    check(d.wheels().all(r => isNear(r.speed(), d.speed(), 0.3)));
    d.throttle = -1;
    let from = e.position.z;
    pass(w, 2.5);
    check(d.speed() < 7 && abs(e.position.x) < 0.1 && from - e.position.z < 60);
    pass(w, 4);
    check(d.speed() < -6 && d.speed() > -12.5);
    d.throttle = 0;
    pass(w, 20);
    check(abs(d.speed()) < 0.01 && awake(w) == 0);
}

test "son moteur monte avec les roues, et retombe à chaque vitesse" {
    let w = ground();
    let d = drive(car(w, vec(0, 0, 0)));
    pass(w, 1);
    let idle = d.engineSpeed();
    check(d.gear() == 1 && idle > 0.1 && idle < 0.25);
    d.throttle = 1;
    var drops = 0;
    var gear = 1;
    for (let i in 1..360) {
        let before = d.engineSpeed();
        w.update(1.0 / 60);
        check(d.engineSpeed() >= 0 && d.engineSpeed() <= 1 && d.gear() >= gear);
        if (d.gear() > gear) { gear = d.gear(); drops++; check(before > 0.7); }
    }
    check(drops == 4 && d.gear() == 5 && d.engineSpeed() > 0.85);
    d.throttle = 0;
    d.handbrake = true;
    pass(w, 6);
    check(d.gear() == 1 && d.engineSpeed() < 0.25);
    d.handbrake = false;
    d.throttle = -1;
    pass(w, 1.5);
    check(d.gear() == 0 && d.engineSpeed() > idle + 0.1);
}

test "sans antipatinage, ses roues patinent au départ, et sur la glace elle n'avance guère" {
    let w = ground();
    let d = drive(car(w, vec(0, 0, 0)));
    d.hasTractionControl = false;
    d.acceleration = 20;
    pass(w, 1);
    d.throttle = 1;
    pass(w, 0.5);
    check(d.wheels()[0].slip() > 2 && d.wheels()[0].speed() > d.speed() + 2);

    let ice = newWorld(Input { });
    slab(ice, vec(0, -0.5, 0), vec(600, 1, 600), vec(0, 0, 0)).get<Collider>()!.friction = 0.001;
    let slow = drive(car(ice, vec(0, 0, 0)));
    pass(ice, 1);
    slow.throttle = 1;
    pass(ice, 2);
    check(slow.speed() > 0 && slow.speed() < 1.5);
}

test "elle tourne du côté du volant, sans jamais se renverser" {
    for (let way in [-1.0, 1.0]) {
        let w = ground();
        let e = car(w, vec(0, 0, 0));
        let d = drive(e);
        d.throttle = 1;
        pass(w, 2);
        d.steering = way;
        pass(w, 1);
        // Vers la droite, le x grandit et l'angle diminue ; et elle penche vers l'extérieur.
        check(e.position.x * way > 0.5 && e.rotation.y * way < -15 && e.rotation.z * way > 0.5);
        var lean = 0.0;
        for (let i in 1..600) { w.update(1.0 / 60); lean = max(lean, abs(e.rotation.z)); }
        check(lean < 6 && isNear(e.position.y, 0, 0.05));
    }
}

test "le frein à main la fait partir en tête-à-queue" {
    let w = ground();
    let e = car(w, vec(0, 0, 0));
    let d = drive(e);
    body(e).velocity = vec(0, 0, -20);
    pass(w, 0.3);
    d.steering = 1;
    d.handbrake = true;
    pass(w, 1.3);
    let way = e.pose().back.times(-1);
    check(way.dot(vec(0, 0, -1)) < 0.3 && d.wheels()[2].slip() > 1);
    pass(w, 5);
    check(body(e).velocity.length() < 0.01);
}

test "elle tient garée sur une pente" {
    for (let angle in [15, 30]) {
        let w = newWorld(Input { });
        let hill = slab(w, vec(0, 0, 0), vec(20, 1, 100), vec(angle, 0, 0));
        let e = car(w, hill.pose().up.unit().times(0.5));
        e.rotation = vec(angle, 0, 0);
        pass(w, 2);
        let from = e.position;
        pass(w, 10);
        check(e.position.distance(from) < 0.01 && awake(w) == 0);
        // Et elle la remonte.
        drive(e).throttle = 1;
        pass(w, 2);
        check(e.position.y > from.y + 1);
    }
}

test "plaquée, elle roule sur un mur et au plafond ; lente, éteinte ou sans rien qui la plaque, elle retombe" {
    // Combien de temps elle y reste, en deux secondes, lancée à cette vitesse.
    let held = (turn: double, downforce: double, speed: double, isOn: bool) => {
        let w = newWorld(Input { });
        slab(w, vec(0, 0, 0).minus(if (turn == 180) vec(0, -0.5, 0) else vec(0.5, 0, 0)), if (turn == 180) vec(400, 1, 400) else vec(1, 400, 400), vec(0, 0, 0));
        let e = car(w, vec(0, 0, 0));
        e.rotation = vec(0, 0, turn);
        let d = drive(e);
        d.downforce = downforce;
        d.isActive = isOn;
        d.throttle = if (speed > 5) 1 else 0;
        body(e).velocity = vec(0, 0, -speed);
        var steps = 0;
        for (let i in 1..120) { w.update(1.0 / 60); if (d.wheels().any(r => r.isGrounded())) { steps++; } }
        return steps / 60.0;
    };
    for (let turn in [-90.0, 180]) {
        check(held(turn, 25, 20, true) > 1.95);
        check(held(turn, 0, 20, true) < 0.5);
        check(held(turn, 25, 20, false) < 0.5);
    }
    check(held(180, 25, 1, true) < 0.5);                    // trop lente, elle se décroche du plafond ; le long d'un mur, elle glisse jusqu'en bas
    // Sur ses roues, à plat, elle reste à sa hauteur, et s'endort comme une autre.
    let w = ground();
    let e = car(w, vec(0, 0, 0));
    drive(e).downforce = 25;
    pass(w, 3);
    check(e.position.length() < 0.005 && awake(w) == 0);
}

test "éteindre la conduite gare la voiture, et une roue éteinte reprend sa place" {
    let w = ground();
    let e = car(w, vec(0, 0, 0));
    let d = drive(e);
    d.throttle = 1;
    pass(w, 2);
    d.isActive = false;
    pass(w, 3);
    check(body(e).velocity.length() < 0.01 && awake(w) == 0);
    let wheel = d.wheels()[0];
    let r = wheel.entity();
    wheel.isActive = false;
    pass(w, 1);
    check(r.position == vec(-0.8, 0.35, -1.3) && r.rotation == vec(0, 0, 90) && !wheel.isGrounded());
    wheel.isActive = true;
    pass(w, 1);
    check(wheel.isGrounded() && isNear(e.position.y, 0, 0.01));
}

test "un tremplin la fait voler, et elle retombe sur ses roues" {
    let w = ground();
    slab(w, vec(0, 0.6, -20), vec(8, 0.4, 12), vec(12, 0, 0));
    let e = car(w, vec(0, 0, 0));
    body(e).velocity = vec(0, 0, -25);
    var high = 0.0;
    var flying = 0;
    for (let i in 1..240) {
        w.update(1.0 / 60);
        high = max(high, e.position.y);
        if (drive(e).wheels().all(r => !r.isGrounded())) { flying++; }
    }
    check(high > 2.5 && high < 7 && flying > 40);
    check(isNear(e.position.y, 0, 0.05) && abs(e.rotation.x) < 1 && abs(e.rotation.z) < 1);
}

test "ses suspensions avalent des bosses" {
    for (let speed in [5.0, 15.0, 25.0]) {
        let w = ground();
        for (let i in 0..9) { slab(w, vec(0, 0.05, -10.0 - i * 3), vec(8, 0.1, 0.5), vec(0, 0, 0)); }
        let e = car(w, vec(0, 0, 0));
        body(e).velocity = vec(0, 0, -speed);
        var tilt = 0.0;
        var high = 0.0;
        var move = 0.0;
        var steps = 0;
        while (e.position.z > -42 && steps < 900) {
            drive(e).throttle = if (drive(e).speed() < speed) 1 else 0;
            w.update(1.0 / 60);
            steps++;
            tilt = max(tilt, max(abs(e.rotation.x), abs(e.rotation.z)));
            high = max(high, e.position.y);
            move = max(move, drive(e).wheels()[0].entity().position.y - 0.35);
        }
        check(steps < 600 && tilt < 4 && high < 0.15 && move > 0.05 && abs(e.position.x) < 0.3);
    }
}

test "un mur l'arrête net, même à 180 kilomètres à l'heure" {
    let w = ground();
    slab(w, vec(0, 5, -40), vec(40, 10, 0.1), vec(0, 0, 0));
    let e = car(w, vec(0, 0, 0));
    body(e).velocity = vec(0, 0, -50);
    var deep = -1.0;
    for (let i in 1..120) { w.update(1.0 / 60); deep = max(deep, -39.95 - (e.position.z - 2)); }
    check(deep > -0.05 && deep < 0.03 && body(e).velocity.length() < 0.2);
}

test "un plateau qui monte l'emporte, et s'il disparaît elle tombe" {
    let w = ground();
    let lift = slab(w, vec(0, 0.1, 0), vec(6, 0.2, 8), vec(0, 0, 0));
    let e = car(w, vec(0, 0.2, 0));
    pass(w, 2);
    check(awake(w) == 0);
    for (let i in 1..120) { lift.position.y += 1.0 / 60; w.update(1.0 / 60); }
    check(isNear(e.position.y, 2.2, 0.02));
    pass(w, 2);
    check(awake(w) == 0);
    lift.remove();
    pass(w, 3);
    check(isNear(e.position.y, 0, 0.01));
}

test "elle pèse sur ce qui la porte, et passe sur une planche posée" {
    let w = ground();
    slab(w, vec(0, 0.25, -8), vec(4, 0.5, 1), vec(0, 0, 0));
    slab(w, vec(0, 0.25, -16), vec(4, 0.5, 1), vec(0, 0, 0));
    slab(w, vec(0, 0.3, -4.5), vec(4, 0.1, 6.5), vec(5.3, 0, 0));
    let plank = w.add("Planche", vec(0, 0.6, -12));
    plank.scale = vec(4, 0.2, 9);
    plank.add(Shape { });
    plank.add(RigidBody { mass: 200 });
    let e = car(w, vec(0, 0, 2));
    drive(e).throttle = 0.25;
    var isOn = false;
    for (let i in 1..480) { w.update(1.0 / 60); if (drive(e).wheels().all(r => r.ground() == plank)) { isOn = true; } }
    check(isOn && e.position.z < -18 && plank.position.y > 0.3);
}

test "une voiture frappe un ballon, qui part devant" {
    let w = ground();
    let ball = w.add("Ballon", vec(0, 0.9, -12));
    ball.scale = vec(1.8, 1.8, 1.8);
    ball.add(Shape { form: Form.Sphere });
    ball.add(RigidBody { mass: 30, bounce: 0.6 });
    let e = car(w, vec(0, 0, 0));
    body(e).velocity = vec(0, 0, -25);
    pass(w, 1);
    check(body(ball).velocity.z < -25 && drive(e).speed() > 18 && ball.position.z < e.position.z - 2.5);
}

test "une voiture s'enregistre avec sa scène" {
    let w = ground();
    car(w, vec(0, 0, 0));
    let again = newWorld(Input { });
    again.fromText(w.toText());
    let e = again.find("Voiture")!;
    check(body(e).centerOfMass == vec(0, -0.2, 0) && drive(e).wheels().map(r => r.isSteering) == [true, true, false, false]);
    pass(again, 2);
    check(isNear(e.position.y, 0, 0.005));
}
