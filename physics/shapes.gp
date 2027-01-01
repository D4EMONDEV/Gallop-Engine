// De quoi est fait un objet que l'on touche : le contour de ce que l'on voit, à sa taille.
import asset.files;
import asset.model;
import maths.space;
import physics;
import physics.hull;
import physics.mesh;
import physics.piece;
import scene;

private let THIN = 0.02;                    // l'épaisseur que l'on donne à un rectangle, sous sa surface
private let ALIKE = 0.02;                   // deux côtés sont égaux à deux centièmes près

class Shapes {
    let files: Files;
    private let box: Hull = boxHull();
    private let tube: Hull = tubeHull();
    private let cone: Hull = coneHull();
    private let round: Hull = roundHull();

    // Le morceau de ce contour, vu d'une masse placée là. null s'il n'a pas de quoi se toucher : un modèle qui manque.
    method(Piece?) make(mass: Mass, skin: Skin, place: Vec3, turn: Turn, isStill: bool) {
        let e = skin.entity();
        let pose = e.pose();
        var form = skin.shape;
        var middle = skin.center;
        var size = skin.size;
        var isSheet = false;
        if (form == ColliderShape.Same) {
            form = ColliderShape.Box;
            if (let s = e.get<Shape>()) {
                match (s.form) { Box => { } Sphere => form = ColliderShape.Sphere; Cylinder => form = ColliderShape.Cylinder; Cone => form = ColliderShape.Cone; Plane => isSheet = true; }
            } else if (let f = e.get<Model>()) {
                let m = files.model(f.file) ?? return null;
                if (isStill) { return meshPiece(mass, skin, m, pose); }
                middle = middle.plus(vec(0, m.height / 2, 0).scaled(size));
                size = size.scaled(vec(m.width, m.height, m.depth));
            }
        }
        // Les trois directions de ce contour, à sa taille, vues de la masse.
        let back = turn.back();
        let x = back.apply(pose.right.times(size.x));
        let y = back.apply(pose.up.times(size.y));
        let z = back.apply(pose.back.times(size.z));
        let m = back.apply(pose.point(middle).minus(place));
        let lx = max(1e-4, x.length()); let ly = max(1e-4, y.length()); let lz = max(1e-4, z.length());
        let isStraight = abs(x.dot(y)) < 1e-6 * lx * ly && abs(y.dot(z)) < 1e-6 * ly * lz && abs(x.dot(z)) < 1e-6 * lx * lz;
        let isRound = isStraight && abs(lx - lz) < ALIKE * lx;
        let up = y.unit();
        if (isSheet) {
            let t = up.times(THIN);
            let points = box.points.map(p => m.plus(x.times(p.x)).plus(z.times(p.z)).plus(if (p.y > 0) vec(0, 0, 0) else t.times(-1)));
            return hullPiece(mass, skin, solid(box.mould, points), if (isStraight) vec(lx / 2, THIN / 2, lz / 2) else null, 0);
        }
        match (form) {
            Sphere => { if (isRound && abs(lx - ly) < ALIKE * lx) { return roundPiece(mass, skin, [m], lx / 2); } }
            Capsule => {
                let radius = min(lx, lz) / 2;
                let half = up.times(ly / 2 - radius);
                return if (ly / 2 - radius < 1e-3) roundPiece(mass, skin, [m], radius) else roundPiece(mass, skin, [m.minus(half), m.plus(half)], radius);
            }
            else => { }
        }
        let from = match (form) { Cylinder => tube; Cone => cone; Sphere => round; else => box; };
        let hull = solid(from.mould, from.points.map(p => m.plus(x.times(p.x)).plus(y.times(p.y)).plus(z.times(p.z))));
        let isTurned = form is Cylinder or Cone;
        return hullPiece(mass, skin, hull, if (form == ColliderShape.Box && isStraight) vec(lx / 2, ly / 2, lz / 2) else null, if (isRound && isTurned) lx / 2 else 0);
    }

    // Un solide retourné par une taille négative a ses faces à l'envers.
    private static method(Hull) solid(mould: Mould, points: Vec3[]) {
        let h = Hull(mould, points);
        let w = Heft { };
        w.add(h);
        if (w.volume >= 0) { return h; }
        return Hull(Mould { faces: mould.faces.map(f => { let l = f.copy(); l.reverse(); return l; }), edges: mould.edges }, points);
    }

    // Les triangles d'un décor, dans le monde : il ne bouge pas.
    private method(Piece) meshPiece(mass: Mass, skin: Skin, m: ModelData, pose: Pose) {
        let place = (i: int) => {
            let c = m.faces[i] * 8;
            return pose.point(skin.center.plus(vec(double(m.corners[c]), double(m.corners[c + 1]), double(m.corners[c + 2])).scaled(skin.size)));
        };
        let corners: Vec3[] = [];
        for (let i in 0..<m.faces.length by 3) {
            let a = place(i); let b = place(i + 1); let c = place(i + 2);
            if (b.minus(a).cross(c.minus(a)).length() > 1e-10) { corners.pushAll([a, b, c]); }
        }
        let mesh = Mesh(corners);
        return Piece { sort: Sort.Mesh, mass: mass, part: skin, hull: null, ends: [], radius: 0, half: Vec3 { }, mould: Mould { faces: [], edges: [] }, mesh: mesh,
            points: [], sides: [], low: mesh.low(), high: mesh.high(), middle: mesh.low().plus(mesh.high()).times(0.5) };
    }
}
