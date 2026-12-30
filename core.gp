// Les calculs dont tout le reste se sert : des vecteurs, des angles, la place d'un objet et ce que voit une caméra.
//
//     import engine.core;
//
//     let there = vec(0, 1, -3).plus(facing(90, 0).times(2));
//
// x va vers la droite, y vers le haut, et z vers nous. Les longueurs sont en mètres, les angles en degrés.

// Ce qui empêche le moteur de continuer : un fichier introuvable, une carte graphique trop ancienne... `message` en donne la raison.
exception EngineError { message: string; }

// --- Les vecteurs ---

struct Vec3 {
    x: double = 0;
    y: double = 0;
    z: double = 0;

    method(Vec3) plus(v: Vec3) { return Vec3 { x: x + v.x, y: y + v.y, z: z + v.z }; }
    method(Vec3) minus(v: Vec3) { return Vec3 { x: x - v.x, y: y - v.y, z: z - v.z }; }
    method(Vec3) times(k: double) { return Vec3 { x: x * k, y: y * k, z: z * k }; }
    method(Vec3) scaled(v: Vec3) { return Vec3 { x: x * v.x, y: y * v.y, z: z * v.z }; }
    method(double) dot(v: Vec3) { return x * v.x + y * v.y + z * v.z; }
    method(Vec3) cross(v: Vec3) { return Vec3 { x: y * v.z - z * v.y, y: z * v.x - x * v.z, z: x * v.y - y * v.x }; }
    method(double) length() { return sqrt(dot(this)); }

    // x, y ou z, selon l'axe : 0, 1 ou 2.
    method(double) at(axis: int) { return if (axis == 0) x else if (axis == 1) y else z; }
    method set(axis: int, value: double) { if (axis == 0) { x = value; } else if (axis == 1) { y = value; } else { z = value; } }

    // Dans la même direction, mais de longueur 1. Un vecteur nul reste nul.
    method(Vec3) unit() { return unit(this); }
    // De même, mais un vecteur nul devient `other`.
    method(Vec3) unit(other: Vec3) { let l = length(); return if (l > 1e-12) times(1 / l) else other; }
}

method(Vec3) vec(x: double, y: double, z: double) { return Vec3 { x: x, y: y, z: z }; }

// Un vecteur de cette longueur, le long de l'axe x, y ou z.
method(Vec3) along(axis: int, length: double) { return vec(if (axis == 0) length else 0, if (axis == 1) length else 0, if (axis == 2) length else 0); }

method(double) radians(degrees: double) { return degrees * PI / 180; }
method(double) degrees(radians: double) { return radians * 180 / PI; }

// Vers où regarde quelqu'un qui a tourné de `yaw` vers la gauche, puis levé la tête de `pitch`. À 0, il regarde vers -z, devant nous.
method(Vec3) facing(yaw: double, pitch: double) {
    let a = radians(yaw);
    let b = radians(pitch);
    return vec(-sin(a) * cos(b), sin(b), -cos(a) * cos(b));
}

// Où est un objet, comment il est tourné, et sa taille : ce que deviennent ses trois axes, et son milieu.
struct Pose {
    right: Vec3 = Vec3 { x: 1 };
    up: Vec3 = Vec3 { y: 1 };
    back: Vec3 = Vec3 { z: 1 };
    place: Vec3 = Vec3 { };

    // Ce point de l'objet, dans le monde.
    method(Vec3) point(p: Vec3) { return way(p).plus(place); }

    // Cette direction, qui n'a pas de place.
    method(Vec3) way(p: Vec3) {
        return Vec3 { x: right.x * p.x + up.x * p.y + back.x * p.z, y: right.y * p.x + up.y * p.y + back.y * p.z, z: right.z * p.x + up.z * p.y + back.z * p.z };
    }

    // Celle d'un objet posé dans celui-ci.
    method(Pose) of(p: Pose) { return Pose { right: way(p.right), up: way(p.up), back: way(p.back), place: point(p.place) }; }

    // Le chemin inverse : ce point du monde, vu de l'objet. Un objet tout plat n'en a pas : null.
    method(Vec3?) within(p: Vec3) { return backward(p.minus(place)); }
    method(Vec3?) backward(way: Vec3) {
        let a = up.cross(back);
        let size = right.dot(a);
        if (abs(size) < 1e-18) { return null; }
        return vec(a.dot(way), back.cross(right).dot(way), right.cross(up).dot(way)).times(1 / size);
    }

    method(Vec3) axis(i: int) { return if (i == 0) right else if (i == 1) up else back; }

    // La boîte bien droite qui contient un cube de cette taille, posé dans l'objet : la moitié de ses côtés.
    method(Vec3) reach(size: Vec3) {
        let a = right.times(size.x / 2);
        let b = up.times(size.y / 2);
        let c = back.times(size.z / 2);
        return vec(abs(a.x) + abs(b.x) + abs(c.x), abs(a.y) + abs(b.y) + abs(c.y), abs(a.z) + abs(b.z) + abs(c.z));
    }
}

// Penché vers nous (x), tourné comme une toupie (y), puis penché sur le côté (z).
method(Pose) posed(place: Vec3, turn: Vec3, size: Vec3) {
    if (turn == Vec3 { }) { return Pose { right: vec(size.x, 0, 0), up: vec(0, size.y, 0), back: vec(0, 0, size.z), place: place }; }
    let a = radians(turn.x);
    let b = radians(turn.y);
    let c = radians(turn.z);
    let sa = sin(a); let ca = cos(a);
    let sb = sin(b); let cb = cos(b);
    let sc = sin(c); let cc = cos(c);
    return Pose {
        right: vec(cb * cc + sb * sa * sc, ca * sc, cb * sa * sc - sb * cc).times(size.x),
        up: vec(sb * sa * cc - cb * sc, ca * cc, sb * sc + cb * sa * cc).times(size.y),
        back: vec(sb * ca, -sa, cb * ca).times(size.z),
        place: place
    };
}

// Les angles qui donnent ces trois axes, chacun de longueur 1 : le chemin inverse de posed.
method(Vec3) turnOf(right: Vec3, up: Vec3, back: Vec3) {
    let x = asin(max(-1, min(1, -back.y)));
    if (abs(back.y) > 0.99999) { return vec(degrees(x), degrees(atan2(-right.z, right.x)), 0); }
    return vec(degrees(x), degrees(atan2(back.x, back.z)), degrees(atan2(right.y, up.y)));
}

// D'où l'on regarde.
struct Camera {
    place: Vec3 = Vec3 { };
    yaw: double = 0;                        // tourné vers la gauche
    pitch: double = 0;                      // la tête levée
    angle: double = 60;                     // ce que l'on voit de haut en bas

    method(Vec3) front() { return facing(yaw, pitch); }
    method(Vec3) right() { return facing(yaw - 90, 0); }
    method(Vec3) up() { return right().cross(front()); }

    // Où ce point se voit dans une image de cette taille : x, y, puis à quelle distance ; null s'il est derrière nous.
    method(Vec3?) onImage(p: Vec3, width: double, height: double) {
        let way = p.minus(place);
        let far = way.dot(front());
        if (far < 0.02) { return null; }
        let zoom = height / 2 / tan(radians(angle) / 2);
        return vec(width / 2 + way.dot(right()) / far * zoom, height / 2 - way.dot(up()) / far * zoom, far);
    }

    // La direction, de longueur 1, de ce que montre ce point de l'image.
    method(Vec3) toward(x: double, y: double, width: double, height: double) {
        let zoom = height / 2 / tan(radians(angle) / 2);
        return front().plus(right().times((x - width / 2) / zoom)).plus(up().times((height / 2 - y) / zoom)).unit();
    }
}
