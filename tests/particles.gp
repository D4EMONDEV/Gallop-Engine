// Ce qui brûle, fume et explose : combien de particules naissent, où, et quand tout s'arrête. Leur dessin est essayé dans tests/render.gp.
import asset.files;
import maths.space;
import particles;
import platform.input;
import render.frame;
import runtime.kinds;
import scene;

private let PLACES = 8;                     // ce que Cloud garde de chacune

// Un objet qui en fait naître, dans un monde vide.
private class Room {
    let world: World = newWorld(Input { });
    let e: Entity;
    let p: ParticleSystem;
    constructor(p: ParticleSystem) { this.p = p; e = world.add("Feu", vec(0, 0, 0)); e.add(p); }

    method pass(seconds: double) { for (let i in 1..round(seconds * 60)) { world.update(1.0 / 60); } }
    method(Cloud) cloud() { return p.shape(Files { }); }
    // Où sont nées celles qui sont là, puis à quelle vitesse.
    method(Vec3[]) births() { let c = cloud(); return vectors(c, 0); }
    method(Vec3[]) speeds() { let c = cloud(); return vectors(c, 4); }
    private method(Vec3[]) vectors(c: Cloud, from: int) {
        let all: Vec3[] = [];
        for (let k in c.gone * PLACES..<c.births.length by PLACES) { all.push(vec(c.births[k + from], c.births[k + from + 1], c.births[k + from + 2])); }
        return all;
    }
}
private method(bool) isNear(a: double, b: double, by: double) { return abs(a - b) <= by; }

test "il en naît tant par seconde, et chacune vit son temps" {
    let r = Room(ParticleSystem { rate: 50, lifetime: 2, randomness: 0 });
    r.pass(1);
    check(abs(r.p.count() - 50) <= 1);
    r.pass(3);
    check(abs(r.p.count() - 100) <= 2);
    r.p.stop();
    r.pass(1);
    check(abs(r.p.count() - 50) <= 2);
    r.pass(1.1);
    check(r.p.count() == 0 && r.cloud().births.length == 0);
    r.p.play();
    r.pass(1);
    check(abs(r.p.count() - 50) <= 1);
    r.p.clear();
    check(r.p.count() == 0);
}

test "un coup part une fois, prévient quand c'est fini, et l'objet s'en va" {
    let r = Room(ParticleSystem { rate: 0, burst: 30, isLooping: false, duration: 0.1, lifetime: 0.5, randomness: 0, removesEntity: true });
    let smoke = r.e.addChild("Fumée", vec(0, 0, 0)).add(ParticleSystem { rate: 0, burst: 5, isLooping: false, duration: 0.1, lifetime: 1, randomness: 0 });
    var told = 0;
    r.p.finished.connect(() => { told++; });
    r.pass(0.3);
    check(r.p.count() == 30 && smoke.count() == 5 && told == 0);
    r.pass(0.3);
    check(r.p.count() == 0 && told == 1 && r.world.find("Feu") != null);        // la fumée est encore là
    r.pass(0.6);
    check(told == 1 && r.world.find("Feu") == null && r.world.find("Fumée") == null);
}

test "en boucle, le coup revient, et play rejoue ce que portent les enfants" {
    let r = Room(ParticleSystem { rate: 0, burst: 10, duration: 1, lifetime: 0.4, randomness: 0 });
    r.pass(0.2);
    check(r.p.count() == 10);
    r.pass(0.5);
    check(r.p.count() == 0);
    r.pass(0.4);
    check(r.p.count() == 10);
    let child = r.e.addChild("Étincelles", vec(0, 0, 0)).add(ParticleSystem { isOn: false, rate: 0, burst: 7, isLooping: false, lifetime: 0.4 });
    r.pass(0.1);
    check(child.count() == 0);
    r.p.play();
    r.pass(0.05);
    check(child.count() == 7 && child.isOn);
    r.p.stop();
    check(!child.isOn && !r.p.isOn);
}

test "elles partent vers le haut de l'objet, et s'en écartent autant qu'on le dit" {
    let r = Room(ParticleSystem { rate: 600, speed: 4, spread: 20, randomness: 0, area: vec(2, 0, 0) });
    r.e.rotation = vec(0, 0, -90);          // son haut est à droite
    r.pass(0.5);
    check(r.speeds().all(v => isNear(v.length(), 4, 0.01) && v.x > 4 * cos(radians(20)) - 0.01));
    check(r.speeds().any(v => v.x < 4 * cos(radians(17))));
    check(r.births().all(b => abs(b.y) <= 1.001 && abs(b.x) < 0.001) && r.births().any(b => b.y > 0.7) && r.births().any(b => b.y < -0.7));
    // De tous les côtés.
    let all = Room(ParticleSystem { rate: 0, burst: 400, spread: 180, speed: 1, randomness: 0 });
    all.pass(0.05);
    for (let axis in 0..2) { check(all.speeds().any(v => v.at(axis) > 0.9) && all.speeds().any(v => v.at(axis) < -0.9)); }
}

test "derrière un objet rapide, la traînée n'a pas de trous ; déplacé d'un coup, il n'en laisse pas" {
    let r = Room(ParticleSystem { rate: 300, speed: 0, lifetime: 5, randomness: 0 });
    r.pass(0.1);
    r.p.clear();
    for (let i in 1..30) { r.e.position.x += 1; r.pass(1.0 / 60); }            // 60 mètres par seconde
    let places = r.births().map(b => b.x);
    places.sort();
    var gap = 0.0;
    for (let i in 1..<places.length) { gap = max(gap, places[i] - places[i - 1]); }
    check(places.length > 140 && gap < 1 && places[0] < 1 && places.last() > 29);
    r.p.clear();
    r.e.position = vec(500, 0, 0);
    r.pass(1.0 / 60);
    check(r.p.count() > 0 && r.births().all(b => b.x == 500));
}

test "elles gardent l'élan de l'objet, ou restent avec lui" {
    let r = Room(ParticleSystem { rate: 200, speed: 0, inheritVelocity: 0.5, randomness: 0 });
    for (let i in 1..30) { r.e.position.z -= 0.5; r.pass(1.0 / 60); }          // 30 mètres par seconde
    check(isNear(r.speeds().last().z, -15, 0.2));
    let held = Room(ParticleSystem { rate: 200, speed: 1, spread: 0, followsEntity: true, randomness: 0 });
    held.e.position = vec(7, 0, 0);
    held.e.rotation = vec(0, 0, 90);
    held.pass(0.2);
    check(held.births().all(b => b.length() < 0.001) && held.speeds().all(v => isNear(v.y, 1, 0.001)) && held.cloud().pose!.place == vec(7, 0, 0));
    check(r.cloud().pose == null);
}

test "un objet agrandi agrandit tout" {
    let r = Room(ParticleSystem { rate: 100, speed: 2, spread: 0, size: 0.5, endSize: 1, area: vec(1, 0, 0), randomness: 0 });
    r.e.scale = vec(3, 3, 3);
    r.pass(0.5);
    check(isNear(r.cloud().size, 1.5, 0.001) && isNear(r.cloud().endSize, 3, 0.001) && r.speeds().all(v => isNear(v.y, 6, 0.01)) && r.births().any(b => abs(b.x) > 1));
}

test "emit en lâche là où on veut, même éteint" {
    let r = Room(ParticleSystem { isOn: false, rate: 100, lifetime: 1, randomness: 0 });
    r.pass(0.2);
    check(r.p.count() == 0);
    r.p.emit(3, vec(1, 2, 3));
    r.p.emit(2);
    check(r.p.count() == 5 && r.births()[0] == vec(1, 2, 3) && r.births()[4] == vec(0, 0, 0) && r.p.isAlive());
    r.pass(1.1);
    check(r.p.count() == 0 && !r.p.isAlive());
}

test "la pause les arrête, et un objet qui s'en va les emporte" {
    let r = Room(ParticleSystem { rate: 60, lifetime: 1 });
    r.pass(0.5);
    let now = r.cloud().now;
    let count = r.p.count();
    r.world.isPaused = true;
    r.pass(0.5);
    check(r.cloud().now == now && r.p.count() == count && count > 20);
    r.world.isPaused = false;
    r.e.remove();
    r.pass(0.1);
    check(r.world.group<ParticleSystem>().length == 0);
}

test "trop, c'est trop, et l'heure repart de zéro sans que rien ne saute" {
    let many = Room(ParticleSystem { rate: 0, burst: 2000000, lifetime: 3, randomness: 0 });
    many.pass(0.05);
    check(many.p.count() == 100000);
    let r = Room(ParticleSystem { rate: 30, lifetime: 4, randomness: 0 });
    for (let i in 1..1500) { r.world.update(0.5); check(r.cloud().now < 601); if (i > 20) { check(r.p.count() >= 105 && r.p.count() <= 135); } }
    check(r.cloud().births.length < 2000 * PLACES);
}

test "elles s'enregistrent avec la scène, et un signal les lance" {
    let w = newWorld(Input { });
    let e = w.add("But", vec(0, 0, 0));
    e.add(ParticleSystem { form: ParticleForm.Square, rate: 0, burst: 12, isLooping: false, isOn: false, color: Color.Gold, area: vec(1, 2, 3) });
    let text = w.toText();
    check(text.contains("form = Square") && text.contains("burst = 12") && !text.contains("turbulence"));
    let again = newWorld(Input { });
    again.fromText(text);
    let p = again.find("But")!.get<ParticleSystem>()!;
    check(p.area == vec(1, 2, 3) && p.color == Color.Gold && again.toText() == text);
    let bell = again.add("Sonnette", vec(0, 0, 0)).add(ParticleSystem { rate: 0, burst: 1, isLooping: false, duration: 0.1, lifetime: 0.1, randomness: 0 });
    bell.finished.calls.push("${again.find("But")!.id} ParticleSystem.play");
    for (let i in 1..30) { again.update(1.0 / 60); }
    check(p.count() == 12);
}
