// Ce qui roule : des roues sous un RigidBody, et de quoi le conduire.
//
//     Voiture             RigidBody, VehicleController
//         Carrosserie     Shape, ou Model
//         Roue (quatre)   WheelCollider, et ce que l'on en voit : Shape ou Model
import maths.space;
import physics;
import physics.rigid;
import physics.wheel;
import scene;

// Les composants de ce fichier, pour un monde qui doit savoir les lire.
method knowVehicles(world: World) {
    world.know<WheelCollider>("WheelCollider");
    world.know<VehicleController>("VehicleController");
}

// Une roue, avec sa suspension. Son objet est porté par celui qui a le RigidBody, à la place où elle se tient quand la voiture est posée ; le moteur l'y fait
// ensuite monter, descendre, tourner et braquer. L'avant de la voiture est celui de l'objet, et la roue n'a pas besoin de Collider.
class WheelCollider extends Component {
    var isDriven: bool = true;              // le moteur de la voiture l'entraîne
    var isSteering: bool = false;           // elle tourne avec le volant ; les autres sont tenues par le frein à main
    var radius: double = 0;                 // en mètres ; 0 : d'après ce que l'on voit d'elle
    var suspensionDistance: double = 0.2;   // de combien elle peut monter, en mètres ; elle descend moins, jusqu'à ce que son ressort soit détendu
    var stiffness: double = 2;              // de 0.5 à 10 : combien de fois par seconde la voiture se balance ; 1.5 pour une voiture souple, 4 pour une course
    var damping: double = 0.5;              // de 0 à 2 : 0 se balance longtemps, 1 se repose sans se balancer
    var friction: double = 2;               // de 0 à 5 : ce que son pneu accroche ; moins, et elle dérape
    var motorTorque: double = 0;            // ce qui la fait tourner, en newtons mètres ; VehicleController s'en occupe
    var brakeTorque: double = 0;            // et ce qui la freine
    var steerAngle: double = 0;             // de combien elle est braquée, en degrés, vers la droite

    // Ce que la physique sait d'elle.
    method(bool) isGrounded() { return roller()?.isDown ?? false; }
    method(Entity?) ground() { return roller()?.ground?.whole; }
    // À quelle vitesse son pneu glisse sur le sol, en mètres par seconde : de quoi faire crisser, ou fumer.
    method(double) slip() { return roller()?.slip ?? 0; }
    // De combien le poids de la voiture tasse son ressort, en mètres : autant qu'elle peut descendre quand plus rien ne la porte.
    method(double) sag() { let often = 2 * PI * max(0.1, stiffness); return max(0, world().gravity) / (often * often); }
    // Son rayon, en mètres, tel que le moteur l'a trouvé.
    method(double) size() { return roller()?.radius ?? radius; }
    // Ce qu'elle porte, en newtons : le quart du poids de la voiture, et plus dans un virage ou à la réception d'un saut.
    method(double) load() { return roller()?.load() ?? 0; }
    // Ce que son pneu peut encore donner sans glisser, en newtons : vers l'avant, ou vers l'arrière.
    method(double) traction(isAhead: bool) { return roller()?.traction(isAhead) ?? 0; }
    // À quelle vitesse elle tourne, en mètres par seconde à son bord : négative en marche arrière.
    method(double) speed() { return if (let r = roller()) r.spin * r.radius else 0; }

    private method(Roller?) roller() { return if (world().forces is Rigid(r)) r.rollerOf(this) else null; }
}

private let ACCELERATE = "Accélérer";       // ces commandes sont dans platform/controls.gp
private let BRAKE = "Freiner";
private let HANDBRAKE = "Frein à main";
private let REVERSE = 0.4;                  // la marche arrière va moins vite,
private let COAST = 0.6;                    // et sans accélérer, une voiture ralentit d'elle-même, en mètres par seconde à chaque seconde
private let HOLD = 0.5;                     // presque arrêtée, elle s'arrête
private let EXTRA = 2.0;                    // de combien on braque plus que ce que le pneu peut suivre, en degrés
private let SAFE = 0.95;                    // la part de ce que tient un pneu dont se sert l'antipatinage
private let GEARS = 5;                      // combien de vitesses a sa boîte
private let IDLE = 0.15;                    // ce que tourne un moteur qui attend, par rapport à son plus vite
private let REV = 7.0;                      // il change de régime en un septième de seconde à peu près
private let HOLDING = 0.25;                 // à quelle part de sa vitesse elle est tout à fait plaquée : plus lente, elle glisse du mur et retombe
private let HANDS = 0.15;                   // ce qu'il faut pour tourner le volant à fond, en secondes

// Le volant, les pédales et le moteur. Au clavier : ZQSD ou les flèches, et Espace pour le frein à main ; à la manette, les gâchettes et le manche gauche.
// Freiner une voiture arrêtée la fait reculer. Éteint, la voiture freine et reste garée.
class VehicleController extends Component {
    var maxSpeed: double = 30;              // en mètres par seconde : 30 font 108 kilomètres à l'heure
    var acceleration: double = 9;           // ce qu'elle gagne en une seconde, en mètres par seconde
    var braking: double = 12;               // et ce qu'elle perd en freinant, si les pneus tiennent
    var steerAngle: double = 35;            // de 0 à 60 : de combien ses roues se braquent, en degrés ; moins quand elle va vite
    var downforce: double = 0;              // de 0 à 60 : ce qui la plaque contre ce sur quoi elle roule, en mètres par seconde à chaque seconde ; 25 pour rouler sur les murs et au plafond
    var hasTractionControl: bool = true;    // empêche ses roues de patiner et de se bloquer ; sans lui, elle dérape plus
    var usesInput: bool = true;             // le joueur la conduit ; sinon, le jeu règle throttle, steering et handbrake
    var throttle: double = 0;               // de -1 à 1 : accélérer, ou freiner puis reculer
    var steering: double = 0;               // de -1 à 1 : vers la gauche, ou vers la droite
    var handbrake: bool = false;            // bloque les roues qui ne braquent pas
    private var wheelTurn: double = 0;      // où en est le volant, de -1 à 1
    private var gearNow: int = 1;
    private var revs: double = IDLE;

    // Sa vitesse vers l'avant, en mètres par seconde : négative quand elle recule.
    method(double) speed() {
        let b = entity().get<RigidBody>() ?? return 0;
        return -b.velocity.dot(entity().pose().back.unit());
    }

    // À quelle vitesse tourne son moteur, de 0 à 1 : de quoi régler la hauteur de son bruit. Il monte, puis redescend quand la boîte passe la vitesse suivante.
    method(double) engineSpeed() { return revs; }
    // La vitesse que la boîte a passée, de 1 à 5 ; 0 en marche arrière.
    method(int) gear() { return if (speed() < -0.5) 0 else gearNow; }

    // Ses roues, sur les objets que porte le sien.
    method(WheelCollider[]) wheels() {
        let found: WheelCollider[] = [];
        gather(entity(), found);
        return found;
    }
    private static method gather(e: Entity, to: WheelCollider[]) {
        for (let c in e.children()) {
            if (let w = c.get<WheelCollider>()) { if (w.isPlaying()) { to.push(w); } }
            gather(c, to);
        }
    }

    override method update(seconds: double) {
        if (usesInput) {
            let i = input();
            throttle = i.between(BRAKE, ACCELERATE);
            steering = i.side();
            handbrake = i.isDown(HANDBRAKE);
        }
        let mass = (if (world().forces is Rigid(r)) r.massOf(entity()) else null) ?? return;
        let all = wheels();
        if (!mass.isFree() || all.length == 0) { return; }
        let weight = 1 / mass.ease;
        let speed = speed();
        let gas = max(-1, min(1, throttle));
        let isBraking = gas * speed < 0 && abs(speed) > 1;
        let isResting = gas == 0 && abs(speed) < HOLD;

        // Ce qui la plaque vient de sa vitesse, et de ses roues qui touchent : en l'air, plus rien ne la tient.
        let hold = max(0, downforce) * min(1, mass.speedAt(mass.place).length() / max(0.1, maxSpeed * HOLDING)) * all.filter(w => w.isGrounded()).length / all.length;
        mass.pull = entity().pose().up.unit().times(-hold);

        let limit = if (handbrake) steerAngle else steerLimit(all, speed, hold);
        let want = max(-1, min(1, steering));
        wheelTurn += max(-seconds / HANDS, min(seconds / HANDS, want - wheelTurn));

        let driven = max(1, all.filter(w => w.isDriven).length);
        turnOver(all.filter(w => w.isDriven), gas, seconds);
        for (let w in all) {
            let radius = w.size();
            w.steerAngle = if (w.isSteering) wheelTurn * limit else 0;
            // Plus la roue approche de sa plus grande vitesse, moins le moteur pousse.
            let top = if (gas < 0) maxSpeed * REVERSE else maxSpeed;
            let part = max(0, min(1, (1 - w.speed() * (if (gas < 0) -1 else 1) / max(0.1, top)) * 4));
            let most = if (hasTractionControl) SAFE * w.traction(if (isBraking || gas == 0) speed < 0 else gas > 0) else 1e300;
            let push = gas * acceleration * weight / driven * part;
            w.motorTorque = if (w.isDriven && !isBraking) max(-most, min(most, push)) * radius else 0;
            let slow = (if (isBraking) abs(gas) * braking else if (isResting) braking else if (gas == 0) COAST else 0) * weight / all.length;
            w.brakeTorque = (if (handbrake && !w.isSteering) 3 * braking * weight / all.length else if (isResting) slow else min(most, slow)) * radius;
        }
    }

    // Fait tourner le moteur avec les roues qu'il entraîne, et change de vitesse. Ce n'est que pour l'oreille : la poussée n'en dépend pas.
    private method turnOver(driven: WheelCollider[], gas: double, seconds: double) {
        var fast = 0.0;
        for (let w in driven) { fast = max(fast, abs(w.speed())); }
        let top = (gear: int) => max(0.1, maxSpeed) * (0.1 + 0.9 * gear / GEARS);           // jusqu'où va chacune
        if (fast > top(gearNow) * 0.95 && gearNow < GEARS) { gearNow++; } else if (gearNow > 1 && fast < top(gearNow - 1) * 0.75) { gearNow--; }
        // Sans accélérer, il retombe un peu.
        let want = max(IDLE + 0.1 * abs(gas), min(fast / top(gearNow), 1) * (if (gas == 0) 0.85 else 1));
        revs += (want - revs) * min(1, seconds * REV);
    }

    // De combien braquer, au plus : au-delà de ce que les pneus peuvent suivre à cette vitesse, ils ne feraient que glisser.
    private method(double) steerLimit(all: WheelCollider[], speed: double, hold: double) {
        var front = -1e300;
        var back = 1e300;
        var grip = 0.0;
        let pose = entity().pose();
        for (let w in all) {
            let z = -w.entity().worldPosition().minus(pose.place).dot(pose.back.unit());
            front = max(front, z);
            back = min(back, z);
            grip += sqrt(w.friction * 0.6) / all.length;            // sur un sol ordinaire
        }
        let turn = degrees(atan2((front - back) * grip * max(1, world().gravity + hold), max(1e-6, speed * speed)));
        return min(steerAngle, turn + EXTRA);
    }
}
