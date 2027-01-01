// Le ballon : ce que lui fait la voiture, le bruit de ses chocs, et sa marque au sol.
import engine;

// Une voiture qui le frappe l'envoie plus loin que ne le ferait un vrai choc, et un peu moins haut : il part là où l'on vise.
class Ball extends Component {
    var car: RigidBody? = null;             // celle qui joue
    var punch: double = 0.45;               // de 0 à 1 : ce qu'elle ajoute, par rapport à la vitesse du choc
    var lift: double = 0.4;                 // de 0 à 1 : ce qui reste de ce qui l'envoie vers le haut, pour qu'il ne passe pas toujours au-dessus du but
    var maxSpeed: double = 65;              // en mètres par seconde
    private var mine: Vec3 = Vec3 { };      // leurs vitesses avant le choc
    private var hers: Vec3 = Vec3 { };

    override method update(seconds: double) {
        let b = entity().get<RigidBody>() ?? return;
        if (b.velocity.length() > maxSpeed) { b.velocity = b.velocity.unit().times(maxSpeed); }
        mine = b.velocity;
        hers = car?.velocity ?? hers;
    }

    override method touched(other: Entity) {
        let c = car ?? return;
        if (other != c.entity()) { return; }
        let way = entity().worldPosition().minus(other.worldPosition());
        let hit = max(0, hers.minus(mine).dot(way.unit()));
        let kick = vec(way.x, way.y * lift, way.z).unit().times(hit * punch);
        if (let b = entity().get<RigidBody>()) { b.velocity = vec(b.velocity.x, mine.y + (b.velocity.y - mine.y) * lift, b.velocity.z).plus(kick); }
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
        let force = min(1, hit / 25);
        playSound(file, 0.2 + 0.8 * force, 150, 1.5 - 0.7 * force + random() * 0.15);
    }
}

// Une marque au sol sous ce qui vole : on sait ainsi où il va retomber. Elle est plus large quand il est haut.
class GroundMark extends Component {
    var target: Entity? = null;
    var size: double = 3;                   // quand il est posé, en mètres

    override method update(seconds: double) {
        let p = target?.worldPosition() ?? return;
        let wide = size * (1 + max(0, p.y - size / 2) / 15);
        entity().position = vec(p.x, 0.03, p.z);
        entity().scale = vec(wide, 1, wide);
    }
}
