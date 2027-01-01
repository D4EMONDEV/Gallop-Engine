// Un objet modèle : un objet, avec ceux qu'il porte, gardé dans un fichier à lui, comme objets/pièce.prefab. On en pose autant d'exemplaires que l'on veut.
//
//     let coin = world().instantiate("objets/pièce.prefab", vec(0, 1, -3));
//
// Une scène ne retient d'un exemplaire que ce qu'il a de différent : changer le modèle les change tous, sauf là où l'un d'eux a été réglé à part.
import blocks;
import links;
import maths.space;
import scene;

// Une scène se pose de même dans une autre : world().instantiate("scenes/tribune.scene", place). Un objet de plus y porte tous les siens ; son ciel ne compte pas.
method(bool) isSceneFile(path: string) { return path.endsWith(".scene"); }

// Ce qui est écrit d'une scène.
struct SavedPart { kind: string; data: Json; }

// Un modèle, tel que son fichier le dit, dans un monde à lui où personne ne joue.
class Template {
    let home: World;
    let root: Entity;
    let pieces: Entity[int] = [];           // ses objets, par leur numéro
    let parts: SavedPart[][int] = [];       // ce que contiennent leurs composants

    constructor(home: World, root: Entity) {
        this.home = home;
        this.root = root;
        for (let e in home.all()) {
            pieces[e.id] = e;
            parts[e.id] = home.partsOf(e);
        }
    }
}

// Ce qu'une scène dit d'un exemplaire, et de chacun de ses objets :
//
//     copy 3 "objets/coffre.prefab" {
//         name = "Coffre"
//         position = 9, 0, 0
//         ids = "2:4 5:7"                     // l'objet 2 du modèle est ici le 4, et le 5 est le 7
//         gone = [3]                          // celui-ci a été effacé
//
//         change "Shape" { color = Gold }     // ce qu'un composant du modèle a de différent ; `change 1 "Shape"` : le deuxième de cette classe
//         Collider { }                        // ce que l'exemplaire a en plus : des composants, et d'autres objets
//
//         piece 2 { position = 0, 2, 0 }      // de même pour un objet que porte le premier
//     }
//
// `hasOwnParts = true` : un composant du modèle a été retiré. Tous ceux de l'exemplaire sont alors écrits, et ne suivent plus le modèle.
struct Copying {
    ids: int[int] = [];                     // le numéro ici de chaque objet du modèle
    gone: bool[int] = [];                   // ceux que l'on a effacés de cet exemplaire
    changes: Block[int] = [];               // ce qu'il a de différent, par le numéro de l'objet dans le modèle
}

method(Copying) copyingOf(b: Block, root: int) {
    let c = Copying { ids: idsIn(b), changes: [root: b] };
    for (let id in (b.fields["gone"] ?? Json.Null).items()) { c.gone[id.toInt() ?? continue] = true; }
    for (let p in b.every("piece")) { c.changes[p.id ?? continue] = p; }
    return c;
}

method(int[int]) idsIn(b: Block) {
    let all: int[int] = [];
    for (let pair in ((b.fields["ids"] ?? Json.Null).text() ?? "").split(" ")) {
        let at = pair.indexOf(":") ?? continue;
        all[pair.substring(0, at).toInt() ?? continue] = pair.substring(at + 1).toInt() ?? continue;
    }
    return all;
}

// Ce que cet objet a de différent de celui du modèle dont il est la copie ; null si c'est le même. `ids` : le numéro, dans ce monde, de chaque objet du modèle.
method(Block?) changeOf(world: World, e: Entity, t: Template, ids: int[int]) {
    let o = t.pieces[e.origin] ?? return null;
    let all = Block { kind: "piece", id: o.id };
    if (e.head() != e) {
        if (e.name != o.name) { all.fields["name"] = Json.Text(e.name); }
        if (e.position != o.position) { all.fields["position"] = pointOf(e.position); }
        if (e.rotation != o.rotation) { all.fields["rotation"] = pointOf(e.rotation); }
    }
    if (e.scale != o.scale) { all.fields["scale"] = pointOf(e.scale); }
    let now = world.partsOf(e);
    let before = t.parts[o.id]!;
    var isLike = now.length >= before.length;
    if (isLike) { for (let i, p in before) { if (now[i].kind != p.kind) { isLike = false; } } }
    if (isLike) {
        for (let i, p in before) {
            let own = differences(readdressed(p.data, id => ids[id]), now[i].data);
            let rank = rankIn(before, i);
            if (own.length > 0) { all.blocks.push(Block { kind: "change", id: if (rank == 0) null else rank, name: p.kind, fields: own }); }
        }
    } else { all.fields["hasOwnParts"] = Json.Bool(true); }
    for (let p in if (isLike) now.slice(before.length, now.length) else now) { all.blocks.push(world.blockOf(p)); }
    for (let c in e.children()) { if (c.head() != e.head()) { all.blocks.push(world.blockOf(c)); } }
    return if (all.fields.length == 0 && all.blocks.length == 0) null else all;
}

// Ce composant est le combien-t-ième de sa classe ? 0 pour le premier.
method(int) rankIn(parts: SavedPart[], i: int) { return parts.slice(0, i).filter(p => p.kind == parts[i].kind).length; }

// Les champs de `now` qui ne valent pas ce qu'ils valent dans `before`.
method(Json[string]) differences(before: Json, now: Json) {
    let all: Json[string] = [];
    let old = before.fields();
    for (let name, value in now.fields()) { if (!isSame(old[name], value)) { all[name] = value; } }
    return all;
}

// 90 et 90.0 sont le même réglage.
method(bool) isSame(a: Json?, b: Json) {
    if (a == null) { return false; }
    if (a == b) { return true; }
    let x = a.toDouble() ?? return false;
    return x == b.toDouble();
}

// Ces champs, avec ceux-là par-dessus.
method(Json) merged(data: Json, own: Json) {
    if (!(own is Object)) { return data; }
    let whole = parseJson(toJson(data));
    let fields = whole.fields();
    for (let name, value in own.fields()) { fields[name] = value; }
    return whole;
}

method(Json) pointOf(v: Vec3) { return Json.Object(["x": numberOf(v.x), "y": numberOf(v.y), "z": numberOf(v.z)]); }
private method(Json) numberOf(x: double) { return if (x == floor(x) && abs(x) < 1e15) Json.Int(int(x)) else Json.Double(x); }

// Le point que dit ce champ d'un bloc ; null s'il n'y est pas.
method(Vec3?) pointIn(b: Block, field: string) {
    let v = b.fields[field] ?? return null;
    try { return fromJson<Vec3>(v); } catch (e: JsonError) { throw BlocksError { message: "ligne ${b.line} : « ${field} » est un point, comme 1, 2.5, -3", line: b.line }; }
}
