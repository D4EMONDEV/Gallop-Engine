// Un objet modèle : un objet, avec ceux qu'il porte, gardé dans un fichier à lui, comme objets/pièce.json. On en pose autant d'exemplaires que l'on veut.
//
//     let coin = world().copyOf("objets/pièce.json", vec(0, 1, -3));
//
// Une scène ne retient d'un exemplaire que ce qu'il a de différent : changer le modèle les change tous, sauf là où l'un d'eux a été réglé à part.
import maths.space;
import scene;

let COPY = "copy of";                       // ce qui tient lieu de composant, dans une scène, pour un exemplaire. Aucune classe ne peut s'appeler ainsi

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

// Ce qu'une scène dit d'un exemplaire.
struct Copying {
    ids: int[int] = [];                     // le numéro ici de chaque objet du modèle
    gone: bool[int] = [];                   // ceux que l'on a effacés de cet exemplaire
    changes: Json[string] = [];             // ce qu'il a de différent, par le numéro de l'objet dans le modèle
    isNew: bool = false;                    // tous ses objets prennent un nouveau numéro
}

method(Copying) copyingOf(data: Json, isNew: bool) {
    let c = Copying { isNew: isNew };
    for (let pair in (data["ids"].text() ?? "").split(" ")) {
        let at = pair.indexOf(":") ?? continue;
        c.ids[pair.substring(0, at).toInt() ?? continue] = pair.substring(at + 1).toInt() ?? continue;
    }
    for (let id in (data["gone"].text() ?? "").split(" ")) { c.gone[id.toInt() ?? continue] = true; }
    if (data["changes"] is Object(all)) { for (let id, change in all) { c.changes[id] = change; } }
    return c;
}

// Ce qu'un exemplaire a de différent : seuls y sont les champs qui le sont, pour que la scène reste courte et se lise.
//
//     { "place": {...}, "fields": { "0": { "speed": 180 } }, "parts": [...], "children": [...] }
//
// `fields` : les champs changés de chaque composant du modèle, par son rang ; `parts` et `children` : ce que l'exemplaire a en plus. Et `allParts`, si un
// composant du modèle a été retiré : la liste entière, qui ne suit plus le modèle.
method(Json?) changeOf(world: World, e: Entity, t: Template) {
    let o = t.pieces[e.origin] ?? return null;
    let all: Json[string] = [];
    if (e.head() != e) {
        if (e.name != o.name) { all["name"] = Json.Text(e.name); }
        if (e.place != o.place) { all["place"] = parseJson(toJson(e.place)); }
        if (e.turn != o.turn) { all["turn"] = parseJson(toJson(e.turn)); }
    }
    if (e.size != o.size) { all["size"] = parseJson(toJson(e.size)); }
    let now = world.partsOf(e);
    let before = t.parts[o.id]!;
    var isLike = now.length >= before.length;
    if (isLike) { for (let i, p in before) { if (now[i].kind != p.kind) { isLike = false; } } }
    if (!isLike) { all["allParts"] = parseJson(toJson(now)); } else {
        let fields: Json[string] = [];
        for (let i, p in before) {
            let own = differences(p.data, now[i].data);
            if (own.length > 0) { fields["${i}"] = Json.Object(own); }
        }
        if (fields.length > 0) { all["fields"] = Json.Object(fields); }
        if (now.length > before.length) { all["parts"] = parseJson(toJson(now.slice(before.length, now.length))); }
    }
    let more = e.children().filter(c => c.head() != e.head());
    if (more.length > 0) { all["children"] = Json.List(more.map(c => parseJson(world.textOf(c)))); }
    return if (all.length == 0) null else Json.Object(all);
}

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

method(Vec3?) vectorIn(data: Json) { return if (data is Object) fromJson<Vec3>(data) else null; }
