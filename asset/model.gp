// Un modèle : ses triangles, ses matières et son squelette, tels que la carte graphique les veut.
import animation.skeleton;
import core;
import maths.space;

// Une partie d'un modèle, avec sa couleur et son image.
class Part {
    let first: int;                     // ses coins, dans `faces`
    let count: int;
    let color: Color;
    let picture: Image?;
    let metallic: double = 0;           // voir Item, dans render/frame.gp
    let rough: double = -1;
    let glassy: double = -1;
    let isLit: bool = true;
    let shine: Vec3 = Vec3 { x: 0, y: 0, z: 0 };        // la lumière qu'elle ajoute
    let relief: Image? = null;          // d'autres images : vers où se penche chaque pixel,
    let matter: Image? = null;          // s'il est rugueux ou en métal,
    let lights: Image? = null;          // et ce qui y brille
}

// Un objet fait de triangles : lu dans un fichier, ou construit coin par coin.
class ModelData {
    let corners: float[];               // 8 nombres par coin : sa place, vers où il regarde, et sa place sur l'image
    let faces: int[];                   // trois numéros de coins par triangle
    let parts: Part[];
    let width: double;                  // la place qu'il prend, à sa taille
    let height: double;
    let depth: double;
    let reach: double;                  // de (0, 0, 0) au plus loin de ses coins
    let isRich: bool;                   // une de ses parties est en métal, polie ou brillante
    let bones: float[];                 // pour un modèle animé, 8 nombres par coin : quatre os, et la force de chacun
    let skeleton: Skeleton?;

    constructor(corners: float[], faces: int[], parts: Part[], bones: float[], skeleton: Skeleton?) {
        this.corners = corners;
        this.faces = faces;
        this.parts = parts;
        this.bones = bones;
        this.skeleton = skeleton;
        let pose: float[] = [];
        skeleton?.pose([], pose);
        var low = vec(0, 0, 0);
        var high = low;
        var far = 0.0;
        for (let i in 0..<corners.length by 8) {
            let p = pulled(vec(double(corners[i]), double(corners[i + 1]), double(corners[i + 2])), i, bones, pose);
            let x = p.x; let y = p.y; let z = p.z;
            if (i == 0) { low = vec(x, y, z); high = low; }
            low = vec(min(low.x, x), min(low.y, y), min(low.z, z));
            high = vec(max(high.x, x), max(high.y, y), max(high.z, z));
            far = max(far, x * x + y * y + z * z);
        }
        width = high.x - low.x;
        height = high.y - low.y;
        depth = high.z - low.z;
        reach = sqrt(far) * (if (skeleton == null) 1 else 1.5);         // un bras levé dépasse la pose de départ
        isRich = parts.any(p => p.rough >= 0 || p.shine.length() > 0);
    }

    // Les mouvements d'un modèle animé, dans l'ordre du fichier : ["Idle", "Walk", "Run"]. Aucun pour les autres.
    method(string[]) animations() { return skeleton?.names() ?? []; }

    // La durée de ce mouvement, en secondes.
    method(double) duration(name: string) { return (skeleton ?? throw EngineError { message: "ce modèle n'a aucun mouvement" }).named(name).length; }

    // La moitié de son côté le plus mince, agrandi ainsi : ce qu'un rayon traverse, s'il est en verre.
    method(double) thickness(size: Vec3) { return min(size.x * width, min(size.y * height, size.z * depth)) / 2; }
}

// Où les os de cette pose tirent ce coin.
private method(Vec3) pulled(p: Vec3, corner: int, bones: float[], pose: float[]) {
    if (bones.length == 0) { return p; }
    var sum = vec(0, 0, 0);
    for (let k in corner..<corner + 4) {
        let pull = double(bones[k + 4]);
        if (pull == 0) { continue; }
        let m = int(double(bones[k])) * 12;
        let line = (i: int) => double(pose[m + i]) * p.x + double(pose[m + i + 1]) * p.y + double(pose[m + i + 2]) * p.z + double(pose[m + i + 3]);
        sum = sum.plus(vec(line(0), line(4), line(8)).times(pull));
    }
    return sum;
}

// Un modèle en train de se faire, coin par coin.
class Builder {
    let corners: float[] = [];
    let faces: int[] = [];

    // Ajoute un coin, et donne son numéro.
    method(int) corner(p: Vec3, side: Vec3, u: double, v: double) {
        for (let x in [p.x, p.y, p.z, side.x, side.y, side.z, u, v]) { corners.push(float(x)); }
        return corners.length / 8 - 1;
    }

    // Deux triangles, entre quatre coins qui se suivent.
    method square(a: int, b: int, c: int, d: int) { faces.pushAll([a, b, c, a, c, d]); }

    method(ModelData) finish() {
        return ModelData(corners, faces, [Part { first: 0, count: faces.length, color: Color.White, picture: null }], [], null);
    }
}
