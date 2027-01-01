// Quatre bouffées de fumée, dans une image : seule compte l'opacité de ses pixels. Calculées plutôt que lues dans un fichier.
import maths.noise;

private let SIDE = 128;                     // d'une bouffée, en pixels

method(Image) puffs() {
    let noise = Noise(7);
    let wide = SIDE * 2;
    let all = Canvas(wide, wide);
    all.setPixels((0..<wide * wide).map(i => {
        let x = (i % wide) % SIDE * 2.0 / (SIDE - 1) - 1;
        let y = (i / wide) % SIDE * 2.0 / (SIDE - 1) - 1;
        let z = (i % wide) / SIDE * 10 + (i / wide) / SIDE * 20 + 0.5;          // chacune est prise ailleurs dans le même hasard
        // Un rond dont le bord se déchire : plus on s'éloigne du milieu, moins il en reste.
        let bumps = noise.layered(x * 1.6, y * 1.6, z, 4);
        let far = sqrt(x * x + y * y) + bumps * 0.45;
        let edge = max(0, min((0.95 - sqrt(x * x + y * y)) / 0.25, 1));
        let thick = max(0, min((0.85 - far) / 0.7, 1)) * (0.75 + 0.5 * noise.layered(x * 3 + 5, y * 3, z, 3)) * edge;
        return int(max(0, min(thick, 1)) * 255) << 24 | 0xFFFFFF;
    }));
    return all;
}

test "une bouffée est pleine au milieu, et s'arrête avant son bord" {
    let p = puffs();
    check(p.width == SIDE * 2 && p.height == SIDE * 2);
    for (let k in 0..3) {
        let x = k % 2 * SIDE;
        let y = k / 2 * SIDE;
        check(p.colorAt(x + SIDE / 2, y + SIDE / 2).alpha() > 90);
        for (let i in 0..<SIDE) { check(p.colorAt(x + i, y).alpha() == 0 && p.colorAt(x, y + i).alpha() == 0); }
    }
}
