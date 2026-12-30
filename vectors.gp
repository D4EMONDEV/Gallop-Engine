// Les vecteurs et la vue d'une caméra. x va vers la droite, y vers le haut, et z vers nous. Les angles sont en degrés.

struct Vec3 {
    x: double = 0;
    y: double = 0;
    z: double = 0;

    method(Vec3) plus(v: Vec3) { return Vec3 { x: x + v.x, y: y + v.y, z: z + v.z }; }
    method(Vec3) minus(v: Vec3) { return Vec3 { x: x - v.x, y: y - v.y, z: z - v.z }; }
    method(Vec3) times(k: double) { return Vec3 { x: x * k, y: y * k, z: z * k }; }
    method(double) dot(v: Vec3) { return x * v.x + y * v.y + z * v.z; }
    method(Vec3) cross(v: Vec3) { return Vec3 { x: y * v.z - z * v.y, y: z * v.x - x * v.z, z: x * v.y - y * v.x }; }
    method(double) length() { return sqrt(dot(this)); }

    // x, y ou z, selon l'axe : 0, 1 ou 2.
    method(double) at(axis: int) { return if (axis == 0) x else if (axis == 1) y else z; }

    // Dans la même direction, mais de longueur 1. Un vecteur nul reste nul.
    method(Vec3) unit() { let l = length(); return if (l > 1e-12) times(1 / l) else this; }
}

method(Vec3) vec(x: double, y: double, z: double) { return Vec3 { x: x, y: y, z: z }; }

method(double) radians(degrees: double) { return degrees * PI / 180; }

// Vers où regarde quelqu'un qui a tourné de `yaw` vers la gauche, puis levé la tête de `pitch`. À 0, il regarde vers -z, devant nous.
method(Vec3) facing(yaw: double, pitch: double) {
    let a = radians(yaw);
    let b = radians(pitch);
    return vec(-sin(a) * cos(b), sin(b), -cos(a) * cos(b));
}

let NEAREST = 0.05;             // rien n'est dessiné plus près de l'œil

// Les 16 nombres qui font passer un point du monde à l'écran, colonne après colonne, comme les attend un shader.
// La distance vaut 1 tout près et 0 à l'infini : elle reste ainsi précise au loin.
method(float[]) viewOf(eye: Vec3, yaw: double, pitch: double, angle: double, ratio: double) {
    let f = facing(yaw, pitch);
    let r = facing(yaw - 90, 0);
    let u = r.cross(f);
    let down = 1 / tan(radians(angle) / 2);
    let across = down / ratio;
    return [float(across * r.x), float(-down * u.x), 0, float(f.x),
        float(across * r.y), float(-down * u.y), 0, float(f.y),
        float(across * r.z), float(-down * u.z), 0, float(f.z),
        float(-across * r.dot(eye)), float(down * u.dot(eye)), float(NEAREST), float(-f.dot(eye))];
}

private method(bool) isNear(a: Vec3, b: Vec3) { return a.minus(b).length() < 1e-9; }

test "les calculs de vecteurs" {
    check(vec(1, 2, 3).plus(vec(1, 1, 1)) == vec(2, 3, 4));
    check(vec(1, 0, 0).cross(vec(0, 1, 0)) == vec(0, 0, 1));
    check(vec(3, 4, 0).length() == 5);
    check(vec(0, 0, 0).unit() == vec(0, 0, 0));
}

test "regarder autour de soi" {
    check(isNear(facing(0, 0), vec(0, 0, -1)));
    check(isNear(facing(90, 0), vec(-1, 0, 0)));        // un quart de tour vers la gauche
    check(isNear(facing(0, 90), vec(0, 1, 0)));
}

test "un point droit devant tombe au milieu de l'écran" {
    let m = viewOf(vec(1, 2, 3), 30, 10, 60, 1.5);
    let p = vec(1, 2, 3).plus(facing(30, 10).times(4));
    let row = (i: int) => m[i] * p.x + m[4 + i] * p.y + m[8 + i] * p.z + m[12 + i];
    check(abs(row(0)) < 1e-5);
    check(abs(row(1)) < 1e-5);
    check(abs(row(3) - 4) < 1e-5);                      // sa distance
}
