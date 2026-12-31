// Un monde est fait d'objets ; un objet, de composants. C'est ce qu'un jeu importe toujours.
//
//     import engine;
//
//     // Tourne sur lui-même.
//     class Spin extends Component {
//         var speed: double = 90;                 // en degrés par seconde
//         override method update(seconds: double) { entity().turn.y += speed * seconds; }
//     }
//
// L'éditeur assemble les objets, et un jeu peut aussi le faire lui-même :
//
//     let coin = world.add("Pièce", vec(0, 1, -3));
//     coin.add(Shape { form: Form.Ball, color: Color.Gold });
//     coin.add(Spin { speed: 180 });
import core;
import maths.space;
import platform.input;
import ui;

// --- Les composants ---

// Un morceau d'objet : ce qu'il montre, ce qu'il sait faire. Un jeu écrit les siens. Les champs que l'on voit de dehors se règlent dans l'éditeur,
// et sont gardés avec la scène ; un champ « private » ne sert que pendant le jeu.
abstract class Component {
    var isActive: bool = true;
    private weak var owner: Entity? = null;
    private var hasStarted: bool = false;

    // Une seule fois, quand le jeu commence ou que l'objet y arrive.
    method start() { }

    // À chaque pas du jeu. `seconds` est toujours court, un soixantième de seconde au plus.
    method update(seconds: double) { }

    // À chaque image, par-dessus la 3D : un score, un message.
    method paint(hud: Hud) { }

    method(Entity) entity() { return owner ?? throw EngineError { message: "ce composant n'est dans aucun objet" }; }
    method(World) world() { return entity().world(); }
    method say(text: string) { world().say(text); }

    // --- Pour Entity ---

    method join(e: Entity) {
        if (owner != null) { throw EngineError { message: "ce composant est déjà dans un objet" }; }
        owner = e;
    }
    method leave() { owner = null; }

    // Prend-il part au jeu en ce moment ?
    method(bool) isPlaying() { return isActive && (if (let e = owner) !e.isGone else false); }
    method begin() { if (!hasStarted && isPlaying()) { hasStarted = true; start(); } }
}

// Un composant dont ce programme-ci n'a pas la classe : l'éditeur n'a pas celles d'un jeu. Il garde ce qu'il contient, sans rien en faire.
class Unknown extends Component {
    let kind: string;
    let data: Json;
    let twin: Component?;                   // si sa classe hérite d'une classe du moteur, ce qu'il en montre : une forme, une lampe...

    constructor(kind: string, data: Json, twin: Component?) {
        this.kind = kind;
        this.data = data;
        this.twin = twin;
        if (data is Object(fields)) { if (let v = fields["isActive"]) { if (v is Bool(isOn)) { isActive = isOn; } } }
    }

    override method join(e: Entity) { super.join(e); twin?.join(e); }
    override method leave() { super.leave(); twin?.leave(); }
}

// Ce que montre ce composant : lui-même, sauf pour un Unknown.
method(Component) shown(p: Component) { return if (p is Unknown(u)) u.twin ?? p else p; }

class Entity {
    let id: int;                            // le même dans le fichier de la scène, et pendant le jeu
    var name: string;
    var place: Vec3;                        // son milieu, vu de l'objet qui le porte, ou du monde
    var turn: Vec3 = Vec3 { };              // penché vers nous (x), tourné comme une toupie (y), penché sur le côté (z)
    var size: Vec3 = Vec3 { x: 1, y: 1, z: 1 };
    var isGone: bool = false;
    private weak var home: World? = null;
    private weak var holder: Entity? = null;
    private let held: Entity[] = [];
    private let parts: Component[] = [];
    private var known: Pose = Pose { };     // sa dernière pose, et ce qui l'a donnée : la plupart des objets ne bougent pas
    private var knownPlace: Vec3 = Vec3 { };
    private var knownTurn: Vec3 = Vec3 { };
    private var knownSize: Vec3 = Vec3 { x: 1, y: 1, z: 1 };

    constructor(home: World, id: int, name: string, place: Vec3) {
        this.home = home;
        this.id = id;
        this.name = name;
        this.place = place;
    }

    method(World) world() { return home ?? throw EngineError { message: "« ${name} » n'est plus dans aucun monde" }; }

    // --- Ses composants ---

    // Lui ajoute ce composant, et le rend.
    method(T) add<T>(part: T) {
        part.join(this);
        parts.push(part);
        home?.change();
        return part;
    }

    // Son composant de cette classe : e.get<Shape>() ; null s'il n'en a pas.
    method(T?) get<T>() {
        for (let p in parts) { if (p is T(found)) { return found; } }
        for (let p in parts) { if (p is Unknown) { if (shown(p) is T(found)) { return found; } } }
        return null;
    }

    method(Component[]) all() { return parts; }

    // Met ce composant à la place de celui de ce rang ; null le retire.
    method replace(rank: int, part: Component?) {
        parts[rank].leave();
        home?.change();
        if (part == null) { parts.removeAt(rank); return; }
        part.join(this);
        parts[rank] = part;
    }

    // --- Ceux qu'il porte ---

    method(Entity?) parent() { return holder; }
    method(Entity[]) children() { return held; }

    // Est-il porté par cet autre, directement ou non ?
    method(bool) isIn(other: Entity) {
        var e = holder;
        while (e != null) { if (e == other) { return true; } e = e.holder; }
        return false;
    }

    // Un nouvel objet, que celui-ci porte : il bouge et tourne avec lui.
    method(Entity) carry(name: string, place: Vec3) { return world().add(name, place, this); }

    // --- Où il est ---

    method(Pose) ownPose() {
        if (place != knownPlace || turn != knownTurn || size != knownSize) {
            known = posed(place, turn, size);
            knownPlace = place;
            knownTurn = turn;
            knownSize = size;
        }
        return known;
    }

    // Dans le monde, une fois placé et tourné par tous ceux qui le portent.
    method(Pose) pose() { return if (let h = holder) h.pose().of(ownPose()) else ownPose(); }
    method(Vec3) worldPlace() { return if (let h = holder) h.pose().point(place) else place; }

    // Le met à cet endroit du monde.
    method moveTo(where: Vec3) { place = if (let h = holder) h.pose().within(where) ?? place else where; }

    // Le met à cette pose du monde, quel que soit celui qui le porte.
    method poseAs(p: Pose) {
        var own = p;
        if (let h = holder) {
            let o = h.pose();
            own = Pose { right: o.backward(p.right) ?? return, up: o.backward(p.up) ?? return, back: o.backward(p.back) ?? return, place: o.within(p.place) ?? return };
        }
        place = own.place;
        size = vec(own.right.length(), own.up.length(), own.back.length());
        turn = turnOf(own.right.unit(), own.up.unit(), own.back.unit());
    }

    // Le retire du monde avec ceux qu'il porte, à la fin de ce pas de jeu.
    method remove() {
        isGone = true;
        if (let w = home) { w.hasGone = true; }
    }

    // --- Pour World ---

    method hold(e: Entity, rank: int?) { e.holder = this; held.insert(rank ?? held.length, e); }
    method drop(e: Entity) { e.holder = null; if (let i = held.indexOf(e)) { held.removeAt(i); } }
    method forget() { home = null; }
}

// --- Le monde ---

// Le temps qu'il fait : le ciel et le soleil.
struct Sky {
    isReal: bool = true;                            // un vrai ciel, dont la couleur suit la hauteur du soleil ; sinon, une seule couleur
    color: Color = Color.Rgb(40, 46, 60, 255);      // celle-ci
    sunHeight: double = 45;                         // 90 au-dessus de nos têtes, 5 le soir, -10 la nuit
    sunTurn: double = 30;                           // de quel côté : 0 derrière nous, 90 à droite
    hasShadows: bool = true;
    ambient: double = 0.4;                          // la part de lumière qui reste à l'ombre, de 0 à 1
    fog: double = 0;                                // 0.02 en met un peu, 0.2 cache tout à vingt pas
    halo: double = 0.5;                             // de combien déborde ce qui éblouit
    exposure: double = 1;                           // plus grand, tout est plus clair

    // Vers le soleil.
    method(Vec3) sun() {
        let h = radians(sunHeight);
        let t = radians(sunTurn);
        return vec(cos(h) * sin(t), sin(h), cos(h) * cos(t));
    }
}

// Ce que le monde sait d'une classe de composants.
class Kind {
    let name: string;
    let read: (Json) => Component;
    let suits: (Component) => bool;

    // Un composant neuf.
    method(Component) make() { return read(parseJson("{}")); }
}

// Tous les composants d'une classe.
private interface Kept { }
private class Group<T> implements Kept {
    let parts: T[] = [];
    let same: Component[] = [];             // les mêmes ; T peut être une interface, qui ne dit pas si le composant joue
}

// Ce qui est écrit d'une scène.
private struct SavedPart { kind: string; data: Json; }
private struct SavedEntity { id: int; name: string; place: Vec3 = Vec3 { }; turn: Vec3 = Vec3 { }; size: Vec3 = Vec3 { x: 1, y: 1, z: 1 }; parts: SavedPart[] = []; children: SavedEntity[] = []; }
private struct SavedWorld { sky: Sky; entities: SavedEntity[]; }

class World {
    let input: Input;
    var sky: Sky = Sky { };
    var hasGone: bool = false;
    var changes: int = 0;                   // combien de fois un objet ou un composant est arrivé ou parti
    var isShadow: bool = false;             // le reflet d'un monde qui est dans un autre programme : ses propres objets ont des numéros négatifs
    var folder: string = "";                // celui du jeu, d'où partent les chemins ; vide : le dossier où l'on est
    var hear: ((string) => void)? = null;   // qui écoute ce que disent les composants
    var foreign: ((string, Json) => Component)? = null;         // que faire d'un composant d'une classe inconnue ; null : c'est une faute
    private var roots: Entity[] = [];
    private var flat: Entity[]? = null;     // tous les objets, chacun avant ceux qu'il porte
    private var running: Component[]? = null;       // et tous leurs composants, dans le même ordre
    private let groups: Kept[] = [];        // ceux de chaque classe que l'on a demandée
    private let named: Entity[string] = []; // les objets que l'on a cherchés par leur nom
    private let kinds: Kind[] = [];
    private var lastId: int = 0;
    private var lowestId: int = 0;
    private var next: string? = null;       // la scène demandée par un composant

    constructor(input: Input) {
        this.input = input;
        know<Shape>("Shape");
        know<Figure>("Figure");
        know<Lamp>("Lamp");
        know<Eye>("Eye");
    }

    // Écrit cette ligne dans le journal de l'éditeur, ou dans le terminal.
    method say(text: string) { if (let h = hear) { h(text); } else { println(text); } }

    // --- Ses objets ---

    // Un nouvel objet, vide, à cet endroit.
    method(Entity) add(name: string, place: Vec3) { return add(name, place, null); }
    method(Entity) add(name: string, place: Vec3, parent: Entity?) {
        let e = Entity(this, freshId(), name, place);
        settle(e, parent, null);
        return e;
    }

    // Le premier objet qui porte ce nom. Le chercher à chaque pas ne coûte rien : le monde le retient.
    method(Entity?) find(name: string) {
        if (let e = named[name]) { if (!e.isGone && e.name == name) { return e; } }
        let e = all().find(x => !x.isGone && x.name == name);
        if (e != null) { named[name] = e; }
        return e;
    }
    method(Entity?) find(id: int) { return all().find(e => e.id == id); }

    // Ceux que personne ne porte.
    method(Entity[]) tops() { return roots; }

    // Tous, chacun avant ceux qu'il porte.
    method(Entity[]) all() {
        if (let known = flat) { return known; }
        let list: Entity[] = [];
        for (let e in roots) { gather(e, list); }
        flat = list;
        return list;
    }
    private static method gather(e: Entity, list: Entity[]) {
        list.push(e);
        for (let c in e.children()) { gather(c, list); }
    }

    // Tous leurs composants, dans le même ordre. À ne pas changer.
    method(Component[]) components() {
        if (let known = running) { return known; }
        let list: Component[] = [];
        for (let e in all()) { list.pushAll(e.all()); }
        running = list;
        return list;
    }

    // Tous les composants de cette classe, ou qui suivent cette interface : world.every<Solid>().
    method(T[]) every<T>() {
        let g = groupOf<T>();
        let found: T[] = [];
        for (let i, p in g.same) { if (p.isPlaying()) { found.push(g.parts[i]); } }
        return found;
    }

    // De même, avec ceux qui ne servent pas en ce moment. Rien n'est recopié : à ne pas changer.
    method(T[]) group<T>() { return groupOf<T>().parts; }

    private method(Group<T>) groupOf<T>() {
        for (let g in groups) { if (g is Group<T>(known)) { return known; } }
        let g = Group<T> { };
        for (let p in components()) { if (shown(p) is T(t)) { g.parts.push(t); g.same.push(p); } }
        groups.push(g);
        return g;
    }

    // Un objet ou un composant arrive ou s'en va : ce que l'on savait ne vaut plus. Qui suivait une de ces listes finit son tour avec l'ancienne.
    method change() {
        changes++;
        flat = null;
        running = null;
        if (groups.length > 0) { groups.clear(); }
        if (named.length > 0) { named.clear(); }
    }

    // Le donne à porter à cet objet, ou à personne, à ce rang parmi les autres. Il garde sa place par rapport à celui qui le porte.
    method put(e: Entity, parent: Entity?, rank: int?) {
        take(e);
        settle(e, parent, rank);
    }

    private method settle(e: Entity, parent: Entity?, rank: int?) {
        if (parent != null) { parent.hold(e, rank); } else if (rank != null) { roots.insert(rank, e); } else { roots.push(e); }
        change();
    }

    private method take(e: Entity) {
        if (let p = e.parent()) { p.drop(e); } else if (let i = roots.indexOf(e)) { roots.removeAt(i); }
        change();
    }

    // Le retire tout de suite, avec ceux qu'il porte. Pendant le jeu, un composant écrit plutôt entity().remove().
    method delete(e: Entity) {
        take(e);
        e.forget();
    }

    method(int) freshId() {
        if (isShadow) { lowestId--; return lowestId; }
        lastId++;
        return lastId;
    }

    // Son rang parmi ceux que porte le même objet.
    method(int) rankOf(e: Entity) { return (if (let p = e.parent()) p.children() else roots).indexOf(e) ?? 0; }

    // --- Le jeu ---

    // Fait commencer les composants qui n'ont pas commencé : tous connaissent alors le monde entier, avant le premier pas et la première image.
    method begin() { for (let p in components()) { p.begin(); } }

    method update(seconds: double) {
        begin();
        for (let p in components()) { if (p.isPlaying()) { p.update(seconds); } }       // un composant ajouté pendant ce pas attend le suivant
        if (hasGone) { sweep(); }
        if (let s = next) { next = null; load(folder + s); }
    }

    // Retire tous ceux qui sont partis pendant ce pas.
    private method sweep() {
        hasGone = false;
        for (let e in all().filter(x => x.isGone)) {
            if (let p = e.parent()) { p.drop(e); }
            e.forget();
        }
        roots = roots.filter(e => !e.isGone);
        change();
    }

    // Passe à cette scène à la fin de ce pas de jeu : world().open("scenes/niveau 2.json").
    method open(scene: string) { next = scene; }

    // --- Les classes de composants ---

    // Une classe que le jeu a écrite : world.know<Spin>("Spin"). L'éditeur s'en charge, dans components.gp.
    method know<T>(name: string) {
        kinds.push(Kind { name: name, read: d => fromJson<T>(d), suits: p => p is T });
    }
    method(Kind[]) known() { return kinds; }

    // Le nom de la classe de ce composant.
    method(string) kindOf(p: Component) {
        if (p is Unknown(u)) { return u.kind; }
        var best: Kind? = null;
        for (let k in kinds) { if (k.suits(p) && (best == null || best.suits(k.make()))) { best = k; } }     // la plus précise, si l'une hérite d'une autre
        return best?.name ?? throw EngineError { message: "un composant de « ${p.entity().name} » est d'une classe inconnue : il manque world.know<...>(\"...\")" };
    }

    // Ce qu'il contient : une copie, que l'on peut changer.
    method(Json) dataOf(p: Component) { return parseJson(if (p is Unknown(u)) toJson(u.data) else toJson(p)); }

    method(Component) read(kind: string, data: Json) {
        let k = kinds.find(x => x.name == kind);
        if (k == null) { if (let make = foreign) { return make(kind, data); } }
        if (k == null) { throw EngineError { message: "la scène contient un composant « ${kind} » inconnu : il manque world.know<${kind}>(\"${kind}\")" }; }
        return k.read(data);
    }

    // --- Garder une scène dans un fichier ---

    private method(SavedEntity) saved(e: Entity) {
        return SavedEntity { id: e.id, name: e.name, place: e.place, turn: e.turn, size: e.size,
            parts: e.all().map(p => SavedPart { kind: kindOf(p), data: if (p is Unknown(u)) u.data else dataOf(p) }), children: e.children().map(c => saved(c)) };
    }

    // `isCopy` : c'est un autre objet, qui lui ressemble.
    private method(Entity) made(s: SavedEntity, isCopy: bool) {
        let e = Entity(this, if (isCopy) freshId() else s.id, s.name, s.place);
        lastId = max(lastId, s.id);
        e.turn = s.turn;
        e.size = s.size;
        for (let p in s.parts) { e.add(read(p.kind, p.data)); }
        for (let c in s.children) { e.hold(made(c, isCopy), null); }
        return e;
    }

    // Un objet et ceux qu'il porte, en texte ; puis le même, remis dans le monde.
    method(string) textOf(e: Entity) { return toJson(saved(e)); }
    method(Entity) fromText(text: string, parent: Entity?, rank: int?, isCopy: bool) {
        let e = made(fromJson<SavedEntity>(text), isCopy);
        settle(e, parent, rank);
        return e;
    }

    method(string) toText() { return toJson(SavedWorld { sky: sky, entities: roots.map(e => saved(e)) }, 2); }
    // De même, sur une seule ligne : trois fois moins long, pour une copie que personne ne lira.
    method(string) copyText() { return toJson(SavedWorld { sky: sky, entities: roots.map(e => saved(e)) }); }

    // Remplace tout ce que contient ce monde par cette scène.
    method fromText(text: string) {
        try {
            let s = fromJson<SavedWorld>(text);
            lastId = 0;
            for (let e in s.entities) { lastId = max(lastId, highest(e)); }
            let read = s.entities.map(e => made(e, false));
            for (let e in roots) { e.forget(); }
            roots = read;
            change();
            sky = s.sky;
        } catch (e: JsonError) {
            throw EngineError { message: "cette scène ne se lit pas : ${e.message}" };
        }
    }
    private static method(int) highest(s: SavedEntity) {
        var id = s.id;
        for (let c in s.children) { id = max(id, highest(c)); }
        return id;
    }

    method save(path: string) { if (!writeFile(path, toText())) { throw EngineError { message: "impossible d'écrire « ${path} »" }; } }
    method load(path: string) { fromText(readFile(path) ?? throw EngineError { message: "impossible de lire « ${path} »" }); }
}

// --- Ce qui se voit ---

enum Form { Box, Ball, Tube, Cone, Plane }

// De quoi une forme est faite.
enum Matter { Plain, Polished, Metal, Glass, Light }

// Ce que l'on voit d'un objet : une forme d'un mètre, à la taille de l'objet.
class Shape extends Component {
    var form: Form = Form.Box;
    var color: Color = Color.Rgb(200, 200, 205, 255);
    var matter: Matter = Matter.Plain;
    var rough: double = 0.2;                // pour ce qui est poli, en métal ou en verre : de 0, un miroir, à 1, tout mat
    var power: double = 3;                  // pour ce qui est fait de lumière : au-delà de 1, elle déborde
    var hasGrid: bool = false;              // des lignes tous les mètres, pour voir les tailles
    var picture: string = "";               // une image collée dessus : images/herbe.png
    var tiles: double = 1;                  // combien de fois elle se répète
}

// Un modèle fait avec Blender ou un autre logiciel : .glb, .gltf ou .obj.
class Figure extends Component {
    var file: string = "";                  // modeles/robot.glb
    var motion: string = "";                // le mouvement qu'il fait, s'il est animé : Walk
    var pace: double = 1;                   // à quelle vitesse
    private var time: double = 0;

    override method update(seconds: double) { time += seconds * pace; }

    // Change de mouvement, et le reprend au début.
    method play(name: string) { if (name != motion) { motion = name; time = 0; } }
    method(double) moment() { return time; }
}

// Une lumière, qui éclaire tout autour d'elle ; ou un projecteur, qui éclaire vers le bas tant qu'on ne le tourne pas.
class Lamp extends Component {
    var color: Color = Color.Rgb(255, 220, 170, 255);
    var power: double = 3;                  // sa force à un mètre : deux fois plus loin, elle éclaire quatre fois moins
    var beam: double = 0;                   // pour en faire un projecteur : de combien il s'ouvre, en degrés, comme 45
    var reach: double = 0;                  // jusqu'où elle éclaire, en mètres ; 0 : aussi loin que cela se voit
    var hasShadows: bool = true;            // ce qu'elle éclaire fait de l'ombre

    method(Vec3) way() { return entity().pose().way(vec(0, -1, 0)).unit(vec(0, -1, 0)); }
}

// L'œil du joueur. Le premier du monde est celui qui sert.
class Eye extends Component {
    var height: double = 0;                 // au-dessus du milieu de l'objet
    var pitch: double = 0;                  // de combien il lève la tête
    var angle: double = 70;                 // ce qu'il voit de haut en bas, en degrés

    method(Vec3) place() { return entity().worldPlace().plus(vec(0, height, 0)); }

    // Ce qu'il voit, selon où est l'objet et de quel côté il est tourné.
    method(Camera) camera() {
        let b = entity().pose().back.unit();
        return Camera { place: place(), yaw: degrees(atan2(b.x, b.z)), pitch: max(-89.9, min(89.9, degrees(asin(max(-1, min(1, -b.y)))) + pitch)), angle: angle };
    }
}
