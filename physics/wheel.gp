// Une roue et sa suspension. À chaque pas, on la fait descendre tout entière jusqu'à ce qu'elle touche le sol ; puis, à chaque petit pas du calcul, un ressort
// porte la voiture, une butée l'arrête, et le pneu accroche : ce que demandent le moteur, les freins et le volant passe par là.
import asset.files;
import maths.space;
import physics.gap;
import physics.piece;
import physics.rigid;
import physics.solver;
import scene;
import vehicle;

private let STEEPEST = 0.15;                // ce qui repousse plus de côté que cela est un mur, et non un sol
private let LEAN = 0.4;                     // de combien, au plus, il repousse de côté
private let STEP = 0.1;                     // et s'il y a une marche, à partir de quand on y regarde
private let NEAR = 0.02;
private let HEFT = 1.0 / 60;                // ce que pèse une roue, par rapport à sa voiture
private let ROLLING = 0.012;                // ce que le sol lui prend, même sans frein
private let PARKED = 12.0;                  // ce que freine une voiture garée, en mètres par seconde à chaque seconde
private let HANG = 3.0;                     // à quelle vitesse elle retombe quand plus rien ne la porte, en mètres par seconde
private let USUAL = 0.35;                   // le rayon d'une roue dont on ne voit rien

// Le rayon d'une roue qui n'a pas encore tourné : celui qu'on lui a donné, sinon la moitié de la hauteur de ce qu'elle montre. `up` : le haut de la voiture.
method(double) radiusOf(w: WheelCollider, up: Vec3, files: Files) {
    if (w.radius > 0) { return w.radius; }
    let e = w.entity();
    if (let r = seen(e, up, files)) { return r; }
    for (let c in e.children()) { if (let r = seen(c, up, files)) { return r; } }
    return USUAL;
}
private method(double?) seen(e: Entity, up: Vec3, files: Files) {
    var size = vec(1, 1, 1);
    if (let f = e.get<Model>()) { let m = files.model(f.file) ?? return null; size = vec(m.width, m.height, m.depth); }
    else if (e.get<Shape>() == null) { return null; }
    let p = e.pose();
    return max(0.01, (abs(p.right.dot(up)) * size.x + abs(p.up.dot(up)) * size.y + abs(p.back.dot(up)) * size.z) / 2);
}

class Roller extends Link {
    let wheel: WheelCollider;
    let whole: Thing;                       // la voiture
    var radius: double = USUAL;
    var ground: Piece? = null;              // ce qu'elle a dessous
    var isDown: bool = false;               // elle porte
    var spin: double = 0;                   // à quelle vitesse elle tourne, en radians par seconde ; positive vers l'avant
    var slip: double = 0;
    private var skid: double = 0;           // de combien son bord va plus vite que le sol
    var count: int = 1;                     // combien de roues portent la voiture
    var age: int = -1;                      // le dernier pas où l'on a cherché le sol

    // Sa place dans la scène, et où on l'a mise.
    private var rest: Vec3 = Vec3 { };
    private var restTurn: Vec3 = Vec3 { };
    private var placed: Vec3 = Vec3 { };
    private var placedTurn: Vec3 = Vec3 { };
    // Les mêmes, vues de la voiture.
    private var anchor: Vec3 = Vec3 { };
    private var own: Turn = Turn { };
    private var holder: Turn = Turn { };

    private let disc: Core = Core { };
    private let nobody: Mass = Mass { };
    private var up: Vec3 = Vec3 { };
    private var middle: Vec3 = Vec3 { };
    private var axle: Vec3 = Vec3 { };
    private var travel: double = 0;         // de combien elle peut monter,
    private var droop: double = 0;          // et descendre
    private var sag: double = 0;            // de combien le poids de la voiture tasse son ressort
    private var lift: double = 0;           // de combien elle est au-dessus de sa place, au début du pas
    private var shown: double = 0;          // et là où on la montre
    private var turned: double = 0;         // où elle en est de son tour, en degrés

    // Où elle touche, vers où le sol la repousse, et ses deux directions : devant, et sur le côté.
    private var place: Vec3 = Vec3 { };
    private var side: Vec3 = Vec3 { };
    private var ahead: Vec3 = Vec3 { };
    private var across: Vec3 = Vec3 { };
    private var levelA: Vec3 = Vec3 { };    // le bras de levier du sol, et celui de la voiture
    private var levelB: Vec3 = Vec3 { };
    private var grip: double = 0;
    private var inertia: double = 1;
    private var torque: double = 0;
    private var brake: double = 0;
    private var steered: double = 0;
    private var easeUp: double = 0;
    private var easeAhead: double = 0;
    private var easeAcross: double = 0;
    private var stiff: double = 0;          // le ressort,
    private var damp: double = 0;
    private var pull: double = 0;           // et le même pour un petit pas
    private var slack: double = 0;
    private var stop: Spring = Spring { pull: 0, mass: 0, slack: 0 };
    // Ce qui a suffi au petit pas d'avant.
    private var held: double = 0;
    private var stopped: double = 0;
    private var driven: double = 0;
    private var guided: double = 0;
    private var braked: double = 0;

    // Ce qu'elle porte, en newtons.
    method(double) load() { return if (isDown) (held + stopped) / LITTLE else 0; }
    // Ce que son pneu peut encore donner vers l'avant, ou vers l'arrière : le virage lui prend le reste, et presque rien s'il patine déjà.
    method(double) traction(isAhead: bool) {
        if (!isDown) { return 0; }
        let most = grip * (held + stopped);
        let over = (if (isAhead) skid else -skid) - 0.3;
        return sqrt(max(0.02 * most * most, most * most - guided * guided)) / LITTLE * max(0, min(1, 1 - over));
    }

    override method(Mass) first() { return if (isNear()) ground?.mass ?? nobody else nobody; }
    override method(Mass) second() { return whole.mass; }
    private method(bool) isNear() { return ground != null; }

    // Retient sa place dans la scène.
    method settle(files: Files) {
        let e = wheel.entity();
        rest = e.position;
        restTurn = e.rotation;
        placed = rest;
        placedTurn = restTurn;
        measure(files);
    }

    // Ce que l'on ne recalcule que si elle a changé : où elle est par rapport à la voiture, et son rayon.
    private method measure(files: Files) {
        let e = wheel.entity();
        let back = turnOfEntity(whole.entity).back();
        let h = e.parent();
        let at = if (h == null) rest else h.pose().point(rest);
        anchor = back.apply(at.minus(whole.entity.worldPosition()));
        holder = if (h == null) Turn { } else turnOfEntity(h).then(back);
        own = turnBy(restTurn).then(holder);
        radius = radiusOf(wheel, back.back().apply(vec(0, 1, 0)), files);
    }

    // La remet à sa place : elle ne sert plus.
    method release() {
        let e = wheel.entity();
        if (e.position == placed) { e.position = rest; }
        if (e.rotation == placedTurn) { e.rotation = restTurn; }
    }

    // Éteindre la conduite gare la voiture : ses roues ne gardent pas ce qu'elle leur demandait.
    private method(bool) isParked() { return if (let d = whole.entity.get<VehicleController>()) !d.isPlaying() else false; }

    // Une voiture endormie s'éveille si l'on accélère, si l'on tourne le volant, ou si le sol bouge.
    method(bool) hasToWake() {
        if (!whole.mass.isAsleep) { return false; }
        if (wheel.motorTorque != 0 && !isParked() || wheel.steerAngle != steered) { return true; }
        let g = ground ?? return false;
        return g.mass.isMoving || g.mass.isFree() && !g.mass.isAsleep;
    }

    // Cherche le sol.
    method seek(rigid: Rigid, seconds: double) {
        let e = wheel.entity();
        if (e.position != placed || e.rotation != placedTurn) { settle(rigid.files); }          // le jeu l'a déplacée
        if (wheel.radius > 0) { radius = wheel.radius; }
        let m = whole.mass;
        up = whole.worldTurn.apply(vec(0, 1, 0));
        middle = whole.world.plus(whole.worldTurn.apply(anchor));
        axle = whole.worldTurn.apply(turnAround(vec(0, 1, 0), -wheel.steerAngle).apply(vec(1, 0, 0)));
        let often = 2 * PI * max(0.1, wheel.stiffness);
        sag = wheel.sag() * max(0, m.gravity);
        travel = max(0, wheel.suspensionDistance);
        droop = min(sag, travel);
        // Ce qu'elle porte : sa part de la voiture.
        let load = 1 / (m.ease * count);
        stiff = load * often * often;
        damp = 2 * max(0, wheel.damping) * often * load;
        inertia = 0.5 * HEFT / m.ease * radius * radius;
        let isParked = isParked();
        torque = if (isParked) 0 else wheel.motorTorque;
        steered = wheel.steerAngle;
        brake = if (isParked) PARKED * load * radius else max(0, wheel.brakeTorque);

        let top = travel + radius / 2;
        let start = middle.plus(up.times(top));
        disc.isRound = true;
        disc.low = start;
        disc.high = start;
        disc.axis = axle;
        // Un pneu au bord arrondi : on sait ainsi toujours vers où le sol repousse, même sur une arête.
        let edge = 0.2 * radius;
        disc.lowRadius = radius - edge;
        disc.highRadius = radius - edge;
        let fall = max(0, -m.speedAt(middle).dot(up)) * seconds;
        let hit = rigid.cast(disc, Vec3 { }, edge, up.times(-1), top + droop + fall + NEAR, m, false);
        if (hit == null || hit.side.dot(up) < STEEPEST) {
            ground = null;
            held = 0; stopped = 0; driven = 0; guided = 0;
            return;
        }
        let isLanding = ground == null;
        ground = hit.piece;
        place = hit.place;
        side = hit.side;
        // Sur l'arête d'une marche, le sol repousse autant en arrière que vers le haut, mais pour un instant seulement, le temps d'y monter : à la durée d'un pas,
        // la voiture s'y cognerait comme à un mur. C'est donc le dessus de la marche qui compte.
        var flat = side.along(up);
        if (flat.length() > STEP) {
            let over = place.minus(flat.unit().times(0.03)).plus(up.times(0.06));
            if (let top = rigid.sweep([over], 0.01, up.times(-1), 0.1, m, false)) { if (top.side.dot(up) > side.dot(up)) { side = top.side; flat = side.along(up); } }
        }
        if (flat.length() > LEAN) { side = up.times(sqrt(1 - LEAN * LEAN)).plus(flat.unit().times(LEAN)); }
        lift = top - hit.far;
        if (isLanding) { held = max(0, stiff * (lift + sag)) * LITTLE; }              // son ressort pousse aussitôt
        ahead = side.cross(axle).unit();
        across = ahead.cross(side);
        grip = sqrt(max(0, wheel.friction) * hit.piece.grip);
    }

    override method prepare(h: double) {
        let a = first();
        let b = whole.mass;
        levelA = place.minus(a.place);
        levelB = place.minus(b.place);
        let along = (way: Vec3) => a.ease + b.ease + a.yielding(levelA.cross(way)) + b.yielding(levelB.cross(way));
        easeUp = along(side);
        easeAhead = along(ahead) + radius * radius / inertia;
        easeAcross = along(across);
        pull = stiff / (damp + h * stiff);
        slack = 1 / (h * (damp + h * stiff));
        stop = spring(min(60, 0.5 / h), 10, h);
    }

    override method warm(h: double) {
        spin += torque * h / inertia;
        spin += braked / inertia;
        if (ground == null) { return; }
        press(side.times(held + stopped).plus(ahead.times(driven)).plus(across.times(guided)));
        spin -= driven * radius / inertia;
    }

    private method press(way: Vec3) {
        whole.mass.push(way, place);
        if (let g = ground) { if (g.mass.isFree()) { g.mass.push(way.times(-1), place); } }
    }

    // De combien la voiture s'est éloignée du sol depuis le début du pas, et à quelle vitesse elle le fait.
    private method(double) gone() {
        let b = whole.mass;
        var d = vec(b.dx, b.dy, b.dz).plus(vec(b.ax, b.ay, b.az).cross(levelB));
        if (let g = ground) { let a = g.mass; d = d.minus(vec(a.dx, a.dy, a.dz).plus(vec(a.ax, a.ay, a.az).cross(levelA))); }
        return d.dot(side);
    }
    private method(Vec3) speed() {
        let v = whole.mass.speedAt(place);
        return if (let g = ground) v.minus(g.mass.speedAt(place)) else v;
    }

    override method solve(h: double, isFirm: bool) {
        // Le frein, et ce que prend le sol.
        let most = brake * h + ROLLING * (held + stopped) * radius;
        let before = braked;
        braked = max(-most, min(most, before - spin * inertia));
        spin += (braked - before) / inertia;
        if (ground == null) { return; }

        // Le pneu : il accroche dans les deux directions à la fois, et glisse dès que l'une ou l'autre en demande trop.
        let v = speed();
        let su = v.dot(ahead) - spin * radius;
        let sv = v.dot(across);
        var u = driven - su / easeAhead;
        var s = guided - sv / easeAcross;
        let limit = grip * (held + stopped);
        skid = -su;
        slip = 0;
        if (u * u + s * s > limit * limit) {
            // Il glisse : ce qu'il donne encore va contre le sens où il glisse. La roue est bien plus légère que la voiture, et ce qu'il faudrait dans chaque
            // direction ne dit pas lequel : bloquée par son frein, elle tiendrait de côté comme si elle roulait.
            u = driven - su / easeAhead;
            s = guided - sv / easeAhead;
            let k = limit / max(1e-12, sqrt(u * u + s * s));
            u *= k;
            s *= k;
            slip = sqrt(su * su + sv * sv);
        }
        let du = u - driven;
        press(ahead.times(du).plus(across.times(s - guided)));
        spin -= du * radius / inertia;
        driven = u;
        guided = s;

        // Le ressort ; puis la butée, quand il est tassé à fond.
        let now = lift - gone();
        if (isFirm) {
            let old = held;
            held = if (now < -droop) 0 else max(0, old - (speed().dot(side) - pull * (now + sag) + slack * old) / (easeUp + slack));
            press(side.times(held - old));
        }
        let gap = travel - now;
        let bias = if (gap > 0) gap / h else if (isFirm) max(stop.pull * gap, -3) else 0;
        let isSoft = gap <= 0 && isFirm;
        let old = stopped;
        stopped = max(0, old - (speed().dot(side) + bias) / easeUp * (if (isSoft) stop.mass else 1) - (if (isSoft) stop.slack * old else 0));
        press(side.times(stopped - old));
    }

    // Une fois la voiture à sa nouvelle place : met la roue dessous.
    method show(seconds: double) {
        let now = if (ground == null) -1e300 else lift - gone();
        isDown = ground != null && now > -droop;
        if (!isDown) { slip = 0; skid = 0; }
        shown = if (isDown) min(travel, now) else max(-droop, shown - HANG * seconds);
        turned = (turned + degrees(spin * seconds)) % 360;
        let e = wheel.entity();
        let at = whole.world.plus(whole.worldTurn.apply(anchor.plus(vec(0, shown, 0))));
        e.moveTo(at);
        e.rotation = own.then(turnAround(vec(1, 0, 0), -turned)).then(turnAround(vec(0, 1, 0), -wheel.steerAngle)).then(holder.back()).angles();
        placed = e.position;
        placedTurn = e.rotation;
    }
}
