// Un monde est fait d'objets ; un objet, de composants. C'est ce qu'un jeu importe toujours.
//
//     import engine;
//
//     // Tourne sur lui-même.
//     class Spin extends Component {
//         var speed: double = 90;                 // en degrés par seconde
//         override method update(seconds: double) { entity().rotation.y += speed * seconds; }
//     }
//
// L'éditeur assemble les objets, et un jeu peut aussi le faire lui-même :
//
//     let coin = world.add("Pièce", vec(0, 1, -3));
//     coin.add(Shape { form: Form.Ball, color: Color.Gold });
//     coin.add(Spin { speed: 180 });
import blocks;
import core;
import maths.space;
import platform.input;
import template;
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

    // Un autre objet touche le sien, ou entre dans sa zone ; puis ne le touche plus. Il faut que les deux aient un Collider, un RigidBody, un Trigger ou un CharacterController, et
    // que l'un des deux bouge : un RigidBody ou un CharacterController.
    method touched(other: Entity) { }
    method left(other: Entity) { }

    // À chaque image, par-dessus la 3D : un score, un message.
    method paint(hud: Hud) { }

    method(Entity) entity() { return owner ?? throw EngineError { message: "ce composant n'est dans aucun objet" }; }
    method(World) world() { return entity().world(); }
    method(Input) input() { return world().input; }
    method say(text: string) { world().say(text); }

    // Fait cela dans tant de secondes : after(2, () => { entity().remove(); }). Si l'objet est parti d'ici là, il ne se passe rien.
    method after(seconds: double, action: () => void) { world().later(seconds, this, action); }

    // Fait entendre ce fichier, .wav ou .ogg, là où est l'objet : playSound("sons/pièce.ogg"). S'il s'en va, le son finit où il était.
    method playSound(file: string) { playSound(file, 1); }
    // `volume` : 1 pour le son tel quel, 0.5 deux fois moins fort. `range` : jusqu'où on l'entend, en mètres ; 0, partout pareil.
    method playSound(file: string, volume: double) { playSound(file, volume, 30); }
    method playSound(file: string, volume: double, range: double) { world().sounds?.play(file, entity(), volume, range); }

    // --- Pour Entity ---

    method join(e: Entity) {
        if (owner != null) { throw EngineError { message: "ce composant est déjà dans un objet" }; }
        owner = e;
    }
    method leave() { owner = null; }
    // Son objet est-il encore dans le monde ?
    method(bool) isThere() { return if (let e = owner) !e.isGone && e.isHome() else false; }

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
    var position: Vec3;                     // son milieu, vu de l'objet qui le porte, ou du monde
    var rotation: Vec3 = Vec3 { };          // penché vers nous (x), tourné comme une toupie (y), penché sur le côté (z)
    var scale: Vec3 = Vec3 { x: 1, y: 1, z: 1 };
    var isGone: bool = false;
    var template: string = "";              // pour un exemplaire, le fichier de son modèle : objets/pièce.prefab
    var origin: int = 0;                    // le numéro, dans ce modèle, de l'objet dont il est la copie
    var lost: Block? = null;                // ce que la scène disait de lui, si son modèle manque : il est gardé tel quel
    private weak var first: Entity? = null; // l'exemplaire dont il fait partie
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
        this.position = place;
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
    method(Entity) addChild(name: string, place: Vec3) { return world().add(name, place, this); }

    // --- Son modèle ---

    // L'exemplaire dont il fait partie : lui-même, ou celui qui le porte. null s'il ne vient d'aucun modèle.
    method(Entity?) head() { return first; }

    // Fait-il partie d'un exemplaire, sans en être le premier objet ?
    method(bool) isPiece() { return first != null && first != this; }

    // --- Où il est ---

    method(Pose) ownPose() {
        if (position != knownPlace || rotation != knownTurn || scale != knownSize) {
            known = posed(position, rotation, scale);
            knownPlace = position;
            knownTurn = rotation;
            knownSize = scale;
        }
        return known;
    }

    // Dans le monde, une fois placé et tourné par tous ceux qui le portent.
    method(Pose) pose() { return if (let h = holder) h.pose().of(ownPose()) else ownPose(); }
    method(Vec3) worldPosition() { return if (let h = holder) h.pose().point(position) else position; }

    // Le met à cet endroit du monde.
    method moveTo(where: Vec3) { position = if (let h = holder) h.pose().within(where) ?? position else where; }

    // Le met à cette pose du monde, quel que soit celui qui le porte.
    method poseAs(p: Pose) {
        var own = p;
        if (let h = holder) {
            let o = h.pose();
            own = Pose { right: o.backward(p.right) ?? return, up: o.backward(p.up) ?? return, back: o.backward(p.back) ?? return, place: o.within(p.place) ?? return };
        }
        position = own.place;
        scale = vec(own.right.length(), own.up.length(), own.back.length());
        rotation = turnOf(own.right.unit(), own.up.unit(), own.back.unit());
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
    method(bool) isHome() { return home != null; }
    // Fait partie de cet exemplaire ; null : ne vient plus d'aucun modèle.
    method follow(head: Entity?, origin: int, template: string) { first = head; this.origin = origin; this.template = template; }
}

// --- Le monde ---

// Le temps qu'il fait : le ciel et le soleil.
struct Sky {
    isReal: bool = true;                            // un vrai ciel, dont la couleur suit la hauteur du soleil ; sinon, une seule couleur
    color: Color = Color.Rgb(40, 46, 60, 255);      // celle-ci
    sunHeight: double = 45;                         // en degrés, de -90 à 90 : 90 au-dessus de nos têtes, 5 le soir, -10 la nuit
    sunTurn: double = 30;                           // de quel côté, en degrés, de 0 à 360 : 0 derrière nous, 90 à droite
    hasShadows: bool = true;
    ambient: double = 0.4;                          // la part de lumière qui reste à l'ombre, de 0 à 1
    fog: double = 0;                                // de 0 à 0.2 : 0.02 en met un peu, 0.2 cache tout à vingt pas
    halo: double = 0.5;                             // de combien déborde ce qui éblouit, de 0 à 2
    exposure: double = 1;                           // de 0 à 4 : plus grand, tout est plus clair

    // Vers le soleil.
    method(Vec3) sun() {
        let h = radians(sunHeight);
        let t = radians(sunTurn);
        return vec(cos(h) * sin(t), sin(h), cos(h) * cos(t));
    }
}

// Ce que rencontre un rayon.
struct Hit {
    entity: Entity;
    point: Vec3;                            // en quel point,
    normal: Vec3;                           // vers où regarde la surface,
    distance: double;                       // et à quelle distance
}

// Ce qui fait tomber les objets et sait lesquels se touchent. physics.gp le donne au monde.
interface Forces {
    method step(world: World, seconds: double);
    method(Hit?) ray(world: World, from: Vec3, way: Vec3, far: double);
    method(Entity[]) near(world: World, place: Vec3, radius: double);
}

// Ce qui fait entendre les sons. audio.gp le donne au monde.
interface Sounds {
    method play(file: string, from: Entity?, volume: double, reach: double);
    method step(world: World, seconds: double);
    method hold();                          // tout se tait jusqu'au prochain step
}

// Ce qu'un composant a demandé pour plus tard.
private class Later { var left: double; let part: Component; let action: () => void; }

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
struct SavedPart { kind: string; data: Json; }

let VERSION = 1;                            // celle de l'écriture des scènes, que dit leur première ligne
private let WORDS = ["scene", "prefab", "sky", "entity", "copy", "piece", "change"];        // ce qu'une scène dit d'elle-même : aucun composant ne s'appelle ainsi

class World {
    let input: Input;
    var sky: Sky = Sky { };
    var hasGone: bool = false;
    var changes: int = 0;                   // combien de fois un objet ou un composant est arrivé ou parti
    var isShadow: bool = false;             // le reflet d'un monde qui est dans un autre programme : ses propres objets ont des numéros négatifs
    var gravity: double = 9.81;             // de combien tombe plus vite, à chaque seconde, ce qui tombe : 1.6 sur la Lune, 0 dans l'espace
    var forces: Forces? = null;
    var sounds: Sounds? = null;
    var volume: double = 1;                 // la force de tous les sons ensemble, de 0 à 1
    var folder: string = "";                // celui du jeu, d'où partent les chemins ; vide : le dossier où l'on est
    let problems: string[] = [];            // ce qui manquait en lisant une scène
    var hear: ((string) => void)? = null;   // qui écoute ce que disent les composants
    var foreign: ((string, Json) => Component)? = null;         // que faire d'un composant d'une classe inconnue ; null : c'est une faute
    var foreignFresh: ((string) => Json?)? = null;              // et ce qu'en contient un neuf, si quelqu'un le sait
    private var roots: Entity[] = [];
    private var flat: Entity[]? = null;     // tous les objets, chacun avant ceux qu'il porte
    private var running: Component[]? = null;       // et tous leurs composants, dans le même ordre
    private let groups: Kept[] = [];        // ceux de chaque classe que l'on a demandée
    private let named: Entity[string] = []; // les objets que l'on a cherchés par leur nom
    private var kinds: Kind[] = [];
    private var fresh: Json[string] = [];   // ce que contient un composant neuf de chaque classe
    private var templates: Template[string] = [];   // les modèles déjà lus
    private var opening: string[] = [];     // ceux que l'on est en train de lire, l'un dans l'autre
    private var lastId: int = 0;
    private var lowestId: int = 0;
    private var next: string? = null;       // la scène demandée par un composant
    private var waiting: Later[] = [];

    constructor(input: Input) {
        this.input = input;
        know<Shape>("Shape");
        know<Model>("Model");
        know<Light>("Light");
        know<Camera>("Camera");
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

    // Tous les composants de cette classe, ou qui suivent cette interface : world.every<Collider>().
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
        if (waiting.length > 0) { hurry(seconds); }
        if (hasGone) { sweep(); }
        if (let f = forces) { f.step(this, seconds); }
        if (hasGone) { sweep(); }
        if (let s = next) { next = null; load(folder + s); }
    }

    // Voir Component.after.
    method later(seconds: double, part: Component, action: () => void) { waiting.push(Later { left: seconds, part: part, action: action }); }

    // Fait ce dont l'heure est venue, dans l'ordre où cela devait arriver. Ce qui est demandé entre-temps attend au moins le prochain pas.
    private method hurry(seconds: double) {
        let due: Later[] = [];
        let rest: Later[] = [];
        for (let w in waiting) {
            if (!w.part.isThere()) { continue; }
            w.left -= seconds;
            if (w.left <= 1e-9) { due.push(w); } else { rest.push(w); }
        }
        waiting = rest;
        due.sortBy(w => w.left);
        for (let w in due) { if (w.part.isThere()) { let f = w.action; f(); } }
    }

    // Fait entendre ce fichier, .wav ou .ogg, partout pareil : une musique, le bruit d'un bouton.
    method playSound(file: string) { playSound(file, 1); }
    method playSound(file: string, volume: double) { sounds?.play(file, null, volume, 0); }

    // Le premier objet que l'on rencontre en partant de là dans cette direction, à cent mètres au plus ; null s'il n'y en a pas. Seuls comptent ceux que l'on
    // touche, avec un Collider, un RigidBody ou un CharacterController. Qui part de dedans un objet ne le voit pas : world().raycast(camera.position(), camera.view().front()).
    method(Hit?) raycast(from: Vec3, way: Vec3) { return ray(from, way, 100); }
    method(Hit?) ray(from: Vec3, way: Vec3, far: double) { return forces?.ray(this, from, way, far); }

    // Les objets que l'on touche à moins de cette distance de là : ce que souffle une explosion.
    method(Entity[]) near(place: Vec3, radius: double) { return forces?.near(this, place, radius) ?? []; }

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

    // Passe à cette scène à la fin de ce pas de jeu : world().loadScene("scenes/niveau 2.scene").
    method loadScene(scene: string) { next = scene; }

    // --- Les classes de composants ---

    // Une classe que le jeu a écrite : world.know<Spin>("Spin"). L'éditeur s'en charge, dans components.gp.
    method know<T>(name: string) {
        if (WORDS.contains(name)) { throw EngineError { message: "« ${name} » est un mot des scènes : donne un autre nom à ce composant" }; }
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

    method(SavedPart[]) partsOf(e: Entity) { return e.all().map(p => SavedPart { kind: kindOf(p), data: if (p is Unknown(u)) u.data else dataOf(p) }); }

    // Ce que contient un composant neuf de cette classe ; null si personne ne le sait.
    private method(Json?) freshOf(kind: string) {
        if (let known = fresh[kind]) { return known; }
        let k = kinds.find(x => x.name == kind);
        if (k == null) { return if (let f = foreignFresh) f(kind) else null; }
        let data = dataOf(k.make());
        fresh[kind] = data;
        return data;
    }

    // Ce composant, dans une scène. Seuls y sont les champs que l'on a réglés : les autres suivent la classe, même si elle change.
    method(Block) blockOf(p: SavedPart) { return Block { kind: p.kind, fields: if (let f = freshOf(p.kind)) differences(f, p.data) else p.data.fields() }; }

    // Cet objet et ceux qu'il porte, dans une scène.
    method(Block) blockOf(e: Entity) { return blockOf(e, false); }
    // `isWhole` écrit tout d'un exemplaire, comme s'il n'avait pas de modèle.
    private method(Block) blockOf(e: Entity, isWhole: bool) {
        if (!isWhole && (e.lost != null || e.head() == e)) { return copyBlock(e); }
        let b = Block { kind: "entity", id: e.id, name: e.name, fields: spotOf(e) };
        if (e.scale != vec(1, 1, 1)) { b.fields["scale"] = pointOf(e.scale); }
        for (let p in partsOf(e)) { b.blocks.push(blockOf(p)); }
        for (let c in e.children()) { b.blocks.push(blockOf(c, isWhole)); }
        return b;
    }
    private static method(Json[string]) spotOf(e: Entity) {
        let all: Json[string] = [];
        if (e.position != Vec3 { }) { all["position"] = pointOf(e.position); }
        if (e.rotation != Vec3 { }) { all["rotation"] = pointOf(e.rotation); }
        return all;
    }

    // Ce qu'il faut retenir d'un exemplaire : son modèle, les numéros de ses objets, et ce qu'il a de différent. Voir template.gp.
    private method(Block) copyBlock(e: Entity) {
        let all = Block { kind: "copy", id: e.id, name: e.template, fields: ["name": Json.Text(e.name)] };
        for (let name, value in spotOf(e)) { all.fields[name] = value; }
        if (let b = e.lost) {
            for (let name, value in b.fields) { if (!(name is "name" or "position" or "rotation")) { all.fields[name] = value; } }
            all.blocks.pushAll(b.blocks);
            return all;
        }
        let t = templateOf(e.template);
        let ids: string[] = [];
        let isThere: bool[int] = [];
        let pieces: Block[] = [];
        for (let p in piecesOf(e)) {
            isThere[p.origin] = true;
            if (p != e) { ids.push("${p.origin}:${p.id}"); }
            let c = changeOf(this, p, t) ?? continue;
            if (p != e) { pieces.push(c); continue; }
            for (let name, value in c.fields) { all.fields[name] = value; }
            all.blocks.pushAll(c.blocks);
        }
        all.blocks.pushAll(pieces);
        if (ids.length > 0) { all.fields["ids"] = Json.Text(ids.join(" ")); }
        let gone = t.home.all().filter(o => !(isThere[o.id] ?? false));
        if (gone.length > 0) { all.fields["gone"] = Json.List(gone.map(o => Json.Int(o.id))); }
        return all;
    }

    // Cet exemplaire a-t-il quelque chose de différent de son modèle ?
    method(bool) isDifferent(e: Entity) {
        let b = blockOf(e);
        return b.blocks.length > 0 || ["scale", "gone", "hasOwnParts"].any(name => b.fields.contains(name));
    }

    // L'objet que décrit ce bloc. `isCopy` : c'est un autre, qui lui ressemble.
    private method(Entity) made(b: Block, isCopy: bool) {
        let id = if (isCopy) freshId() else b.id ?? throw BlocksError { message: "ligne ${b.line} : il manque le numéro de cet objet, comme entity 12 \"Arbre\"", line: b.line };
        lastId = max(lastId, id);
        if (b.kind == "copy") { return copied(b, id, isCopy); }
        let e = Entity(this, id, b.name ?? "", pointIn(b, "position") ?? Vec3 { });
        e.rotation = pointIn(b, "rotation") ?? e.rotation;
        e.scale = pointIn(b, "scale") ?? e.scale;
        addAll(e, b, isCopy);
        return e;
    }

    // Lui donne les composants et les objets qui sont dans ce bloc.
    private method addAll(e: Entity, b: Block, isCopy: bool) {
        for (let c in b.blocks) {
            if (isObject(c)) { e.hold(made(c, isCopy), null); } else if (!WORDS.contains(c.kind)) { e.add(readPart(c)); }
        }
    }
    private static method(bool) isObject(b: Block) { return b.kind is "entity" or "copy"; }

    private method(Component) readPart(b: Block) {
        try { return read(b.kind, b.data()); } catch (e: JsonError) { throw BlocksError { message: "ligne ${b.line}, ${b.kind} : ${e.message}", line: b.line }; }
    }

    // Un objet et ceux qu'il porte, en texte ; puis le même, remis dans le monde.
    method(string) textOf(e: Entity) { return Block { blocks: [blockOf(e)] }.text(); }
    // De même, sans modèle : pour qui n'a pas à le lire.
    method(string) wholeTextOf(e: Entity) { return Block { blocks: [blockOf(e, true)] }.text(); }
    method(Entity) fromText(text: string, parent: Entity?, rank: int?, isCopy: bool) {
        let b = parseBlocks(text).blocks.find(x => isObject(x)) ?? throw BlocksError { message: "il n'y a aucun objet", line: 0 };
        if (!isCopy) { lastId = max(lastId, highest(b)); }
        let e = made(b, isCopy);
        settle(e, parent, rank);
        return e;
    }

    // Toute la scène, telle qu'elle s'enregistre.
    method(string) toText() {
        let all = [Block { kind: "scene", id: VERSION }, Block { kind: "sky", fields: differences(parseJson(toJson(Sky { })), parseJson(toJson(sky))) }];
        all.pushAll(roots.map(e => blockOf(e)));
        return Block { blocks: all }.text();
    }

    // Remplace tout ce que contient ce monde par cette scène.
    method fromText(text: string) {
        try {
            let doc = openedText(text, "scene");
            let sky = if (let b = doc.first("sky")) fromJson<Sky>(b.data()) else Sky { };
            fill(sky, doc.blocks.filter(b => isObject(b)));
        } catch (e: BlocksError) {
            throw EngineError { message: "cette scène ne se lit pas : ${e.message}" };
        } catch (e: JsonError) {
            throw EngineError { message: "cette scène ne se lit pas : son ciel, ${e.message}" };
        }
    }
    private method fill(sky: Sky, all: Block[]) {
        lastId = 0;
        for (let b in all) { lastId = max(lastId, highest(b)); }
        let read = all.map(b => made(b, false));
        for (let e in roots) { e.forget(); }
        roots = read;
        change();
        this.sky = sky;
    }

    // Le plus grand numéro d'objet de ce bloc.
    private static method(int) highest(b: Block) {
        var id = if (isObject(b)) b.id ?? 0 else 0;
        if (b.kind == "copy") { for (let of, here in idsIn(b)) { id = max(id, here); } }
        for (let c in b.blocks) { if (isObject(c) || c.kind == "piece") { id = max(id, highest(c)); } }
        return id;
    }

    // --- Les objets modèles : voir template.gp ---

    // Un nouvel exemplaire de cet objet modèle : world().instantiate("objets/pièce.prefab", place).
    method(Entity) instantiate(path: string, place: Vec3) { return copyOf(path, place, null); }
    method(Entity) copyOf(path: string, place: Vec3, parent: Entity?) {
        let t = templateOf(path);
        let e = pieceOf(t, t.root, Copying { isNew: true }, path, null);
        e.position = place;
        settle(e, parent, null);
        return e;
    }

    // Tous les objets de cet exemplaire qui viennent de son modèle, le premier d'abord.
    method(Entity[]) piecesOf(head: Entity) {
        let all: Entity[] = [];
        gather(head, all);
        return all.filter(e => e.head() == head);
    }

    // L'objet du modèle dont celui-ci est la copie, et ce que contiennent ses composants ; null s'il ne vient d'aucun modèle.
    method(Entity?) originalOf(e: Entity) { return if (let h = e.head()) templateOf(h.template).pieces[e.origin] else null; }
    method(SavedPart[]) originalParts(e: Entity) { return if (let h = e.head()) templateOf(h.template).parts[e.origin] ?? [] else []; }

    // Le modèle `path` est-il `other`, ou s'en sert-il ? Un modèle ne peut pas se contenir lui-même.
    method(bool) isMadeOf(path: string, other: string) { return path == other || templateOf(path).home.all().any(e => e.template == other); }

    // Remet cet exemplaire comme son modèle, à la même place.
    method(Entity) renew(e: Entity) { return again(e, e.template); }
    private method(Entity) again(e: Entity, path: string) {
        let t = templateOf(path);
        let n = pieceOf(t, t.root, Copying { ids: [t.root.id: e.id] }, path, null);
        n.name = e.name;
        n.position = e.position;
        n.rotation = e.rotation;
        let parent = e.parent();
        let rank = rankOf(e);
        delete(e);
        settle(n, parent, rank);
        return n;
    }

    // Garde cet objet dans ce fichier, avec ceux qu'il porte, comme modèle ; il en devient le premier exemplaire.
    method(Entity) toTemplate(e: Entity, path: string) {
        let w = workshop([]);
        w.fromText(textOf(e), null, null, true).position = Vec3 { };
        w.writeTemplate(path);
        templates.remove(path);
        return again(e, path);
    }

    // Donne à son modèle tout ce que cet exemplaire a de différent : les autres le suivront.
    method(Entity) teach(e: Entity) {
        let path = e.template;
        let old = templateOf(path);
        let t = opened(path);                   // un autre, que l'on peut changer
        let w = t.home;
        let isThere: bool[int] = [];
        for (let p in piecesOf(e)) {
            isThere[p.origin] = true;
            if (changeOf(this, p, old) == null) { continue; }
            let o = t.pieces[p.origin] ?? continue;
            if (p != e) { o.name = p.name; o.position = p.position; o.rotation = p.rotation; }
            o.scale = p.scale;
            while (o.all().length > 0) { o.replace(o.all().length - 1, null); }
            for (let s in partsOf(p)) { o.add(w.read(s.kind, s.data)); }
            for (let c in p.children()) { if (c.head() != e) { w.fromText(textOf(c), o, null, true); } }
        }
        for (let id, o in t.pieces) { if (!(isThere[id] ?? false) && (o.parent() == null || (isThere[o.parent()!.id] ?? false))) { w.delete(o); } }
        let id = e.id;
        let text = toText();                    // les autres exemplaires, par rapport au modèle d'avant
        w.writeTemplate(path);
        templates.clear();
        fromText(text);
        return renew(find(id)!);
    }

    // Des modèles ont changé sur le disque : les relit, et leurs exemplaires les suivent.
    method refresh() { reload(toText()); }
    // De même, avec cette scène-ci.
    method reload(text: string) {
        templates.clear();
        fromText(text);
    }

    // Cet exemplaire ne suit plus son modèle : ses objets deviennent des objets ordinaires.
    method detach(e: Entity) { for (let p in piecesOf(e)) { p.follow(null, 0, ""); } }

    // Écrit le premier objet de ce monde dans ce fichier : c'est un modèle entier.
    method writeTemplate(path: string) {
        createFolder(folder + path.substring(0, path.lastIndexOf("/") ?? 0));
        if (!writeFile(folder + path, Block { blocks: [Block { kind: "prefab", id: VERSION }, blockOf(roots[0])] }.text())) { throw EngineError { message: "impossible d'écrire « ${path} »" }; }
    }

    // Ouvre un modèle pour le changer : ce monde ne contient plus que lui.
    method loadTemplate(path: string) {
        let t = opened(path);
        fill(Sky { }, [t.home.blockOf(t.root)]);
    }

    // Un monde qui connaît les mêmes composants et les mêmes modèles.
    private method(World) workshop(opening: string[]) {
        let w = World(input);
        w.kinds = kinds;
        w.folder = folder;
        w.foreign = foreign;
        w.foreignFresh = foreignFresh;
        w.fresh = fresh;
        w.templates = templates;
        w.opening = opening;
        return w;
    }

    private method(Template) templateOf(path: string) {
        if (let t = templates[path]) { return t; }
        let t = opened(path);
        templates[path] = t;
        return t;
    }
    private method(Template) opened(path: string) {
        if (opening.contains(path)) { throw EngineError { message: "le modèle « ${path} » se contient lui-même" }; }
        let w = workshop(opening + [path]);
        let text = readFile(folder + path) ?? throw EngineError { message: "le modèle « ${path} » manque" };
        try {
            let all = openedText(text, "prefab").blocks.filter(b => isObject(b));
            if (all.length != 1) { throw BlocksError { message: "un modèle est un seul objet, qui porte les autres", line: 0 }; }
            w.fill(Sky { }, all);
            problems.pushAll(w.problems);
            w.templates = [];           // la liste où l'on range ce modèle : ils se tiendraient l'un l'autre
            return Template(w, w.roots[0]);
        } catch (e: BlocksError) { throw EngineError { message: "le modèle « ${path} » ne se lit pas : ${e.message}" }; }
    }

    // Ce que contient ce fichier, si c'en est bien un de cette sorte, et que ce moteur-ci sait le lire.
    private static method(Block) openedText(text: string, kind: string) {
        let doc = parseBlocks(text);
        let version = (doc.first(kind) ?? throw BlocksError { message: "il doit commencer par « ${kind} ${VERSION} »", line: 0 }).id ?? 0;
        if (version > VERSION) { throw BlocksError { message: "elle a été faite par un moteur plus récent", line: 0 }; }
        for (let b in doc.blocks) {
            if (!(isObject(b) || b.kind == kind || b.kind == "sky")) { throw BlocksError { message: "ligne ${b.line} : « ${b.kind} » n'est pas un objet", line: b.line }; }
        }
        return doc;
    }

    // L'exemplaire que décrit une scène. Si son modèle manque, il ne se voit pas, mais ce que la scène en disait n'est pas perdu.
    private method(Entity) copied(b: Block, id: int, isCopy: bool) {
        let path = b.name ?? "";
        var e: Entity? = null;
        try {
            let t = templateOf(path);
            let c = copyingOf(b, t.root.id, isCopy);
            c.ids[t.root.id] = id;
            e = pieceOf(t, t.root, c, path, null);
        } catch (wrong: EngineError) {
            if (!problems.contains(wrong.message)) { problems.push(wrong.message); }
            let left = Entity(this, id, "", Vec3 { });
            left.scale = pointIn(b, "scale") ?? left.scale;
            left.lost = b;
            left.template = path;
            e = left;
        }
        e!.name = (b.fields["name"] ?? Json.Null).text() ?? e!.name;
        e!.position = pointIn(b, "position") ?? Vec3 { };
        e!.rotation = pointIn(b, "rotation") ?? Vec3 { };
        return e!;
    }

    // La copie de cet objet d'un modèle, et de ceux qu'il porte. `head` : l'exemplaire, ou null si c'est lui.
    private method(Entity) pieceOf(t: Template, o: Entity, c: Copying, template: string, head: Entity?) {
        let own = c.changes[o.id] ?? Block { };
        // Une copie prend d'autres numéros ; seul le premier objet a déjà reçu le sien.
        let known = if (c.isNew && head != null) null else c.ids[o.id];
        let e = Entity(this, known ?? freshId(), (own.fields["name"] ?? Json.Null).text() ?? o.name, pointIn(own, "position") ?? o.position);
        if (known != null) { lastId = max(lastId, known); }
        e.rotation = pointIn(own, "rotation") ?? o.rotation;
        e.scale = pointIn(own, "scale") ?? o.scale;
        e.follow(head ?? e, o.id, template);
        if (!own.fields.contains("hasOwnParts")) {
            let parts = t.parts[o.id]!;
            for (let i, p in parts) {
                let rank = rankIn(parts, i);
                let change = own.blocks.find(x => x.kind == "change" && x.name == p.kind && (x.id ?? 0) == rank);
                e.add(read(p.kind, if (change == null) p.data else merged(p.data, change.data())));
            }
        }
        for (let child in o.children()) { if (!(c.gone[child.id] ?? false)) { e.hold(pieceOf(t, child, c, child.template, head ?? e), null); } }
        addAll(e, own, c.isNew);
        return e;
    }

    method save(path: string) { if (!writeFile(path, toText())) { throw EngineError { message: "impossible d'écrire « ${path} »" }; } }
    method load(path: string) { fromText(readFile(path) ?? throw EngineError { message: "impossible de lire « ${path} »" }); }
}

// --- Ce qui se voit ---

enum Form { Box, Sphere, Cylinder, Cone, Plane }

// De quoi une forme est faite.
enum Material { Plain, Polished, Metal, Glass, Light }

// Ce que l'on voit d'un objet : une forme d'un mètre, à la taille de l'objet.
class Shape extends Component {
    var form: Form = Form.Box;
    var color: Color = Color.Rgb(200, 200, 205, 255);
    var material: Material = Material.Plain;
    var roughness: double = 0.2;            // de 0 à 1, un miroir ou tout mat : pour ce qui est poli, en métal ou en verre
    var emission: double = 3;               // de 0 à 10, pour ce qui est fait de lumière : au-delà de 1, elle déborde
    var hasGrid: bool = false;              // des lignes tous les mètres, pour voir les tailles
    var texture: string = "";               // une image collée dessus : images/herbe.png
    var tiling: double = 1;                 // combien de fois elle se répète
}

// Un modèle fait avec Blender ou un autre logiciel : .glb, .gltf ou .obj.
class Model extends Component {
    var file: string = "";                  // modeles/robot.glb
    var animation: string = "";             // le mouvement qu'il fait, s'il est animé : Walk
    var speed: double = 1;                  // à quelle vitesse
    private var time: double = 0;

    override method update(seconds: double) { time += seconds * speed; }

    // Change de mouvement, et le reprend au début.
    method play(name: string) { if (name != animation) { animation = name; time = 0; } }
    method(double) moment() { return time; }
}

// Une lumière, qui éclaire tout autour d'elle ; ou un projecteur, qui éclaire vers le bas tant qu'on ne le tourne pas.
class Light extends Component {
    var color: Color = Color.Rgb(255, 220, 170, 255);
    var intensity: double = 3;              // sa force à un mètre : deux fois plus loin, elle éclaire quatre fois moins
    var spotAngle: double = 0;              // pour en faire un projecteur, de combien il s'ouvre, en degrés, de 0 à 160
    var range: double = 0;                  // jusqu'où elle éclaire, en mètres ; 0 : aussi loin que cela se voit
    var hasShadows: bool = true;            // ce qu'elle éclaire fait de l'ombre

    method(Vec3) way() { return entity().pose().way(vec(0, -1, 0)).unit(vec(0, -1, 0)); }
}

// Ce que voit le joueur. La première du monde est celle qui sert.
class Camera extends Component {
    var height: double = 0;                 // au-dessus du milieu de l'objet, en mètres
    var pitch: double = 0;                  // de combien il lève la tête, en degrés, de -89 à 89
    var fieldOfView: double = 70;           // ce qu'il voit de haut en bas, en degrés, de 20 à 120

    method(Vec3) position() { return entity().worldPosition().plus(vec(0, height, 0)); }

    // Ce qu'il voit, selon où est l'objet et de quel côté il est tourné.
    method(Viewpoint) view() {
        let b = entity().pose().back.unit();
        return Viewpoint { position: position(), yaw: degrees(atan2(b.x, b.z)), pitch: max(-89.9, min(89.9, degrees(asin(max(-1, min(1, -b.y)))) + pitch)), fieldOfView: fieldOfView };
    }
}
