// La partie : deux buts, un score de chaque côté, et trois minutes.
import engine;
import voiture;

// Un but : il prévient quand le ballon y est entré tout entier.
class Goal extends Component {
    var ball: Entity? = null;               // celui qui compte
    let scored: Signal = Signal { };        // il vient d'entrer

    override method touched(other: Entity) {
        if (other != ball) { return; }
        if (world().scene().get<Match>()?.burst() ?? true) { scored.send(); }
    }
}

// Les règles, portées par la scène : après un but, le ballon explose, puis chacun revient à sa place.
class Match extends Component {
    var ball: RigidBody? = null;
    var car: RigidBody? = null;
    var timer: Timer? = null;               // il attend pendant que l'on fête un but
    var explosion: string = "";             // le modèle à poser là où le ballon est entré : objets/but.prefab
    var blast: double = 18;                 // jusqu'où l'explosion repousse la voiture, en mètres
    var pause: double = 2.5;                // avant de remettre en jeu, en secondes
    private var ballHome: Vec3 = Vec3 { };
    private var carHome: Vec3 = Vec3 { };
    private var carTurn: Vec3 = Vec3 { };
    private var isWaiting: bool = false;

    override method start() {
        ballHome = ball?.entity().worldPosition() ?? ballHome;
        carHome = car?.entity().worldPosition() ?? carHome;
        carTurn = car?.entity().rotation ?? carTurn;
    }

    // Le ballon est dans un but ; false s'il a déjà explosé, ou si le temps est écoulé.
    method(bool) burst() {
        let b = ball ?? return false;
        if (isWaiting) { return false; }
        isWaiting = true;
        timer?.stop();
        let place = b.entity().worldPosition();
        if (explosion != "") { world().instantiate(explosion, place); }
        if (let c = car) {
            let way = c.entity().worldPosition().minus(place);
            let force = max(0, 1 - way.length() / blast);
            c.push(way.unit(vec(0, 1, 0)).plus(vec(0, 0.6, 0)).times(20 * force));
        }
        show(false);
        after(pause, () => { isWaiting = false; kickOff(); timer?.run(); });
        return true;
    }

    // Le ballon au milieu, et la voiture devant son but.
    method kickOff() {
        show(true);
        ball?.entity().moveTo(ballHome);
        car?.entity().moveTo(carHome);
        car?.entity().rotation = carTurn;
        for (let b in [ball, car]) { b?.velocity = vec(0, 0, 0); b?.angularVelocity = vec(0, 0, 0); }
        car?.entity().get<Turbo>()?.fill();
    }

    // Le ballon qui a explosé n'est plus là, jusqu'à ce qu'il revienne.
    private method show(isThere: bool) { for (let p in ball?.entity().all() ?? []) { if (p is Shape || p is RigidBody) { p.isActive = isThere; } } }

    override method update(seconds: double) { if (input().wasPressed("Recommencer")) { world().restart(); } }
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

// Le résultat, à la fin du temps, et le plus de buts jamais marqués : il se garde chez le joueur, même quand le jeu change de version.
class Result extends Component {
    var ours: Counter? = null;              // nos buts
    var theirs: Counter? = null;            // ceux que l'on a laissés entrer de l'autre côté
    var score: Label? = null;               // où les écrire
    var news: Label? = null;                // et ce qu'il faut en dire

    override method start() { entity().get<Counter>()?.set(best()); }

    method keep() {
        let count = round(ours?.value ?? 0);
        score?.write("${count} - ${round(theirs?.value ?? 0)}");
        if (count <= best()) { return; }
        world().saves.save("record", count);
        entity().get<Counter>()?.set(count);
        news?.write("Nouveau record !");
    }

    private method(int) best() { return world().saves.load<int>("record") ?? 0; }
}
