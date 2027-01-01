// Ce qui se touche, ce qui tombe, et ce qui marche.
//
//     import engine;
//
//     wall.add(Collider { });
//     crate.add(RigidBody { });
//     player.add(CharacterController { speed: 6 });
import asset.files;
import maths.space;
import physics.piece;
import physics.rigid;
import platform.controls;
import scene;
import signals;
import vehicle;

// Les composants de ce fichier, pour un monde qui doit savoir les lire ; et de quoi les faire bouger.
method knowPhysics(world: World, files: Files) {
    world.know<Collider>("Collider");
    world.know<RigidBody>("RigidBody");
    world.act<RigidBody, Vec3>("push", (b, way) => b.push(way));
    world.know<Trigger>("Trigger");
    world.signal<Trigger>("entered", t => t.entered);
    world.signal<Trigger>("exited", t => t.exited);
    world.know<CharacterController>("CharacterController");
    world.act<CharacterController, Vec3>("push", (c, way) => c.push(way));
    knowVehicles(world);
    world.forces = Rigid(files);
}

// Le contour d'un objet : ce qui touche, et non ce que l'on voit.
enum ColliderShape {
    Same,                                   // comme ce que l'on voit : sa forme, ou son fichier 3D
    Box, Sphere, Capsule, Cylinder, Cone
}

// Tout ce qui se touche.
abstract class Touchable extends Component { }

abstract class Skin extends Touchable {
    var shape: ColliderShape = ColliderShape.Same;  // son contour ; Same suit la forme de l'objet, ou les triangles de son fichier 3D s'il ne tombe pas
    var size: Vec3 = Vec3 { x: 1, y: 1, z: 1 };     // par rapport à l'objet : 1 le suit exactement
    var center: Vec3 = Vec3 { };                    // de combien il est décalé
}

// Il arrête ce qui bouge. Immobile, sauf si le jeu le déplace : une porte, un ascenseur emmènent alors ce qu'ils touchent.
class Collider extends Skin {
    var friction: double = 0.6;             // de 0 à 1.5 : 0 glisse comme de la glace, 1 accroche
    var bounce: double = 0;                 // de 0 à 1, comme une balle : 1 remonte aussi haut
}

// Un solide qui tombe, roule et se pousse. Les Collider des objets qu'il porte en font partie : les pieds d'une table, par exemple.
class RigidBody extends Collider {
    var mass: double = 0;                   // en kilos ; 0 : d'après sa taille, cent kilos par mètre cube, comme une caisse
    var gravityScale: double = 1;           // de -1 à 3 : 0 flotte, 2 tombe deux fois plus fort
    var drag: double = 0.05;                // de 0 à 5 : ce qui le ralentit dans l'air ; 1 comme une plume
    var centerOfMass: Vec3 = Vec3 { };      // de combien son centre de gravité est décalé : plus bas, une voiture ne se renverse pas
    var freezeRotation: bool = false;       // il ne bascule ni ne tourne jamais de lui-même : un personnage
    var velocity: Vec3 = Vec3 { };          // en mètres par seconde
    var angularVelocity: Vec3 = Vec3 { };   // en degrés par seconde, autour de chaque direction

    // Lui ajoute cette vitesse, en mètres par seconde, quel que soit son poids : push(vec(0, 5, 0)) le fait sauter.
    method push(way: Vec3) { velocity = velocity.plus(way); }

    // De même, mais en le frappant à cet endroit du monde : loin de son milieu, il tourne aussi.
    method push(way: Vec3, at: Vec3) {
        let r = at.minus(entity().worldPosition());
        push(way);
        let size = entity().scale;
        let k = 6 / max(0.01, size.dot(size) / 3);              // pour une boîte de cette taille
        let s = r.cross(way).times(k);
        angularVelocity = angularVelocity.plus(vec(degrees(s.x), degrees(s.y), degrees(s.z)));
    }
}

// Un endroit : il n'arrête rien, mais ses composants savent qui y entre et qui en sort, par touched et left.
class Trigger extends Skin {
    let entered: SignalOf<Entity> = SignalOf<Entity> { };   // quelqu'un entre
    let exited: SignalOf<Entity> = SignalOf<Entity> { };    // quelqu'un sort
}

private let SKIN = 0.001;                   // ce qui reste toujours entre un marcheur et un mur, en mètres
private let STEEP = 0.64;                   // une pente de plus de cinquante degrés ne se monte pas
private let EDGE = 0.3;                     // le bord d'une marche porte encore, tant qu'il n'est pas trop de côté
private let STEP = 0.35;                    // une marche plus haute non plus
private let LOW = 0.12;                     // ce qui est plus bas s'enjambe toujours
private let SPIN = 170.0;                    // de combien le manche d'une manette le tourne en une seconde, en degrés
private let HEAVY = 80.0;                   // ce que pèse un marcheur

// Quelqu'un que l'on dirige à la première personne : ZQSD ou les flèches, la souris, Espace pour sauter et Maj pour courir ; ou une manette.
// Il monte les marches et les pentes, et pousse ce qui n'est pas trop lourd.
class CharacterController extends Touchable {
    var body: Vec3 = Vec3 { x: 0.6, y: 1.8, z: 0.6 };       // la place qu'il prend, arrondie
    var speed: double = 4.5;                // en mètres par seconde
    var run: double = 1.7;                  // combien de fois plus vite quand il court
    var jump: double = 6;                   // sa vitesse vers le haut quand il saute : 6 le lève d'un mètre
    var gravity: double = 18;               // de combien sa chute accélère
    var sensitivity: double = 0.12;         // en degrés par pixel de la souris
    private var velocity: Vec3 = Vec3 { };
    private var isDown: bool = false;
    private var ground: Piece? = null;      // ce qu'il a sous les pieds

    method(bool) isOnGround() { return isDown; }
    method(Vec3) movement() { return velocity; }
    method push(v: Vec3) { velocity = v; isDown = false; }

    override method update(seconds: double) {
        let me = entity();
        let input = world().input;
        let look = input.look();
        me.rotation.y -= look[0] * sensitivity + input.between(LOOK_LEFT, LOOK_RIGHT) * SPIN * seconds;
        if (let camera = me.get<Camera>()) { camera.pitch = max(-89, min(89, camera.pitch - look[1] * sensitivity - input.between(LOOK_UP, LOOK_DOWN) * SPIN * seconds)); }

        let way = facing(me.rotation.y, 0).times(input.ahead()).plus(facing(me.rotation.y - 90, 0).times(input.side()));
        let wish = way.times(speed * (if (input.isDown(RUN)) run else 1) / max(1, way.length()));
        let grip = min(1, seconds * (if (isDown) 14 else 3));       // en l'air, on se dirige moins bien
        velocity.x += (wish.x - velocity.x) * grip;
        velocity.z += (wish.z - velocity.z) * grip;
        let isJumping = isDown && input.isDown(JUMP);
        if (isJumping) { velocity.y = jump; isDown = false; }
        velocity.y -= gravity * seconds;
        if (world().forces is Rigid(rigid)) { move(me, rigid, seconds, isJumping); } else { me.moveTo(me.worldPosition().plus(velocity.times(seconds))); }
    }

    // Là où ses pieds et sa tête arrivent.
    private method(Vec3[]) ends(at: Vec3) {
        let up = vec(0, max(0, body.y / 2 - radius()), 0);
        return [at.minus(up), at.plus(up)];
    }
    private method(double) radius() { return min(body.x, body.z) / 2; }

    private method move(me: Entity, rigid: Rigid, seconds: double, isJumping: bool) {
        rigid.refresh(world());
        let mass = rigid.massOf(me);
        var at = me.worldPosition();
        at = at.plus(rigid.freed(ends(at), radius(), mass));
        let wasDown = isDown;

        // Le sol qui bouge l'emmène, et le sol qui tombe sent son poids.
        if (wasDown) {
            if (let g = ground) {
                let feet = at.minus(vec(0, body.y / 2, 0));
                let carried = g.mass.speedAt(feet).times(seconds);
                if (g.mass.isMoving || g.mass.isFree() && !g.mass.isAsleep) { at = go(rigid, mass, at, carried, false); }
                if (g.mass.isFree()) { g.mass.push(vec(0, -HEAVY * world().gravity * seconds, 0), feet); rigid.stir(g.mass); }
            }
        }

        // À plat d'abord, en montant les marches ; puis de haut en bas.
        let from = at;
        let flat = vec(velocity.x * seconds, 0, velocity.z * seconds);
        let before = velocity;
        let there = go(rigid, mass, at, flat, true);
        let missing = flat.length() - vec(there.x - at.x, 0, there.z - at.z).length();
        at = there;
        if (wasDown && !isJumping && missing > 1e-4) {
            if (let top = climb(rigid, mass, from, there, flat)) { at = top; velocity = before; }
        }

        isDown = false;
        ground = null;
        let fall = velocity.y * seconds;
        // Descendre une marche ou une pente n'est pas tomber.
        let reach = if (wasDown && !isJumping && fall < 0) min(fall, -STEP) else fall;
        let way = vec(0, if (reach < 0) -1 else 1, 0);
        let hit = rigid.sweep(ends(at), radius(), way, abs(reach) + SKIN, mass, false);
        if (hit == null) { at = at.plus(vec(0, fall, 0)); }
        else if (reach < 0 && isFloor(rigid, mass, hit)) {
            at = at.plus(way.times(max(0, hit.far - SKIN)));
            isDown = true;
            ground = hit.piece;
            velocity.y = 0;
        } else {
            // Sous un plafond, ou sur une pente trop raide : il glisse.
            let part = min(max(0, hit.far - SKIN), abs(fall));
            at = at.plus(way.times(part));
            let left = vec(0, fall, 0).minus(way.times(part));
            at = go(rigid, mass, at, left.along(hit.side), false);
            if (hit.far - SKIN < abs(fall)) { velocity = velocity.minus(hit.side.times(min(0, velocity.dot(hit.side)))); }
        }
        me.moveTo(at);
    }

    // Avance de tant, en glissant le long de ce qui l'arrête ; rend où il arrive. `isWalking` : ce qui l'arrête l'arrête vraiment, et ce qui se pousse est poussé.
    private method(Vec3) go(rigid: Rigid, mass: Mass?, from: Vec3, wanted: Vec3, isWalking: bool) {
        var at = from;
        var left = wanted;
        for (let turn in 1..4) {
            let far = left.length();
            if (far < 1e-6) { break; }
            let way = left.times(1 / far);
            let hit = rigid.sweep(ends(at), radius(), way, far + SKIN, mass, false) ?? { at = at.plus(left); break; };
            // On garde SKIN entre le mur et soi, même en arrivant de biais.
            let part = max(0, min(far, hit.far - SKIN / max(0.1, -way.dot(hit.side))));
            at = at.plus(way.times(part));
            left = left.minus(way.times(part));
            var side = hit.side;
            if (isWalking) {
                if (side.y < STEEP) { side = vec(side.x, 0, side.z).unit(side); }            // un mur ne se grimpe pas
                let speed = velocity.dot(side);
                if (speed < 0) {
                    if (hit.piece.mass.isFree()) {
                        let m = hit.piece.mass;
                        let ahead = m.speedAt(hit.place).dot(side);
                        if (speed < ahead) { m.push(side.times((speed - ahead) / (m.ease + 1 / HEAVY)), hit.place); rigid.stir(m); }
                    }
                    if (side.y < STEEP) { velocity = velocity.minus(side.times(speed)); }
                }
            }
            left = left.minus(side.times(min(0, left.dot(side))));
            if (left.dot(wanted) <= 0) { break; }                    // un coin : on n'en repart pas en arrière
        }
        return at;
    }

    // Peut-on se tenir là-dessus ? Sur le bord d'une marche, c'est son dessus qui compte.
    private static method(bool) isFloor(rigid: Rigid, mass: Mass?, hit: Cast) {
        if (hit.side.y > STEEP) { return true; }
        if (hit.side.y < EDGE) { return false; }
        let inside = vec(-hit.side.x, 0, -hit.side.z).unit().times(0.02);
        let c = rigid.sweep([hit.place.plus(inside).plus(vec(0, 0.05, 0))], 0, vec(0, -1, 0), 0.1, mass, false) ?? return false;
        return c.side.y > STEEP;
    }

    // Essaie de passer par-dessus ce qui l'arrête : monter, avancer, redescendre ; null si cela ne le mène pas plus loin que `there`.
    private method(Vec3?) climb(rigid: Rigid, mass: Mass?, from: Vec3, there: Vec3, flat: Vec3) {
        let up = rigid.sweep(ends(from), radius(), vec(0, 1, 0), STEP, mass, false);
        let high = from.plus(vec(0, if (up == null) STEP else max(0, up.far - SKIN), 0));
        // Assez loin pour poser le pied sur la marche, et non sur son bord.
        let way = flat.unit();
        let ahead = rigid.sweep(ends(high), radius(), way, flat.length() + SKIN, mass, false);
        let far = if (ahead == null) flat.length() else max(0, ahead.far - SKIN);
        let top = high.plus(way.times(far));
        let down = rigid.sweep(ends(top), radius(), vec(0, -1, 0), STEP + SKIN, mass, false);
        if (down == null || !isFloor(rigid, mass, down)) { return null; }
        let height = down.place.y - (from.y - body.y / 2);
        if (height > STEP) { return null; }
        // Ce qui est petit et léger se pousse, plutôt que de se monter.
        let other = down.piece.mass;
        if (other.isFree() && height > LOW && 1 / other.ease < HEAVY / 2) { return null; }
        let at = top.minus(vec(0, max(0, down.far - SKIN), 0));
        let gain = at.minus(from).dot(way) - there.minus(from).dot(way);
        return if (gain < 1e-4 || at.y < from.y + 1e-4) null else at;
    }
}
