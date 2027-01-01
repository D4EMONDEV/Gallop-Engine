// Un terrain pour conduire : un tremplin, un pont, des bosses, des caisses, un turbo, et un gros ballon à pousser dans le but en deux minutes.
import engine;

// Une caméra qui suit une voiture, derrière elle et un peu plus haut.
class Follow extends Component {
    var car: VehicleController? = null;     // celle qu'elle suit
    var distance: double = 7;               // en mètres, derrière elle
    var height: double = 2.6;               // en mètres, au-dessus d'elle
    var speed: double = 5;                  // de 1 à 20 : plus c'est fort, plus vite elle se remet derrière
    private var yaw: double? = null;

    // Le curseur des options l'appelle, et dit au début ce que le joueur avait choisi.
    method moveBack(meters: double) { distance = meters; }

    override method update(seconds: double) {
        let e = car?.entity() ?? return;
        let back = e.pose().back;
        let want = degrees(atan2(back.x, back.z));
        let from = yaw ?? want;
        let now = from + shortAngle(want - from) * (1 - exp(-speed * seconds));
        yaw = now;
        let above = e.worldPosition().plus(vec(0, height, 0));
        let way = facing(now, 0).times(-1);
        // Un mur derrière la voiture : elle se rapproche.
        let far = max(1, (world().ray(above, way, distance + 0.5)?.distance ?? distance + 0.5) - 0.5);
        entity().position = above.plus(way.times(far));
        entity().rotation = vec(-degrees(atan2(height - 1, far)), now, 0);
    }
}

// Tant que l'on appuie sur « Turbo », il pousse la voiture. Son réservoir se remplit tout seul.
class Turbo extends Component {
    var power: double = 16;                 // ce que la voiture gagne en une seconde, en mètres par seconde
    var maxSpeed: double = 50;              // au-delà, il ne pousse plus, en mètres par seconde
    var tank: double = 2.5;                 // combien de temps il dure, en secondes
    var refill: double = 0.5;               // de 0 à 1 : ce qui en revient chaque seconde où il ne sert pas, en secondes
    var flames: ParticleSystem? = null;     // ce qui sort des pots, avec ce que portent ses enfants
    var sound: AudioSource? = null;
    private var charge: double = 1;
    private var isBurning: bool = false;

    // Ce qui reste dans son réservoir, de 0 à 1.
    method(double) level() { return charge; }

    override method update(seconds: double) {
        let car = entity().get<RigidBody>() ?? return;
        // Vide, il attend que l'on relâche.
        let wants = input().isDown("Turbo") && charge > 0 && (isBurning || input().wasPressed("Turbo"));
        charge = max(0, min(1, charge + (if (wants) -seconds else seconds * refill) / max(0.1, tank)));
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

// Le bruit du moteur, dans le haut-parleur du même objet : il monte avec le régime, et retombe à chaque vitesse que passe la boîte.
class EngineSound extends Component {
    var car: VehicleController? = null;
    var low: double = 0.5;                  // de 0.1 à 4 : sa hauteur quand la voiture attend
    var high: double = 2.2;                 // de 0.1 à 4 : et quand le moteur tourne au plus vite

    override method update(seconds: double) {
        let c = car ?? return;
        let s = entity().get<AudioSource>() ?? return;
        s.pitch = low + (high - low) * c.engineSpeed();
        s.volume = 0.3 + 0.3 * abs(c.throttle);
    }
}

// Les pneus qui glissent crissent et fument.
class Skid extends Component {
    var car: VehicleController? = null;
    var from: double = 3;                   // à partir de quelle glissade, en mètres par seconde
    var rate: double = 40;                  // combien de bouffées par seconde, pour chaque roue
    private var owed: double = 0;

    override method update(seconds: double) {
        var most = 0.0;
        owed += rate * seconds;
        let count = int(owed);
        owed -= count;
        for (let w in car?.wheels() ?? []) {
            let slip = if (w.isGrounded()) w.slip() else 0;
            most = max(most, slip);
            if (slip > from) { entity().get<ParticleSystem>()?.emit(count, w.entity().worldPosition().minus(vec(0, w.size(), 0))); }
        }
        // Le bruit vient et s'en va peu à peu.
        if (let s = entity().get<AudioSource>()) {
            let want = max(0, min(1, (most - from) / 8)) * 0.6;
            s.volume += (want - s.volume) * min(1, seconds * 10);
            s.pitch = 0.9 + min(0.3, most / 60);
        }
    }
}

// Ce qui cogne fait du bruit : plus fort et plus grave quand le choc est rude.
class Thud extends Component {
    var file: string = "";                  // sons/choc.ogg
    var least: double = 2;                  // le plus petit choc qui s'entend, en mètres par seconde
    private var before: Vec3? = null;
    private var rest: double = 0;

    override method update(seconds: double) {
        let now = entity().get<RigidBody>()?.velocity ?? return;
        let hit = now.minus(before ?? now).length();
        before = now;
        rest -= seconds;
        if (hit < least || rest > 0) { return; }
        rest = 0.12;
        let force = min(1, hit / 20);
        playSound(file, 0.25 + 0.75 * force, 120, 1.5 - 0.7 * force + random() * 0.15);
    }
}

// Une lumière qui s'éteint toute seule.
class Flash extends Component {
    var duration: double = 0.6;             // en secondes
    private var full: double? = null;
    private var time: double = 0;

    override method update(seconds: double) {
        let light = entity().get<Light>() ?? return;
        full = full ?? light.intensity;
        time += seconds;
        let k = max(0, 1 - time / max(0.01, duration));
        light.intensity = (full ?? 0) * k * k;
    }
}

// Un but : le ballon qui y entre compte et explose, puis revient au milieu du terrain.
class Goal extends Component {
    var ball: Entity? = null;               // celui qui compte
    var explosion: string = "";             // le modèle à poser là où il est entré : objets/but.prefab
    var blast: double = 14;                 // jusqu'où l'explosion repousse ce qui traîne, en mètres
    let scored: Signal = Signal { };        // il vient d'entrer
    private var home: Vec3 = Vec3 { };
    private var isWaiting: bool = false;

    override method start() { home = ball?.worldPosition() ?? home; }

    override method touched(other: Entity) {
        if (other != ball || isWaiting) { return; }
        isWaiting = true;
        explode(other.worldPosition());
        show(false);
        scored.send();
        after(2, () => {
            isWaiting = false;
            ball?.moveTo(home);
            show(true);
            if (let b = ball?.get<RigidBody>()) { b.velocity = vec(0, 0, 0); b.angularVelocity = vec(0, 0, 0); }
        });
    }

    private method explode(place: Vec3) {
        if (explosion != "") { world().instantiate(explosion, place); }
        for (let e in world().near(place, blast)) {
            let b = e.get<RigidBody>() ?? continue;
            let way = e.worldPosition().minus(place);
            let force = max(0, 1 - way.length() / blast);
            if (e != ball) { b.push(way.unit(vec(0, 1, 0)).plus(vec(0, 0.5, 0)).times(16 * force)); }
        }
    }

    // Le ballon qui a explosé n'est plus là, jusqu'à ce qu'il revienne.
    private method show(isThere: bool) { for (let p in ball?.all() ?? []) { if (p is Shape || p is RigidBody) { p.isActive = isThere; } } }
}

// Montre la vitesse d'une voiture dans le compteur du même objet.
class Speedometer extends Component {
    var car: VehicleController? = null;     // celle que l'on conduit

    override method update(seconds: double) {
        entity().get<Counter>()?.set(abs(car?.speed() ?? 0) * 3.6);
        if (input().wasPressed("Recommencer")) { world().restart(); }
    }
}

// Le plus de buts jamais marqués, dans le compteur du même objet. Il se garde chez le joueur, même quand le jeu change de version.
class Record extends Component {
    var goals: Counter? = null;             // ceux de cette partie
    var news: Label? = null;                // ce qui s'écrit quand il est battu

    override method start() { entity().get<Counter>()?.set(best()); }

    // À la fin du temps.
    method keep() {
        let count = round(goals?.value ?? 0);
        if (count <= best()) { return; }
        world().saves.save("record", count);
        entity().get<Counter>()?.set(count);
        news?.write("Nouveau record !");
    }

    private method(int) best() { return world().saves.load<int>("record") ?? 0; }
}
