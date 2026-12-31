// Ce qui tombe, roule, s'empile et se touche.
import asset.files;
import maths.space;
import physics;
import physics.rigid;
import platform.input;
import runtime.kinds;
import scene;

private method(World) ground() {
    let w = newWorld(Input { });
    let e = w.add("Sol", vec(0, -0.5, 0));
    e.size = vec(60, 1, 60);
    e.add(Solid { });
    return w;
}
private method(Entity) crate(w: World, place: Vec3, size: Vec3) {
    let e = w.add("Caisse", place);
    e.size = size;
    e.add(Shape { });
    e.add(Body { });
    return e;
}
private method(Entity) formed(w: World, form: Form, place: Vec3, size: Vec3) {
    let e = crate(w, place, size);
    e.get<Shape>()!.form = form;
    return e;
}
private method pass(w: World, seconds: double) { for (let i in 1..round(seconds * 60)) { w.update(1.0 / 60); } }
private method(bool) isNear(a: double, b: double, by: double) { return abs(a - b) <= by; }

test "une caisse tombe comme il faut, puis se pose" {
    let w = ground();
    let e = crate(w, vec(0, 10, 0), vec(1, 1, 1));
    e.get<Body>()!.drag = 0;
    pass(w, 1);
    check(isNear(e.place.y, 10 - 9.81 / 2, 0.05) && isNear(e.get<Body>()!.velocity.y, -9.81, 0.01));
    pass(w, 2);
    check(isNear(e.place.y, 0.5, 0.002) && e.turn.length() < 0.01);
    check(e.get<Body>()!.velocity == Vec3 { });
}

test "dix caisses empilées tiennent debout" {
    let w = ground();
    let all: Entity[] = [];
    for (let i in 0..9) { all.push(crate(w, vec(0, 0.5 + i * 1.0, 0), vec(1, 1, 1))); }
    pass(w, 4);
    for (let i, e in all) { check(isNear(e.place.y, 0.5 + i, 0.03) && abs(e.place.x) < 0.01 && abs(e.place.z) < 0.01); }
}

// Combien ne dorment pas encore.
private method(int) awake(w: World) { return if (w.forces is Rigid(r)) r.things.filter(t => t.mass.isFree() && !t.mass.isAsleep).length else -1; }

test "chaque forme se pose, debout, couchée ou de travers, et s'endort" {
    for (let form in [Form.Box, Form.Ball, Form.Tube, Form.Cone]) {
        for (let turn in [vec(0, 0, 0), vec(0, 0, 90), vec(20, 40, 30), vec(180, 0, 10)]) {
            let w = ground();
            let e = formed(w, form, vec(0, 1.5, 0), vec(1, 1, 1));
            e.turn = turn;
            pass(w, 9);
            check(e.place.y > 0.2 && e.place.y < 0.52);
            check(awake(w) == 0);
        }
    }
}

test "une boule roule sur une pente, une caisse y tient ou y glisse" {
    let w = ground();
    let hill = w.add("Pente", vec(0, 10, 0));
    hill.size = vec(20, 1, 40);
    hill.turn = vec(20, 0, 0);
    let s = hill.add(Solid { });
    let up = hill.pose().up;
    let ball = formed(w, Form.Ball, up.times(1).plus(vec(5, 10, 0)), vec(1, 1, 1));
    ball.get<Body>()!.drag = 0;
    let held = crate(w, up.times(1).plus(vec(0, 10, 0)), vec(1, 1, 1));
    held.turn = vec(20, 0, 0);
    let slick = crate(w, up.times(1).plus(vec(-5, 10, 0)), vec(1, 1, 1));
    slick.turn = vec(20, 0, 0);
    slick.get<Body>()!.grip = 0;
    slick.get<Body>()!.drag = 0;
    let start = held.place;
    pass(w, 1);
    // Une boule pleine descend aux cinq septièmes de ce qui glisse sans frotter ; et ce qui roule est un peu freiné.
    let slide = 9.81 * sin(radians(20));
    let brake = 9.81 * 0.03 * cos(radians(20));
    check(isNear(slick.get<Body>()!.velocity.length(), slide, 0.01));
    check(isNear(ball.get<Body>()!.velocity.length(), (slide - brake) * 5 / 7, 0.02));
    check(isNear(radians(ball.get<Body>()!.spin.length()) * 0.5, ball.get<Body>()!.velocity.length(), 0.05));       // elle roule sans glisser
    check(held.place.distance(start) < 0.01);
}

test "une balle rebondit, autant qu'on le veut" {
    for (let bounce in [0.0, 0.5, 1.0]) {
        let w = ground();
        let e = formed(w, Form.Ball, vec(0, 4.5, 0), vec(1, 1, 1));
        let b = e.get<Body>()!;
        b.bounce = bounce;
        b.drag = 0;
        var top = 0.0;
        for (let i in 1..200) { w.update(1.0 / 60); if (i > 70 && b.velocity.y > 0) { top = max(top, e.place.y); } }
        // La hauteur suit le carré de la vitesse.
        check(isNear(max(top, 0.5) - 0.5, 4 * bounce * bounce, 0.25));
    }
}

test "une table tombe d'un seul morceau, et tient sur ses pieds" {
    let w = ground();
    let table = crate(w, vec(0, 3, 0), vec(2, 0.1, 1));
    // Les pieds sont portés par le plateau, dont la taille les étire.
    for (let x in [-0.9, 0.9]) {
        for (let z in [-0.4, 0.4]) {
            let foot = table.carry("Pied", vec(x / 2, -5, z));
            foot.size = vec(0.05, 9, 0.1);
            foot.add(Shape { });
            foot.add(Solid { });
        }
    }
    pass(w, 3);
    check(isNear(table.place.y, 0.95, 0.01) && abs(table.turn.x) < 0.2 && abs(table.turn.z) < 0.2);
    let cup = crate(w, vec(0.8, 1.2, 0), vec(0.1, 0.2, 0.1));
    pass(w, 2);
    check(isNear(cup.place.y, 1.1, 0.01));
    // Un pied ôté : elle bascule de ce côté.
    for (let e in table.children().copy()) { if (e.place.x > 0) { e.remove(); } }
    pass(w, 3);
    check(table.turn.z < -10 || table.turn.z > 10);
}

test "ce que l'on ôte laisse tomber ce qu'il portait" {
    let w = ground();
    let all: Entity[] = [];
    for (let i in 0..3) { all.push(crate(w, vec(0, 0.5 + i, 0), vec(1, 1, 1))); }
    pass(w, 3);
    check(awake(w) == 0);
    all[1].remove();
    pass(w, 3);
    check(isNear(all[2].place.y, 1.5, 0.02) && isNear(all[3].place.y, 2.5, 0.03));
    // Déplacée par le jeu, elle retombe de là où il l'a mise.
    all[3].place = vec(10, 5, 0);
    pass(w, 3);
    check(isNear(all[3].place.y, 0.5, 0.01) && isNear(all[3].place.x, 10, 0.01));
    // Poussée, elle s'éveille.
    all[0].get<Body>()!.push(vec(0, 5, 0));
    w.update(1.0 / 60);
    check(all[0].place.y > 0.52);
}

test "un choc se partage selon les poids" {
    let w = ground();
    w.gravity = 0;
    let a = formed(w, Form.Ball, vec(-3, 5, 0), vec(1, 1, 1));
    let b = formed(w, Form.Ball, vec(0, 5, 0), vec(1, 1, 1));
    for (let e in [a, b]) { let c = e.get<Body>()!; c.drag = 0; c.bounce = 1; c.mass = 2; }
    a.get<Body>()!.velocity = vec(4, 0, 0);
    pass(w, 1.5);
    check(isNear(a.get<Body>()!.velocity.x, 0, 0.05) && isNear(b.get<Body>()!.velocity.x, 4, 0.05));
    // Un poids changé pendant le jeu compte aussitôt.
    b.get<Body>()!.mass = 200;
    b.get<Body>()!.velocity = vec(0, 0, 0);
    a.place = b.place.plus(vec(-3, 0, 0));
    a.get<Body>()!.velocity = vec(4, 0, 0);
    pass(w, 1.5);
    check(a.get<Body>()!.velocity.x < -3.8 && b.get<Body>()!.velocity.x < 0.1);
}

test "rien ne traverse un mur, même très vite" {
    let w = ground();
    let wall = w.add("Mur", vec(5, 5, 0));
    wall.size = vec(0.05, 10, 10);
    wall.add(Solid { });
    for (let form in [Form.Ball, Form.Box, Form.Tube]) {
        let e = formed(w, form, vec(0, 5, 0), vec(0.2, 0.2, 0.2));
        e.get<Body>()!.velocity = vec(300, 0, 0);
        pass(w, 1);
        check(e.place.x < 5);
        e.remove();
    }
}

test "un personnage tombe et se pousse sans jamais basculer" {
    let w = ground();
    let e = formed(w, Form.Tube, vec(0, 2, 0), vec(0.6, 1.8, 0.6));
    let b = e.get<Body>()!;
    b.isUpright = true;
    b.outline = Outline.Pill;
    pass(w, 1);
    b.velocity = vec(3, 0, 0);
    pass(w, 1);
    check(e.turn == Vec3 { } && isNear(e.place.y, 0.9, 0.01) && e.place.x > 0.3);
}

test "un coup donné sur le côté fait tourner" {
    let w = ground();
    w.gravity = 0;
    let e = crate(w, vec(0, 5, 0), vec(1, 1, 1));
    e.get<Body>()!.push(vec(0, 0, -2), vec(0.5, 5, 0));
    w.update(1.0 / 60);
    let b = e.get<Body>()!;
    check(b.velocity.z < -1.9 && b.spin.y > 100 && abs(b.spin.x) < 1);
}

// --- Un décor en triangles ---

test "un décor en triangles arrête et porte, et l'on n'y bute pas sur ce qui est plat" {
    let folder = createTempFolder()!;
    // Un sol fait de seize carreaux, chacun de deux triangles, avec un mur au bout.
    var text = "";
    for (let z in 0..4) { for (let x in 0..4) { text += "v ${x * 5 - 10} 0 ${z * 5 - 10}\n"; } }
    text += "v 10 3 -10\nv 10 3 10\n";
    for (let z in 0..3) { for (let x in 0..3) { let i = z * 5 + x + 1; text += "f ${i} ${i + 5} ${i + 6} ${i + 1}\n"; } }
    text += "f 5 25 27 26\n";
    writeFile(folder + "/sol.obj", text);
    let w = newWorld(Input { }, Files { folder: folder + "/" });
    let g = w.add("Décor", vec(0, 0, 0));
    g.add(Figure { file: "sol.obj" });
    g.add(Solid { });
    let ball = formed(w, Form.Ball, vec(-8, 0.5, 0.3), vec(1, 1, 1));
    ball.get<Body>()!.velocity = vec(4, 0, 0);
    let box = crate(w, vec(-8, 0.5, 4), vec(1, 1, 1));
    box.get<Body>()!.grip = 0;
    box.get<Body>()!.velocity = vec(6, 0, 0);
    var high = 0.0;
    var turned = 0.0;
    for (let i in 1..120) { w.update(1.0 / 60); high = max(high, max(ball.place.y, box.place.y)); if (box.place.x < 9) { turned = max(turned, box.turn.length()); } }
    check(high < 0.505 && turned < 0.2);
    check(ball.place.x > -3 && box.place.x > 3);
    pass(w, 8);
    check(ball.place.x < 9.51 && box.place.x < 9.51 && isNear(box.place.y, 0.5, 0.01) && isNear(ball.place.y, 0.5, 0.01));
    // Un rayon le voit aussi.
    let h = w.ray(vec(-5, 3, -5.2), vec(0, -1, 0))!;
    check(h.entity == g && isNear(h.far, 3, 1e-4) && h.side.y > 0.999);
}

// --- Savoir qui touche ---

private class Ear extends Component {
    let heard: string[] = [];
    override method touched(other: Entity) { heard.push("+" + other.name); }
    override method left(other: Entity) { heard.push("-" + other.name); }
}

test "un objet sait qui le touche, une seule fois, et qui s'en va" {
    let w = ground();
    let floor = w.find("Sol")!.add(Ear { });
    let zone = w.add("Zone", vec(0, 3, 0));
    zone.size = vec(2, 1, 2);
    zone.add(Zone { });
    let door = zone.add(Ear { });
    let e = crate(w, vec(0, 6, 0), vec(1, 1, 1));
    let own = e.add(Ear { });
    pass(w, 2);
    check(door.heard == ["+Caisse", "-Caisse"]);
    check(floor.heard == ["+Caisse"]);
    check(own.heard == ["+Zone", "-Zone", "+Sol"]);
    check(isNear(e.place.y, 0.5, 0.01));                    // la zone n'arrête rien
    pass(w, 2);
    check(own.heard.length == 3);                           // endormie, elle touche toujours le sol
    e.remove();
    pass(w, 0.1);
    check(floor.heard == ["+Caisse", "-Caisse"]);
}

test "un marcheur entre dans une zone, et touche ce qu'il pousse" {
    let w = ground();
    let zone = w.add("Zone", vec(0, 1, -2));
    zone.size = vec(2, 2, 1);
    let ear = zone.add(Ear { });
    zone.add(Zone { });
    let e = w.add("Toi", vec(0, 0.9, 0));
    e.add(Walker { });
    let box = crate(w, vec(0, 0.25, -4), vec(0.5, 0.5, 0.5));
    let hit = box.add(Ear { });
    w.input.setKey(119, 26, true, false);
    pass(w, 1.2);
    check(ear.heard == ["+Toi", "-Toi"]);
    check(hit.heard.contains("+Toi") && box.place.z < -4.3);
    check(e.place.z < -4 && isNear(e.place.y, 0.9, 0.01));
}

test "un rayon dit ce qu'il touche, et l'on trouve qui est près" {
    let w = ground();
    let a = formed(w, Form.Ball, vec(0, 0.5, -5), vec(1, 1, 1));
    let b = crate(w, vec(3, 0.5, 0), vec(1, 1, 1));
    let zone = w.add("Zone", vec(0, 0.5, -2));
    zone.add(Zone { });
    let h = w.ray(vec(0, 0.5, 0), vec(0, 0, -2))!;
    check(h.entity == a && isNear(h.far, 4.5, 1e-4) && isNear(h.place.z, -4.5, 1e-4) && h.side.z > 0.999);
    check(w.ray(vec(0, 0.5, 0), vec(0, 0, -1), 3) == null);
    check(w.ray(vec(0, 0.5, 0), vec(0, 0, 1)) == null);
    check(w.near(vec(0, 0.6, 0), 2.6) == [w.find("Sol")!, b]);
    check(w.near(vec(0, 3, 0), 1) == []);
}

// --- Ce que le jeu mène ---

test "un ascenseur monte ce qu'il porte, et une porte pousse" {
    let w = ground();
    let lift = w.add("Ascenseur", vec(0, 0.1, 0));
    lift.size = vec(3, 0.2, 3);
    lift.add(Solid { });
    let box = crate(w, vec(0.5, 0.7, 0), vec(1, 1, 1));
    let e = w.add("Toi", vec(-0.8, 1.1, 0));
    e.add(Walker { });
    pass(w, 1);
    for (let i in 1..120) { lift.place.y += 0.02; w.update(1.0 / 60); }
    pass(w, 0.5);
    check(isNear(box.place.y, 3.1, 0.01) && isNear(e.place.y, 3.5, 0.01));
    for (let i in 1..60) { lift.place.x += 0.03; w.update(1.0 / 60); }
    // La caisse glisse un peu quand l'ascenseur démarre d'un coup.
    check(isNear(box.place.x, 2.03, 0.05) && isNear(e.place.x, 1, 0.05));

    let door = w.add("Porte", vec(10, 1, 0));
    door.size = vec(0.2, 2, 2);
    door.add(Solid { });
    let ball = formed(w, Form.Ball, vec(11, 0.5, 0), vec(1, 1, 1));
    for (let i in 1..60) { door.place.x += 0.05; w.update(1.0 / 60); }
    check(ball.place.x > 13.5);
}

// --- Marcher ---

test "un marcheur monte un escalier et une pente douce, mais ni un mur bas ni une pente raide" {
    let w = ground();
    for (let i in 0..5) {
        let s = w.add("Marche", vec(0, 0.15 + i * 0.3, -2 - i * 0.5));
        s.size = vec(2, 0.3, 0.5);
        s.add(Solid { });
        let under = w.add("Dessous", vec(0, i * 0.15, -2 - i * 0.5));
        under.size = vec(2, max(0.01, i * 0.3), 0.5);
        under.add(Solid { });
    }
    let last = w.add("Palier", vec(0, 0.9, -7));
    last.size = vec(2, 1.8, 5.1);
    last.add(Solid { });
    let step = (x: double, turn: double, y: double) => {
        let s = w.add("Pente", vec(x, y, -5));
        s.size = vec(2, 1, 8);
        s.turn = vec(turn, 0, 0);
        s.add(Solid { });
    };
    step(5, 30, 1);
    step(10, 60, 1);
    let low = w.add("Muret", vec(15, 0.25, -3));
    low.size = vec(2, 0.5, 1);
    low.add(Solid { });
    let all = [0.0, 5.0, 10.0, 15.0].copy().map(x => { let e = w.add("Toi", vec(x, 0.9, 0.5)); e.add(Walker { }); return e; });
    w.input.setKey(119, 26, true, false);
    pass(w, 1.6);
    check(isNear(all[0].place.y, 2.7, 0.02) && all[0].place.z < -5.4);
    check(all[1].place.y > 2.5 && all[1].place.z < -4);
    check(all[2].place.y < 1.6);
    check(isNear(all[3].place.y, 0.9, 0.01) && isNear(all[3].place.z, -2.2, 0.01));
    // Sans rien toucher, on ne glisse pas sur une pente douce.
    w.input.setKey(119, 26, false, false);
    w.input.forget();                                   // l'image suivante
    pass(w, 0.5);
    let was = all[1].place;
    pass(w, 1);
    check(all[1].place.distance(was) < 0.01);
}

test "un marcheur pousse une petite caisse, mais pas un bloc de cinq tonnes" {
    let w = ground();
    let light = crate(w, vec(0, 0.4, -2), vec(0.8, 0.8, 0.8));
    light.get<Body>()!.mass = 30;
    let heavy = crate(w, vec(10, 1, -2), vec(2, 2, 2));
    heavy.get<Body>()!.mass = 5000;
    for (let x in [0.0, 10.0]) { w.add("Toi", vec(x, 0.9, 0)).add(Walker { }); }
    w.input.setKey(119, 26, true, false);
    pass(w, 2);
    check(light.place.z < -4);
    check(heavy.place.z > -2.1);
}

// --- Beaucoup à la fois ---

private method(World) heap(count: int) {
    let w = ground();
    let forms = [Form.Box, Form.Ball, Form.Tube, Form.Cone];
    for (let i in 0..<count) {
        let e = formed(w, forms[i % 4], vec(i % 5 * 0.7 - 1.4, 1 + i / 25 * 0.9, i / 5 % 5 * 0.7 - 1.4), vec(0.6, 0.6, 0.6));
        e.turn = vec(i * 37 % 360, i * 53 % 360, 0);
    }
    return w;
}

test "un tas de toutes les formes se pose sans que rien ne passe à travers rien, et s'endort" {
    let w = heap(100);
    pass(w, 14);
    check(w.every<Body>().all(b => b.entity().place.y > 0.1));
    check(awake(w) == 0);
    if (w.forces is Rigid(r)) {
        var worst = 0.0;
        for (let t in r.things) { for (let q in r.pairsOf(t.mass)) { for (let c in q.contacts) { for (let i in 0..<c.count) { worst = min(worst, c.spots[i].gap); } } } }
        check(worst > -0.03);
    }
}

test "le même départ donne toujours la même arrivée" {
    let a = heap(50);
    let b = heap(50);
    pass(a, 3);
    pass(b, 3);
    check(a.toText() == b.toText());
}
