// La caméra qui suit la voiture, partout où elle roule : au sol, sur les murs et au plafond.
import engine;

class ChaseCamera extends Component {
    var car: VehicleController? = null;     // celle qu'elle suit
    var ball: Entity? = null;               // ce qu'elle garde en vue, si le joueur le veut
    var distance: double = 5.5;             // de 3 à 12 : en mètres, derrière elle
    var height: double = 1.9;               // de 0.5 à 5 : en mètres, au-dessus d'elle
    var lean: double = 0.45;                // de 0 à 2 : de combien elle penche avec la voiture sur un mur ; 0 garde le ciel en haut
    var speed: double = 7;                  // de 1 à 20 : plus c'est fort, plus vite elle se remet derrière
    var fieldOfView: double = 72;           // en degrés ; un peu plus à pleine vitesse
    var watchesBall: bool = true;           // elle regarde le ballon plutôt que devant la voiture ; « Caméra du ballon » en change
    private var way: Vec3? = null;          // vers où elle regarde,
    private var behind: Vec3? = null;       // ce qu'il y a devant elle quand elle est derrière la voiture,
    private var top: Vec3 = Vec3 { y: 1 };  // et ce qu'elle tient pour le haut de la voiture

    // Le curseur des options l'appelle, et dit au début ce que le joueur avait choisi.
    method moveBack(meters: double) { distance = meters; }

    override method update(seconds: double) {
        let c = car ?? return;
        if (input().wasPressed("Caméra du ballon")) { watchesBall = !watchesBall; }
        let pose = c.entity().pose();
        let at = c.entity().worldPosition();
        let ahead = pose.back.unit().times(-1);
        var wanted = if (c.speed() < -2 && !watchesBall) ahead.times(-1) else ahead;        // en marche arrière, elle regarde où l'on va
        if (watchesBall && let b = ball) { wanted = b.worldPosition().minus(at.plus(top.times(height))).unit(wanted); }
        // Les roues en l'air, la voiture peut tourner sur elle-même : la caméra n'en fait pas autant.
        let isHeld = c.wheels().any(w => w.isGrounded());
        let soon = speed * seconds;
        top = toward(top, if (isHeld) pose.up.unit() else vec(0, 1, 0), soon);
        let now = toward(way ?? wanted, wanted, if (isHeld || watchesBall) soon else soon * 0.25);
        way = now;
        // Un ballon plus haut qu'elle ne fait pas passer la caméra sous le sol : elle reste derrière la voiture, à plat.
        let flat = now.minus(top.times(max(0, now.dot(top))));
        let to = if (flat.length() > 0.2) flat.unit() else behind ?? ahead;
        let from = toward(behind ?? to, to, soon);
        behind = from;

        // Derrière et au-dessus, sans entrer dans un mur.
        let middle = at.plus(top.times(0.6));
        let back = from.times(-distance).plus(top.times(height - 0.6));
        let far = back.length();
        let hit = world().ray(middle, back, far + 0.4);
        let isFree = hit == null || hit.entity == ball || hit.entity == c.entity();
        let place = middle.plus(back.unit().times(if (isFree) far else max(0.5, (hit?.distance ?? far) - 0.4)));

        // Elle vise un peu au-dessus de la voiture, pour voir devant elle ; mais un ballon très haut ne la lui fait pas perdre de vue.
        var look = now.times(distance + 6).plus(top.times(height * 0.35)).plus(at.minus(place).times(0.35)).unit(now);
        let hers = at.plus(top.times(0.5)).minus(place).unit(now);
        let aside = acos(limit(look.dot(hers), -1, 1));
        let most = radians(fieldOfView * 0.36);
        if (aside > most) { look = hers.times(sin(aside - most)).plus(look.times(sin(most))).unit(hers); }
        let up = vec(0, 1, 0).plus(top.times(lean)).along(look).unit(top);
        entity().moveTo(place);
        entity().rotation = turnOf(look.cross(up), up, look.times(-1));
        if (let eye = entity().get<Camera>()) { eye.fieldOfView = follow(eye.fieldOfView, fieldOfView + 10 * limit(abs(c.speed()) / 36, 0, 1), 4, seconds); }
    }

    // Tourne cette direction vers celle-là : vite au début, puis doucement. Pour un demi-tour, par le côté plutôt que par le haut.
    private static method(Vec3) toward(from: Vec3, to: Vec3, soon: double) {
        let angle = acos(limit(from.dot(to), -1, 1));
        if (angle < 0.001) { return to; }
        let turn = from.cross(to);
        let isBack = angle > 2.4 && abs(from.y) < 0.9;
        let axis = if (isBack) vec(0, if (turn.y < 0) -1 else 1, 0) else turn.unit(vec(1, 0, 0));
        let part = angle * (1 - exp(-soon));
        return from.times(cos(part)).plus(axis.cross(from).times(sin(part))).unit(to);
    }
}
