// Lire des modèles, sans rien dessiner.
import animation.skeleton;
import asset.files;
import asset.model;
import core;

private method(string) refusal(action: () => void) {
    try { action(); } catch (e: EngineError) { return e.message; }
    return "";
}

test "un modèle garde ses parties, ses couleurs et son image" {
    let files = [inside("files/house.obj"), inside("files/house.mtl"), inside("files/brick.png")];
    let house = loadModel(files[0]);
    check(house.parts.length == 4);
    check(house.faces.length == 3 * 26);
    check(abs(house.width - 2.3) < 0.001 && abs(house.height - 2) < 0.001);
    check(house.parts.filter(p => p.picture != null).length == 1);
}

private method(ModelData) modelOf(text: string) {
    let path = "${createTempFolder()!}/essai.obj";
    writeFile(path, text);
    return loadModel(path);
}

test "un fichier .obj écrit autrement" {
    let m = modelOf("v 0 0 0 1 0 0\nv 1 0 0\r\nv 1 1 0\n\tv 0 1 0\nf -4// -3// -2// -1//\ns off\no truc\nf 1 2 3\n");
    check(m.faces.length == 9 && m.parts.length == 1);
    // Sans « vn », une arête reste nette et un arrondi est lisse.
    let sides = (m: ModelData) => (0..<m.corners.length by 8).map(i => "${round(double(m.corners[i + 3]) * 10)} ${round(double(m.corners[i + 4]) * 10)}");
    let edge = sides(modelOf("v 0 0 0\nv 1 0 0\nv 0 0 1\nv 0 1 0\nf 1 2 3\nf 1 4 2\n"));
    check(edge[0] != edge[3]);
    let bend = sides(modelOf("v 0 0 0\nv 1 0 0\nv 1 0 1\nv 0 0 1\nv 2 -0.2 0\nv 2 -0.2 1\nf 1 4 3 2\nf 2 3 6 5\n"));
    check(bend.any(b => b == "1 10"));
}

test "un fichier .obj faux dit où" {
    check(refusal(() => { modelOf("v 0 0 0\nv 1 deux 3\n"); }).endsWith("essai.obj, ligne 2 : « deux » n'est pas un nombre"));
    check(refusal(() => { modelOf("v 0 0 0\nv 1 0 0\nf 1 2 3\n"); }).endsWith("ligne 3 : le numéro 3 ne désigne rien : il y en a 2"));
    check(refusal(() => { modelOf("v 0 0\n"); }).endsWith("ligne 1 : il manque un nombre"));
    check(refusal(() => { modelOf("# vide\n"); }).endsWith("ne contient aucune face"));
    check(refusal(() => { loadModel("/absent.obj"); }) == "impossible de lire « /absent.obj »");
}

private let LETTERS = "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/";

// Des octets en lettres, comme un fichier .gltf les range.
private method(string) coded(bytes: int[]) {
    let all: string[] = [];
    for (let i in 0..<bytes.length by 3) {
        let n = bytes[i] << 16 | (if (i + 1 < bytes.length) bytes[i + 1] << 8 else 0) | (if (i + 2 < bytes.length) bytes[i + 2] else 0);
        for (let k in 0..3) { all.push(if (i + k > bytes.length) "=" else string(LETTERS[n >> (18 - 6 * k) & 63])); }
    }
    return "data:application/octet-stream;base64," + all.join("");
}

// Un fichier .gltf : un carré de 2 de côté, tourné vers nous, et ce qu'on y ajoute.
private method(ModelData) squareOf(primitive: string, node: string, more: string, extra: double[]) {
    let bytes: int[] = [];
    for (let x in [-1.0, -1, 0, 1, -1, 0, 1, 1, 0, -1, 1, 0]) { bytes.pushLittleDouble(x, 4); }            // 0 : les coins
    for (let x in [0.0, 1, 1, 1, 1, 0, 0, 0]) { bytes.pushLittleDouble(x, 4); }                             // 48 : leur place sur l'image
    for (let i in [0, 1, 2, 0, 2, 3, 3, 0, 2, 1]) { bytes.pushLittleInt(i, 2); }                            // 80 : deux triangles, puis un ruban
    for (let x in extra) { bytes.pushLittleDouble(x, 4); }                                                  // 100 : le reste
    let path = "${createTempFolder()!}/essai.gltf";
    writeFile(path, "{\"asset\":{\"version\":\"2.0\"},\"nodes\":[{\"mesh\":0${node}}],\"meshes\":[{\"primitives\":[{\"attributes\":{\"POSITION\":0,\"TEXCOORD_0\":1}${primitive}}]}]${more}," +
        "\"accessors\":[{\"bufferView\":0,\"componentType\":5126,\"count\":4,\"type\":\"VEC3\"},{\"bufferView\":1,\"componentType\":5126,\"count\":4,\"type\":\"VEC2\"}," +
        "{\"bufferView\":2,\"componentType\":5123,\"count\":6,\"type\":\"SCALAR\"},{\"bufferView\":2,\"byteOffset\":12,\"componentType\":5123,\"count\":4,\"type\":\"SCALAR\"}," +
        "{\"bufferView\":3,\"componentType\":5126,\"count\":2,\"type\":\"SCALAR\"},{\"bufferView\":3,\"byteOffset\":8,\"componentType\":5126,\"count\":${max((extra.length - 2) / 3, 1)},\"type\":\"VEC3\"}]," +
        "\"bufferViews\":[{\"buffer\":0,\"byteLength\":48},{\"buffer\":0,\"byteOffset\":48,\"byteLength\":32},{\"buffer\":0,\"byteOffset\":80,\"byteLength\":20},{\"buffer\":0,\"byteOffset\":100,\"byteLength\":${extra.length * 4}}]," +
        "\"buffers\":[{\"byteLength\":${bytes.length},\"uri\":\"${coded(bytes)}\"}]}");
    return loadModel(path);
}

test "un fichier .gltf : ses formes, ses matières et ses images" {
    let plain = squareOf(",\"indices\":2", "", "", []);
    check(plain.width == 2 && plain.height == 2 && plain.depth == 0 && plain.animations() == []);
    check(plain.faces.length == 6 && squareOf(",\"indices\":3,\"mode\":5", "", "", []).faces.length == 6);          // en ruban
    // Un nœud le porte plus loin, et le tourne d'un quart de tour.
    let moved = squareOf(",\"indices\":2", ",\"translation\":[3,0,0],\"rotation\":[0,0.7071068,0,0.7071068],\"scale\":[2,1,1]", "", []);
    check(abs(moved.width) < 0.001 && abs(moved.depth - 4) < 0.001 && moved.reach > 3);
    let by = squareOf(",\"indices\":2", ",\"matrix\":[0,1,0,0,-1,0,0,0,0,0,1,0,0,0,0,1]", "", []);
    check(abs(by.width - 2) < 0.001);
    // Une image rangée dans le fichier, dont un coin est rouge ; et une matière sans lumière.
    let i = Canvas(4, 4);
    i.clear(Color.Blue);
    i.rect(0, 0, 2, 2, Color.Red);
    let png = "${createTempFolder()!}/i.png";
    i.save(png);
    let stuff = (more: string) => ",\"materials\":[{\"extensions\":{\"KHR_materials_unlit\":{}},\"pbrMetallicRoughness\":{\"baseColorTexture\":{\"index\":0}${more}}}],\"textures\":[{\"source\":0,\"sampler\":0}],\"samplers\":[{\"magFilter\":9728}],\"images\":[{\"uri\":\"${coded(readBytes(png)!).replace("application/octet-stream", "image/png")}\"}]";
    let part = squareOf(",\"indices\":2,\"material\":0", "", stuff(",\"baseColorFactor\":[1,1,0.2140411,1]"), []).parts[0];
    check(!part.isLit && !part.picture!.isSmooth && part.picture!.pixels()[0] == 0xFF000000 | Color.Red.red() << 16 | Color.Red.green() << 8 | Color.Red.blue());
    check(part.color.red() == 255 && abs(part.color.blue() - 255 * 0.4965) < 1);        // il donne la quantité de lumière, et non la couleur d'écran
}

test "les mouvements d'un fichier .gltf" {
    let moving = (kind: string, values: double[]) => squareOf(",\"indices\":2", "",
        ",\"animations\":[{\"name\":\"Go\",\"samplers\":[{\"input\":4,\"output\":5,\"interpolation\":\"${kind}\"}],\"channels\":[{\"sampler\":0,\"target\":{\"node\":0,\"path\":\"translation\"}}]}]", [1.0, 3] + values);
    let where = (m: ModelData, t: double) => {
        let k = m.skeleton!;
        let pose: float[] = [];
        k.pose([Play { what: k.named("Go"), time: t, share: 1, isOnce: true }], pose);
        return double(pose[3]);             // de combien l'os est parti vers la droite
    };
    let isAt = (x: double, wanted: double) => abs(x - wanted) < 0.001;
    let line = moving("LINEAR", [0, 0, 0, 2, 0, 0]);
    check(line.duration("Go") == 2 && line.animations() == ["Go"]);                         // le premier moment devient le début
    check(isAt(where(line, 0), 0) && isAt(where(line, 1), 1) && isAt(where(line, 2), 2));
    let step = moving("STEP", [0, 0, 0, 2, 0, 0]);
    check(isAt(where(step, 1.9), 0) && isAt(where(step, 2), 2));
    let curve = moving("CUBICSPLINE", [0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 2, 0, 0, 0, 0, 0]);
    check(isAt(where(curve, 1), 1) && isAt(where(curve, 0.5), 0.3125) && isAt(where(line, 0.5), 0.5));
}

test "un fichier .gltf abîmé le dit" {
    let bytes = readBytes(inside("files/robot.glb"))!;
    let folder = createTempFolder()!;
    let read = (all: int[]) => refusal(() => { writeBytes("${folder}/x.glb", all); loadModel("${folder}/x.glb"); });
    check(read(bytes) == "");
    for (let n in [0, 10, 25, 3000, 60000, bytes.length - 100]) { check(read(bytes.slice(0, n)) != ""); }
    // Des nombres changés au hasard : une erreur, ou un modèle, mais jamais un arrêt.
    seedRandom(4);
    let words = 20 + bytes.littleIntAt(12, 4);
    for (let i in 0..<150) {
        let all = bytes.copy();
        for (let k in 0..<3) { let at = random(20..<words); if (all[at] is 48..57) { all[at] = random(48..57); } }
        for (let k in 0..<3) { all[random(words + 8..<all.length)] = random(0..255); }
        read(all);
    }
    check(refusal(() => { squareOf(",\"indices\":2,\"extensions\":{\"KHR_draco_mesh_compression\":{}}", "", "", []); }).endsWith("ses formes sont comprimées ; exporte-le sans « Compression »"));
    check(refusal(() => { squareOf(",\"indices\":2", "", ",\"extensionsRequired\":[\"EXT_neuf\"]", []); }).endsWith("il demande « EXT_neuf », que le moteur ne connaît pas"));
    check(refusal(() => { squareOf(",\"indices\":2", ",\"children\":[0]", "", []); }) != "");
    check(refusal(() => { loadModel("/absent.glb"); }) == "impossible de lire « /absent.glb »");
}
