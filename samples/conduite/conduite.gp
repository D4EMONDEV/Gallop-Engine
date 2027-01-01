// Un terrain pour conduire : un tremplin, un pont, des bosses, des caisses, et un gros ballon à pousser dans le but en deux minutes.
import engine;

// Une caméra qui suit une voiture, derrière elle et un peu plus haut.
class Follow extends Component {
    var car: VehicleController? = null;     // celle qu'elle suit
    var distance: double = 7;               // en mètres, derrière elle
    var height: double = 2.6;               // en mètres, au-dessus d'elle
    var speed: double = 5;                  // de 1 à 20 : plus c'est fort, plus vite elle se remet derrière
    private var yaw: double? = null;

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

// Un but : le ballon qui y entre compte, puis revient au milieu du terrain.
class Goal extends Component {
    var ball: Entity? = null;               // celui qui compte
    let scored: Signal = Signal { };        // il vient d'entrer
    private var home: Vec3 = Vec3 { };
    private var isWaiting: bool = false;

    override method start() { home = ball?.worldPosition() ?? home; }

    override method touched(other: Entity) {
        if (other != ball || isWaiting) { return; }
        scored.send();
        isWaiting = true;
        after(1.5, () => {
            isWaiting = false;
            ball?.moveTo(home);
            if (let b = ball?.get<RigidBody>()) { b.velocity = vec(0, 0, 0); b.angularVelocity = vec(0, 0, 0); }
        });
    }
}

// Montre la vitesse d'une voiture dans le compteur du même objet.
class Speedometer extends Component {
    var car: VehicleController? = null;     // celle que l'on conduit

    override method update(seconds: double) {
        entity().get<Counter>()?.set(abs(car?.speed() ?? 0) * 3.6);
        if (input().wasPressed("Recommencer")) { world().restart(); }
    }
}
