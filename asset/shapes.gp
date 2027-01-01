// Les formes simples, toutes d'un mètre de côté.
import asset.model;
import maths.space;

private let AROUND = 48;                    // combien de côtés a un rond

method(ModelData) cubeModel() {
    let b = Builder { };
    let face = (side: Vec3, right: Vec3, top: Vec3) => {
        let corner = (u: double, v: double) => b.corner(side.times(0.5).plus(right.times(u - 0.5)).plus(top.times(0.5 - v)), side, u, v);
        b.square(corner(0, 1), corner(1, 1), corner(1, 0), corner(0, 0));
    };
    face(vec(0, 0, 1), vec(1, 0, 0), vec(0, 1, 0));
    face(vec(1, 0, 0), vec(0, 0, -1), vec(0, 1, 0));
    face(vec(0, 0, -1), vec(-1, 0, 0), vec(0, 1, 0));
    face(vec(-1, 0, 0), vec(0, 0, 1), vec(0, 1, 0));
    face(vec(0, 1, 0), vec(1, 0, 0), vec(0, 0, -1));
    face(vec(0, -1, 0), vec(1, 0, 0), vec(0, 0, 1));
    return b.finish();
}

// Un point du tour, d'un rayon de 1. L'image collée fait le tour elle aussi : son milieu est devant.
private method(Vec3) around(u: double) { return vec(sin((u - 0.5) * 2 * PI), 0, cos((u - 0.5) * 2 * PI)); }

method(ModelData) ballModel() {
    let b = Builder { };
    let rows = AROUND / 2;
    for (let row in 0..rows) {
        let v = double(row) / rows;
        for (let i in 0..AROUND) {
            let u = double(i) / AROUND;
            let p = around(u).times(sin(v * PI)).plus(vec(0, cos(v * PI), 0));
            b.corner(p.times(0.5), p, u, v);
        }
    }
    let wide = AROUND + 1;
    for (let row in 0..<rows) { for (let i in 0..<AROUND) { b.square((row + 1) * wide + i, (row + 1) * wide + i + 1, row * wide + i + 1, row * wide + i); } }
    return b.finish();
}

// Un rond à plat, à cette hauteur.
private method disc(b: Builder, y: double, side: Vec3) {
    let middle = b.corner(vec(0, y, 0), side, 0.5, 0.5);
    for (let i in 0..AROUND) {
        let p = around(double(i) / AROUND);
        b.corner(vec(p.x / 2, y, p.z / 2), side, 0.5 + p.x / 2, 0.5 + p.z / 2 * side.y);
        if (i > 0) { b.faces.pushAll([middle, middle + i, middle + i + 1]); }
    }
}

method(ModelData) tubeModel() {
    let b = Builder { };
    for (let i in 0..AROUND) {
        let u = double(i) / AROUND;
        let p = around(u);
        let low = b.corner(vec(p.x / 2, -0.5, p.z / 2), p, u, 1);
        b.corner(vec(p.x / 2, 0.5, p.z / 2), p, u, 0);
        if (i > 0) { b.square(low - 2, low, low + 1, low - 1); }
    }
    disc(b, 0.5, vec(0, 1, 0));
    disc(b, -0.5, vec(0, -1, 0));
    return b.finish();
}

method(ModelData) hornModel() {
    let b = Builder { };
    for (let i in 0..AROUND) {
        let u = double(i) / AROUND;
        let p = around(u);
        let side = p.plus(vec(0, 0.5, 0)).unit(p);
        let low = b.corner(vec(p.x / 2, -0.5, p.z / 2), side, u, 1);
        b.corner(vec(0, 0.5, 0), side, u, 0);
        if (i > 0) { b.faces.pushAll([low - 2, low, low - 1]); }
    }
    disc(b, -0.5, vec(0, -1, 0));
    return b.finish();
}

// Un rectangle à plat, sans épaisseur.
method(ModelData) sheetModel() {
    let b = Builder { };
    let corner = (u: double, v: double) => b.corner(vec(u - 0.5, 0, v - 0.5), vec(0, 1, 0), u, v);
    b.square(corner(0, 1), corner(1, 1), corner(1, 0), corner(0, 0));
    return b.finish();
}
