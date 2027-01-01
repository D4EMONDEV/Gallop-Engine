// Ce que le monde sait des classes de composants : ce qu'elles désignent, leurs signaux, ce qu'elles savent faire ; et les numéros des objets dans une scène.
// Un jeu n'en voit rien : voir signals.gp.
import blocks;
import scene;
import template;

// Ce que le monde sait d'une classe de composants.
class Kind {
    let name: string;
    let read: (Json) => Component;
    let suits: (Component) => bool;
    let links: Link[] = [];                 // ses champs qui désignent d'autres objets,
    let signals: SignalField[] = [];        // ses signaux,
    let acts: Act[] = [];                   // et ce qu'un signal peut lui demander

    // Un composant neuf.
    method(Component) make() { return read(parseJson("{}")); }
}

// Ce que le monde fait de n'importe quel signal.
interface Plug {
    method plugTo(sender: Component);       // voici le composant qui l'envoie
    method takeOver(old: Plug);             // il remplace celui-là : ceux qui l'écoutaient l'écoutent
    method clear();                         // plus personne ne l'écoute
}

// Ce que dit un signal qui n'a rien à dire de plus.
struct Nothing { }

// Un champ qui désigne un objet, ou un composant d'un autre objet ; ou une liste.
class Link {
    let name: string;
    let isList: bool;
    let targets: (Component) => Entity[];           // les objets qu'il désigne en ce moment,
    let aim: (Component, Entity[]) => void;         // de quoi lui en donner d'autres,
    let hide: (Component) => (() => void);          // et de quoi le vider un instant, puis remettre ce qu'il contenait
}

class SignalField { let name: string; let of: (Component) => Plug?; }

// Ce qu'un composant sait faire quand un signal le demande.
abstract class Act { let name: string; }
class PlainAct extends Act { let run: (Component) => void; }
class ActOf<T> extends Act { let run: (Component, T) => void; }

// --- Les numéros des objets, dans une scène ---

method(Json) refTo(id: int) { return Json.Object(["entity": Json.Int(id)]); }

// Le numéro de l'objet que cette valeur désigne ; null si elle n'en désigne aucun.
method(int?) refIn(v: Json) {
    if (v is Object(o)) { if (o.length == 1) { if (let id = o["entity"]) { if (id is Int(n)) { return n; } } } }
    return null;
}

// « 12 Door.open » : l'objet, sa classe et sa méthode.
struct Order { entity: int; kind: string; act: string; method(string) text() { return "${entity} ${kind}.${act}"; } }
method(Order?) orderIn(text: string) {
    let space = text.indexOf(" ") ?? return null;
    let dot = text.lastIndexOf(".") ?? return null;
    if (dot < space) { return null; }
    return Order { entity: text.substring(0, space).toInt() ?? return null, kind: text.substring(space + 1, dot), act: text.substring(dot + 1) };
}

// Cette valeur désigne-t-elle un objet, quelque part ?
private method(bool) isTied(v: Json) {
    return match (v) {
        Object(o) => refIn(v) != null || o["calls"] != null || o.values().any(x => isTied(x));
        List(all) => all.any(x => isTied(x));
        else => false;
    };
}

// La même valeur, où chaque objet a son nouveau numéro. `to` rend null pour un objet qui n'est pas là : le lien est coupé.
method(Json) readdressed(v: Json, to: (int) => int?) {
    if (!isTied(v)) { return v; }
    if (let id = refIn(v)) { return if (let n = to(id)) refTo(n) else Json.Null; }
    if (v is List(all)) { return Json.List(all.map(x => readdressed(x, to)).filter(x => !(x is Null))); }
    let fields: Json[string] = [];
    for (let name, x in v.fields()) { fields[name] = if (name == "calls") recalled(x, to) else readdressed(x, to); }
    return Json.Object(fields);
}
private method(Json) recalled(v: Json, to: (int) => int?) {
    if (!(v is List)) { return v; }
    let all: Json[] = [];
    for (let x in v.items()) {
        let c = orderIn(x.text() ?? "") ?? { all.push(x); continue; };
        all.push(Json.Text(Order { entity: to(c.entity) ?? continue, kind: c.kind, act: c.act }.text()));
    }
    return Json.List(all);
}

// Le plus grand numéro que désigne ce composant : même si son objet n'est plus là, un nouveau ne doit pas le prendre.
method(int) highestTie(b: Block) {
    var id = if (b.fields.length == 1 && b.blocks.length == 0) refIn(Json.Object(b.fields)) ?? 0 else 0;
    for (let name, v in b.fields) {
        if (!(v is List)) { continue; }
        for (let x in v.items()) { id = max(id, (if (name == "calls") orderIn(x.text() ?? "")?.entity else refIn(x)) ?? 0); }
    }
    for (let c in b.blocks) { id = max(id, highestTie(c)); }
    return id;
}

// Donne un numéro neuf à chaque objet de ce bloc, et le retient dans `to`, par l'ancien.
method renumber(b: Block, fresh: () => int, to: int[int]) {
    if (isObject(b)) {
        if (let id = b.id) { to[id] = fresh(); }
        if (b.kind == "copy") { for (let of, here in idsIn(b)) { to[here] = fresh(); } }
    }
    for (let c in b.blocks) { if (isObject(c) || c.kind == "piece") { renumber(c, fresh, to); } }
}

// Le même bloc, avec ces numéros-là. Un objet qui n'y est pas garde le sien ; ou, si `isAlone`, ce qui le désigne est coupé : un modèle ne connaît pas sa scène.
method(Block) renumbered(b: Block, to: int[int], isAlone: bool) {
    let find = (id: int) => to[id] ?? (if (isAlone) null else id);
    let isOurs = isObject(b) || b.kind == "piece";
    let fields: Json[string] = [];
    for (let name, v in b.fields) {
        if (b.kind == "copy" && name == "ids") { fields[name] = Json.Text(idsText(idsIn(b), to)); continue; }
        // `calls` d'un bloc que l'on vient de lire : ailleurs, il est dans son champ.
        fields[name] = if (isOurs) v else if (name == "calls") recalled(v, find) else readdressed(v, find);
    }
    let all: Block[] = [];
    for (let c in b.blocks) {
        // De même, `door { entity = 12 }` est ici un bloc.
        let isRef = !isOurs && c.id == null && c.name == null && refIn(Json.Object(c.fields)) != null && c.blocks.length == 0;
        if (isRef) { fields[c.kind] = readdressed(Json.Object(c.fields), find); continue; }
        all.push(renumbered(c, to, isAlone));
    }
    return Block { kind: b.kind, id: if (isObject(b)) (if (let id = b.id) to[id] ?? id else null) else b.id, name: b.name, fields: fields, blocks: all, line: b.line };
}
private method(string) idsText(ids: int[int], to: int[int]) {
    let all: string[] = [];
    for (let of, here in ids) { all.push("${of}:${to[here] ?? here}"); }
    return all.join(" ");
}

// Ce bloc d'une scène est-il un objet ?
method(bool) isObject(b: Block) { return b.kind is "entity" or "copy"; }
