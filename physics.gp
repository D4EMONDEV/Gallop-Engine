// Ce qui arrête, et ce qui marche.
//
//     import engine.physics;
//
//     wall.add(Solid { });
//     player.add(Walker { speed: 6 });
import core;
import scene;

// Les composants de ce fichier, pour un monde qui doit savoir les lire.
method knowPhysics(world: World) {
    world.know<Solid>("Solid");
    world.know<Walker>("Walker");
}

// Il arrête ce qui bouge. C'est une boîte bien droite, qui entoure l'objet même s'il est tourné.
class Solid extends Component {
    var size: Vec3 = Vec3 { x: 1, y: 1, z: 1 };     // par rapport à l'objet : 1 le suit exactement
    var middle: Vec3 = Vec3 { };                    // de combien elle est décalée

    // Son coin le plus bas, et le plus haut, dans le monde.
    method(Vec3[2]) box() {
        let pose = entity().pose();
        let half = pose.reach(size);
        let m = pose.point(middle);
        return [m.minus(half), m.plus(half)];
    }
}

// De combien une boîte peut avancer sur cet axe (0 pour x, 1 pour y, 2 pour z) avant de toucher un solide. Même très rapide, elle ne traverse rien.
method(double) freeWay(world: World, low: Vec3, high: Vec3, axis: int, wanted: double, me: Entity) {
    var left = wanted;
    let b = (axis + 1) % 3;
    let c = (axis + 2) % 3;
    for (let s in world.group<Solid>()) {
        if (!s.isPlaying() || s.entity() == me) { continue; }
        let box = s.box();
        let l = box[0];
        let h = box[1];
        if (high.at(b) <= l.at(b) + TOUCH || low.at(b) >= h.at(b) - TOUCH || high.at(c) <= l.at(c) + TOUCH || low.at(c) >= h.at(c) - TOUCH) { continue; }
        if (left > 0 && l.at(axis) >= high.at(axis) - TOUCH) { left = min(left, max(0, l.at(axis) - high.at(axis))); }
        if (left < 0 && h.at(axis) <= low.at(axis) + TOUCH) { left = max(left, min(0, h.at(axis) - low.at(axis))); }
    }
    return left;
}

private let TOUCH = 1e-6;                   // deux faces plus proches que cela, en mètres, se touchent sans se chevaucher

// Quelqu'un que l'on dirige à la première personne : ZQSD ou les flèches, la souris, Espace pour sauter et Maj pour courir.
class Walker extends Component {
    var body: Vec3 = Vec3 { x: 0.6, y: 1.8, z: 0.6 };       // la place qu'il prend
    var speed: double = 4.5;                // en mètres par seconde
    var run: double = 1.7;                  // combien de fois plus vite avec Maj
    var jump: double = 6;                   // sa vitesse vers le haut quand il saute : 6 le lève d'un mètre
    var gravity: double = 18;               // de combien sa chute accélère
    var sensitivity: double = 0.12;         // en degrés par pixel de la souris
    private var velocity: Vec3 = Vec3 { };
    private var isDown: bool = false;

    method(bool) isOnGround() { return isDown; }
    method(Vec3) movement() { return velocity; }
    method push(v: Vec3) { velocity = v; }

    override method update(seconds: double) {
        let me = entity();
        let input = world().input;
        let look = input.look();
        me.turn.y -= look[0] * sensitivity;
        if (let eye = me.get<Eye>()) { eye.pitch = max(-89, min(89, eye.pitch - look[1] * sensitivity)); }

        let wish = facing(me.turn.y, 0).times(input.ahead()).plus(facing(me.turn.y - 90, 0).times(input.side())).unit()
            .times(speed * (if (input.isDown(Key.Shift)) run else 1));
        let grip = min(1, seconds * (if (isDown) 14 else 3));       // en l'air, on se dirige moins bien
        velocity.x += (wish.x - velocity.x) * grip;
        velocity.z += (wish.z - velocity.z) * grip;
        if (isDown && input.isDown(Key.Space)) { velocity.y = jump; }
        velocity.y -= gravity * seconds;

        velocity.x = slide(me, 0, velocity.x * seconds) / seconds;
        velocity.z = slide(me, 2, velocity.z * seconds) / seconds;
        let fall = velocity.y * seconds;
        let done = slide(me, 1, fall);
        isDown = fall < 0 && done > fall;
        if (done != fall) { velocity.y = 0; }
    }

    // Avance sur cet axe autant qu'il le peut, et dit de combien.
    private method(double) slide(me: Entity, axis: int, wanted: double) {
        let half = body.times(0.5);
        let at = me.worldPlace();
        let d = freeWay(world(), at.minus(half), at.plus(half), axis, wanted, me);
        me.moveTo(at.plus(along(axis, d)));
        return d;
    }
}
