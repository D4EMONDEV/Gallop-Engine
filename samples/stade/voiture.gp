// La voiture : son turbo, son bruit, ses pneus, et de quoi la remettre sur ses roues.
import engine;

// Tant que l'on appuie sur « Turbo », il pousse la voiture. Son réservoir se remplit tout seul.
class Turbo extends Component {
    var power: double = 15;                 // ce que la voiture gagne en une seconde, en mètres par seconde
    var maxSpeed: double = 36;              // au-delà, il ne pousse plus, en mètres par seconde
    var tank: double = 3;                   // combien de temps il dure, en secondes
    var refill: double = 0.6;               // de 0 à 1 : ce qui en revient chaque seconde où il ne sert pas, en secondes
    var flames: ParticleSystem? = null;     // ce qui sort des pots, avec ce que portent ses enfants
    var sound: AudioSource? = null;
    private var charge: double = 1;
    private var isBurning: bool = false;

    // Ce qui reste dans son réservoir, de 0 à 1.
    method(double) level() { return charge; }
    method fill() { charge = 1; }

    override method update(seconds: double) {
        let car = entity().get<RigidBody>() ?? return;
        // Vide, il attend que l'on relâche.
        let wants = input().isDown("Turbo") && charge > 0 && (isBurning || input().wasPressed("Turbo"));
        charge = limit(charge + (if (wants) -seconds else seconds * refill) / max(0.1, tank), 0, 1);
        let ahead = entity().pose().back.unit().times(-1);
        if (wants && car.velocity.dot(ahead) < maxSpeed) { car.push(ahead.times(power * seconds)); }
        if (wants == isBurning) { return; }
        isBurning = wants;
        if (wants) { flames?.play(); sound?.play(); } else { flames?.stop(); sound?.stop(); }
    }
}

// Montre ce qui reste du turbo dans la barre du même objet.
class TurboGauge extends Component {
    var turbo: Turbo? = null;

    override method update(seconds: double) { entity().get<ProgressBar>()?.set(turbo?.level() ?? 0); }
}

// Une voiture sur le toit ou sur le flanc se retourne d'un bond, après un instant.
class Upright extends Component {
    var delay: double = 0.7;                // en secondes
    var hop: double = 4.5;                  // à quelle vitesse elle saute, en mètres par seconde
    private var lost: double = 0;

    override method update(seconds: double) {
        let car = entity().get<RigidBody>() ?? return;
        let up = entity().pose().up.unit();
        let isStuck = up.y < 0.6 && car.velocity.length() < 2 && entity().worldPosition().y < 3;
        lost = if (isStuck) lost + seconds else 0;
        if (lost < delay) { return; }
        lost = 0;
        // Le temps du bond suffit à revenir droit : autour de l'axe le plus court, ou de sa longueur si elle est tout à fait à l'envers.
        let axis = if (up.y < -0.95) entity().pose().back.unit() else up.cross(vec(0, 1, 0)).unit();
        let time = 2 * hop / max(1, world().gravity);
        car.velocity = vec(car.velocity.x, hop, car.velocity.z);
        car.angularVelocity = axis.times(up.angle(vec(0, 1, 0)) / time);
    }
}

// Le bruit du moteur, dans le haut-parleur du même objet : il monte avec le régime, et retombe à chaque vitesse que passe la boîte.
class EngineSound extends Component {
    var car: VehicleController? = null;
    var low: double = 0.6;                  // de 0.1 à 4 : sa hauteur quand la voiture attend
    var high: double = 2.4;                 // de 0.1 à 4 : et quand le moteur tourne au plus vite

    override method update(seconds: double) {
        let c = car ?? return;
        let s = entity().get<AudioSource>() ?? return;
        s.pitch = low + (high - low) * c.engineSpeed();
        s.volume = 0.25 + 0.25 * abs(c.throttle);
    }
}

// Les pneus qui glissent crissent et fument.
class Skid extends Component {
    var car: VehicleController? = null;
    var from: double = 3;                   // à partir de quelle glissade, en mètres par seconde
    var rate: double = 30;                  // combien de bouffées par seconde, pour chaque roue
    private var owed: double = 0;

    override method update(seconds: double) {
        var most = 0.0;
        owed += rate * seconds;
        let count = int(owed);
        owed -= count;
        for (let w in car?.wheels() ?? []) {
            let slip = if (w.isGrounded()) w.slip() else 0;
            most = max(most, slip);
            if (slip > from) { entity().get<ParticleSystem>()?.emit(count, w.entity().worldPosition()); }
        }
        // Le bruit vient et s'en va peu à peu.
        if (let s = entity().get<AudioSource>()) {
            let want = limit((most - from) / 8, 0, 1) * 0.5;
            s.volume += (want - s.volume) * min(1, seconds * 10);
            s.pitch = 1 + min(0.3, most / 60);
        }
    }
}

// Montre la vitesse d'une voiture dans le compteur du même objet.
class Speedometer extends Component {
    var car: RigidBody? = null;

    override method update(seconds: double) { entity().get<Counter>()?.set((car?.velocity ?? vec(0, 0, 0)).length() * 3.6); }
}
