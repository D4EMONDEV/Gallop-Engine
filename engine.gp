// Gallop Engine : un moteur de jeu en 3D, entièrement en Gallop. Un jeu n'a besoin que de ce fichier.
//
//     import engine;
//
//     // Tourne sur lui-même.
//     class Spin extends Component {
//         var speed: double = 90;                 // en degrés par seconde
//         override method update(seconds: double) { entity().turn.y += speed * seconds; }
//     }
//
// Un monde est fait d'objets ; un objet, de composants. L'éditeur les assemble (voir editor.gp), et un jeu peut aussi le faire lui-même :
//
//     let coin = world.add("Pièce", vec(0, 1, -3));
//     coin.add(Shape { form: Form.Ball, color: Color.Gold });
//     coin.add(Spin { speed: 180 });
//
// x va vers la droite, y vers le haut, et z vers nous. Les longueurs sont en mètres, les angles en degrés.
import panels.screen;

exception EngineError { message: string; }

// --- Les vecteurs ---

struct Vec3 {
    x: double = 0;
    y: double = 0;
    z: double = 0;

    method(Vec3) plus(v: Vec3) { return Vec3 { x: x + v.x, y: y + v.y, z: z + v.z }; }
    method(Vec3) minus(v: Vec3) { return Vec3 { x: x - v.x, y: y - v.y, z: z - v.z }; }
    method(Vec3) times(k: double) { return Vec3 { x: x * k, y: y * k, z: z * k }; }
    method(Vec3) scaled(v: Vec3) { return Vec3 { x: x * v.x, y: y * v.y, z: z * v.z }; }
    method(double) dot(v: Vec3) { return x * v.x + y * v.y + z * v.z; }
    method(Vec3) cross(v: Vec3) { return Vec3 { x: y * v.z - z * v.y, y: z * v.x - x * v.z, z: x * v.y - y * v.x }; }
    method(double) length() { return sqrt(dot(this)); }

    // x, y ou z, selon l'axe : 0, 1 ou 2.
    method(double) at(axis: int) { return if (axis == 0) x else if (axis == 1) y else z; }
    method set(axis: int, value: double) { if (axis == 0) { x = value; } else if (axis == 1) { y = value; } else { z = value; } }

    // Dans la même direction, mais de longueur 1. Un vecteur nul reste nul.
    method(Vec3) unit() { let l = length(); return if (l > 1e-12) times(1 / l) else this; }
}

method(Vec3) vec(x: double, y: double, z: double) { return Vec3 { x: x, y: y, z: z }; }

// Un vecteur de cette longueur, le long de l'axe x, y ou z.
method(Vec3) along(axis: int, length: double) { return vec(if (axis == 0) length else 0, if (axis == 1) length else 0, if (axis == 2) length else 0); }

method(double) radians(degrees: double) { return degrees * PI / 180; }
method(double) degrees(radians: double) { return radians * 180 / PI; }

// Vers où regarde quelqu'un qui a tourné de `yaw` vers la gauche, puis levé la tête de `pitch`. À 0, il regarde vers -z, devant nous.
method(Vec3) facing(yaw: double, pitch: double) {
    let a = radians(yaw);
    let b = radians(pitch);
    return vec(-sin(a) * cos(b), sin(b), -cos(a) * cos(b));
}

// Où est un objet, comment il est tourné, et sa taille : ce que deviennent ses trois axes, et son milieu.
struct Pose {
    right: Vec3 = Vec3 { x: 1 };
    up: Vec3 = Vec3 { y: 1 };
    back: Vec3 = Vec3 { z: 1 };
    place: Vec3 = Vec3 { };

    // Ce point de l'objet, dans le monde.
    method(Vec3) point(p: Vec3) { return way(p).plus(place); }

    // Cette direction, qui n'a pas de place.
    method(Vec3) way(p: Vec3) {
        return Vec3 { x: right.x * p.x + up.x * p.y + back.x * p.z, y: right.y * p.x + up.y * p.y + back.y * p.z, z: right.z * p.x + up.z * p.y + back.z * p.z };
    }

    // Celle d'un objet posé dans celui-ci.
    method(Pose) of(p: Pose) { return Pose { right: way(p.right), up: way(p.up), back: way(p.back), place: point(p.place) }; }

    // Le chemin inverse : ce point du monde, vu de l'objet. Un objet tout plat n'en a pas : null.
    method(Vec3?) within(p: Vec3) { return backward(p.minus(place)); }
    method(Vec3?) backward(way: Vec3) {
        let a = up.cross(back);
        let size = right.dot(a);
        if (abs(size) < 1e-18) { return null; }
        return vec(a.dot(way), back.cross(right).dot(way), right.cross(up).dot(way)).times(1 / size);
    }

    method(Vec3) axis(i: int) { return if (i == 0) right else if (i == 1) up else back; }

    // La boîte bien droite qui contient un cube de cette taille, posé dans l'objet : la moitié de ses côtés.
    method(Vec3) reach(size: Vec3) {
        let a = right.times(size.x / 2);
        let b = up.times(size.y / 2);
        let c = back.times(size.z / 2);
        return vec(abs(a.x) + abs(b.x) + abs(c.x), abs(a.y) + abs(b.y) + abs(c.y), abs(a.z) + abs(b.z) + abs(c.z));
    }
}

// Penché vers nous (x), tourné comme une toupie (y), puis penché sur le côté (z).
method(Pose) posed(place: Vec3, turn: Vec3, size: Vec3) {
    if (turn == Vec3 { }) { return Pose { right: vec(size.x, 0, 0), up: vec(0, size.y, 0), back: vec(0, 0, size.z), place: place }; }
    let a = radians(turn.x);
    let b = radians(turn.y);
    let c = radians(turn.z);
    let sa = sin(a); let ca = cos(a);
    let sb = sin(b); let cb = cos(b);
    let sc = sin(c); let cc = cos(c);
    return Pose {
        right: vec(cb * cc + sb * sa * sc, ca * sc, cb * sa * sc - sb * cc).times(size.x),
        up: vec(sb * sa * cc - cb * sc, ca * cc, sb * sc + cb * sa * cc).times(size.y),
        back: vec(sb * ca, -sa, cb * ca).times(size.z),
        place: place
    };
}

// Les angles qui donnent ces trois axes, chacun de longueur 1 : le chemin inverse de posed.
method(Vec3) turnOf(right: Vec3, up: Vec3, back: Vec3) {
    let x = asin(max(-1, min(1, -back.y)));
    if (abs(back.y) > 0.99999) { return vec(degrees(x), degrees(atan2(-right.z, right.x)), 0); }
    return vec(degrees(x), degrees(atan2(back.x, back.z)), degrees(atan2(right.y, up.y)));
}

// D'où l'on regarde.
struct Camera {
    place: Vec3 = Vec3 { };
    yaw: double = 0;                        // tourné vers la gauche
    pitch: double = 0;                      // la tête levée
    angle: double = 60;                     // ce que l'on voit de haut en bas

    method(Vec3) front() { return facing(yaw, pitch); }
    method(Vec3) right() { return facing(yaw - 90, 0); }
    method(Vec3) up() { return right().cross(front()); }

    // Où ce point se voit dans une image de cette taille : x, y, puis à quelle distance ; null s'il est derrière nous.
    method(Vec3?) onImage(p: Vec3, width: double, height: double) {
        let way = p.minus(place);
        let far = way.dot(front());
        if (far < 0.02) { return null; }
        let zoom = height / 2 / tan(radians(angle) / 2);
        return vec(width / 2 + way.dot(right()) / far * zoom, height / 2 - way.dot(up()) / far * zoom, far);
    }

    // La direction, de longueur 1, de ce que montre ce point de l'image.
    method(Vec3) toward(x: double, y: double, width: double, height: double) {
        let zoom = height / 2 / tan(radians(angle) / 2);
        return front().plus(right().times((x - width / 2) / zoom)).plus(up().times((height / 2 - y) / zoom)).unit();
    }
}

// Ce qu'un composant dessine par-dessus la 3D. (0, 0) est en haut à gauche.
class Hud {
    let width: double;
    let height: double;
    let write: (double, double, string, double, Color) => void;
    let measure: (string, double) => double;
    let fill: (double, double, double, double, double, Color) => void;

    method text(x: double, y: double, text: string, size: double, color: Color) { write(x, y, text, size, color); }
    method centered(y: double, text: string, size: double, color: Color) { write((width - measure(text, size)) / 2, y, text, size, color); }
    method box(x: double, y: double, width: double, height: double, radius: double, color: Color) { fill(x, y, width, height, radius, color); }
}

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
    method begin() { if (!hasStarted) { hasStarted = true; start(); } }
}

// Un composant dont le jeu n'a plus la classe. L'éditeur garde ce qu'il contenait.
class Unknown extends Component {
    let kind: string;
    let data: Json;
    constructor(kind: string, data: Json) { this.kind = kind; this.data = data; }
}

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
        return part;
    }

    // Son composant de cette classe : e.get<Shape>() ; null s'il n'en a pas.
    method(T?) get<T>() {
        for (let p in parts) { if (p is T(found)) { return found; } }
        return null;
    }

    method(Component[]) all() { return parts; }

    // Met ce composant à la place de celui de ce rang ; null le retire.
    method replace(rank: int, part: Component?) {
        parts[rank].leave();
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

    method(Pose) ownPose() { return posed(place, turn, size); }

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

    // Un composant peut en ajouter ou en retirer pendant ce temps : on suit une copie.
    method begin() { for (let p in parts.copy()) { if (p.isActive && !isGone) { p.begin(); } } }
    method step(seconds: double) { for (let p in parts.copy()) { if (p.isActive && !isGone) { p.update(seconds); } } }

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

// Ce qui est écrit d'une scène.
private struct SavedPart { kind: string; data: Json; }
private struct SavedEntity { id: int; name: string; place: Vec3 = Vec3 { }; turn: Vec3 = Vec3 { }; size: Vec3 = Vec3 { x: 1, y: 1, z: 1 }; parts: SavedPart[] = []; children: SavedEntity[] = []; }
private struct SavedWorld { sky: Sky; entities: SavedEntity[]; }

class World {
    let input: Input;
    var sky: Sky = Sky { };
    var isPatient: bool = false;            // un composant inconnu devient un Unknown, au lieu d'arrêter la lecture : pour l'éditeur
    var hasGone: bool = false;
    var folder: string = "";                // celui du jeu, d'où partent les chemins ; vide : le dossier où l'on est
    var hear: ((string) => void)? = null;   // qui écoute ce que disent les composants
    private let roots: Entity[] = [];
    private var flat: Entity[]? = null;     // tous les objets, chacun avant ceux qu'il porte
    private let kinds: Kind[] = [];
    private var lastId: int = 0;
    private var next: string? = null;       // la scène demandée par un composant

    constructor(input: Input) {
        this.input = input;
        know<Shape>("Shape");
        know<Figure>("Figure");
        know<Lamp>("Lamp");
        know<Solid>("Solid");
        know<Eye>("Eye");
        know<Walker>("Walker");
    }

    // Écrit cette ligne dans le journal de l'éditeur, ou dans le terminal.
    method say(text: string) { if (let h = hear) { h(text); } else { println(text); } }

    // --- Ses objets ---

    // Un nouvel objet, vide, à cet endroit.
    method(Entity) add(name: string, place: Vec3) { return add(name, place, null); }
    method(Entity) add(name: string, place: Vec3, parent: Entity?) {
        let e = Entity(this, freshId(), name, place);
        put(e, parent, null);
        return e;
    }

    // Le premier objet qui porte ce nom.
    method(Entity?) find(name: string) { return all().find(e => e.name == name && !e.isGone); }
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

    // Tous les composants de cette classe : world.every<Solid>().
    method(T[]) every<T>() {
        let found: T[] = [];
        for (let e in all()) {
            if (e.isGone) { continue; }
            for (let p in e.all()) { if (p.isActive && p is T(t)) { found.push(t); } }
        }
        return found;
    }

    // Le donne à porter à cet objet, ou à personne, à ce rang parmi les autres. Il garde sa place par rapport à celui qui le porte.
    method put(e: Entity, parent: Entity?, rank: int?) {
        take(e);
        if (parent != null) { parent.hold(e, rank); } else { roots.insert(rank ?? roots.length, e); }
        flat = null;
    }

    private method take(e: Entity) {
        if (let p = e.parent()) { p.drop(e); } else if (let i = roots.indexOf(e)) { roots.removeAt(i); }
        flat = null;
    }

    // Le retire tout de suite, avec ceux qu'il porte. Pendant le jeu, un composant écrit plutôt entity().remove().
    method delete(e: Entity) {
        take(e);
        e.forget();
    }

    method(int) freshId() { lastId++; return lastId; }

    // Son rang parmi ceux que porte le même objet.
    method(int) rankOf(e: Entity) { return (if (let p = e.parent()) p.children() else roots).indexOf(e) ?? 0; }

    // --- Le jeu ---

    // Fait commencer les composants qui n'ont pas commencé : tous connaissent alors le monde entier, avant le premier pas et la première image.
    method begin() { for (let e in all()) { if (!e.isGone) { e.begin(); } } }

    method update(seconds: double) {
        begin();
        for (let e in all()) { if (!e.isGone) { e.step(seconds); } }        // un objet ajouté pendant ce pas attend le suivant
        if (hasGone) {
            hasGone = false;
            for (let e in all().filter(x => x.isGone)) { delete(e); }
        }
        if (let s = next) { next = null; load(folder + s); }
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

    method(Json) dataOf(p: Component) { return if (p is Unknown(u)) u.data else parseJson(toJson(p)); }

    method(Component) read(kind: string, data: Json) {
        let k = kinds.find(x => x.name == kind);
        if (k == null && isPatient) { return Unknown(kind, data); }
        if (k == null) { throw EngineError { message: "la scène contient un composant « ${kind} » inconnu : il manque world.know<${kind}>(\"${kind}\")" }; }
        return k.read(data);
    }

    // --- Garder une scène dans un fichier ---

    private method(SavedEntity) saved(e: Entity) {
        return SavedEntity { id: e.id, name: e.name, place: e.place, turn: e.turn, size: e.size,
            parts: e.all().map(p => SavedPart { kind: kindOf(p), data: dataOf(p) }), children: e.children().map(c => saved(c)) };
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
        put(e, parent, rank);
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
            roots.clear();
            roots.pushAll(read);
            flat = null;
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

    // --- Les chocs ---

    // De combien une boîte peut avancer sur cet axe (0 pour x, 1 pour y, 2 pour z) avant de toucher un solide. Même très rapide, elle ne traverse rien.
    method(double) free(low: Vec3, high: Vec3, axis: int, wanted: double, me: Entity) {
        var left = wanted;
        let b = (axis + 1) % 3;
        let c = (axis + 2) % 3;
        for (let s in every<Solid>()) {
            if (s.entity() == me) { continue; }
            let box = s.box();
            let l = box[0];
            let h = box[1];
            if (high.at(b) <= l.at(b) + TOUCH || low.at(b) >= h.at(b) - TOUCH || high.at(c) <= l.at(c) + TOUCH || low.at(c) >= h.at(c) - TOUCH) { continue; }
            if (left > 0 && l.at(axis) >= high.at(axis) - TOUCH) { left = min(left, max(0, l.at(axis) - high.at(axis))); }
            if (left < 0 && h.at(axis) <= low.at(axis) + TOUCH) { left = max(left, min(0, h.at(axis) - low.at(axis))); }
        }
        return left;
    }
}

private let TOUCH = 1e-6;                   // deux faces plus proches que cela, en mètres, se touchent sans se chevaucher

// --- Les composants du moteur ---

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

// Une lumière, qui éclaire autour d'elle.
class Lamp extends Component {
    var color: Color = Color.Rgb(255, 220, 170, 255);
    var power: double = 3;                  // sa force à un mètre : deux fois plus loin, elle éclaire quatre fois moins
}

// Il arrête ce qui bouge. C'est une boîte bien droite, qui entoure l'objet même s'il est tourné.
class Solid extends Component {
    var size: Vec3 = Vec3 { x: 1, y: 1, z: 1 };     // par rapport à l'objet : 1 le suit exactement
    var middle: Vec3 = Vec3 { };                    // de combien elle est décalée

    // Son coin le plus bas, et le plus haut, dans le monde.
    method(Vec3[2]) box() {
        let pose = entity().pose();
        let half = pose.reach(size);
        let m = pose.point(middle);
        return [m.minus(half), m.plus(half)];
    }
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

// Quelqu'un que l'on dirige à la première personne : ZQSD ou les flèches, la souris, Espace pour sauter et Maj pour courir.
class Walker extends Component {
    var body: Vec3 = Vec3 { x: 0.6, y: 1.8, z: 0.6 };       // la place qu'il prend
    var speed: double = 4.5;                // en mètres par seconde
    var run: double = 1.7;                  // combien de fois plus vite avec Maj
    var jump: double = 6;                   // sa vitesse vers le haut quand il saute : 6 le lève d'un mètre
    var gravity: double = 18;               // de combien sa chute accélère
    var sensitivity: double = 0.12;         // en degrés par pixel de la souris
    private var velocity: Vec3 = Vec3 { };
    private var isDown: bool = false;

    method(bool) isOnGround() { return isDown; }
    method(Vec3) movement() { return velocity; }
    method push(v: Vec3) { velocity = v; }

    override method update(seconds: double) {
        let me = entity();
        let input = world().input;
        let look = input.look();
        me.turn.y -= look[0] * sensitivity;
        if (let eye = me.get<Eye>()) { eye.pitch = max(-89, min(89, eye.pitch - look[1] * sensitivity)); }

        let wish = facing(me.turn.y, 0).times(input.ahead()).plus(facing(me.turn.y - 90, 0).times(input.side())).unit()
            .times(speed * (if (input.isDown(Key.Shift)) run else 1));
        let grip = min(1, seconds * (if (isDown) 14 else 3));       // en l'air, on se dirige moins bien
        velocity.x += (wish.x - velocity.x) * grip;
        velocity.z += (wish.z - velocity.z) * grip;
        if (isDown && input.isDown(Key.Space)) { velocity.y = jump; }
        velocity.y -= gravity * seconds;

        velocity.x = slide(me, 0, velocity.x * seconds) / seconds;
        velocity.z = slide(me, 2, velocity.z * seconds) / seconds;
        let fall = velocity.y * seconds;
        let done = slide(me, 1, fall);
        isDown = fall < 0 && done > fall;
        if (done != fall) { velocity.y = 0; }
    }

    // Avance sur cet axe autant qu'il le peut, et dit de combien.
    private method(double) slide(me: Entity, axis: int, wanted: double) {
        let half = body.times(0.5);
        let at = me.worldPlace();
        let d = world().free(at.minus(half), at.plus(half), axis, wanted, me);
        me.moveTo(at.plus(along(axis, d)));
        return d;
    }
}

// --- Les tests ---

private class Spin extends Component {
    var speed: double = 90;
    override method update(seconds: double) { entity().turn.y += speed * seconds; }
}
private class FastSpin extends Spin { var boost: double = 2; }
private class Counter extends Component {
    var starts: int = 0;
    var steps: int = 0;
    override method start() { starts++; }
    override method update(seconds: double) { steps++; }
}

private class Teller extends Component {
    var count: int = -1;
    override method start() { count = world().every<Counter>().map(c => c.starts).length; }
    override method update(seconds: double) { let e = entity(); e.replace(e.all().indexOf(this)!, null); e.add(Counter { }); }
}

private method(World) emptyWorld() {
    let w = World(Input { });
    w.know<Spin>("Spin");
    w.know<FastSpin>("FastSpin");
    w.know<Counter>("Counter");
    return w;
}

private method(World) ground() {
    let w = emptyWorld();
    let floor = w.add("Sol", vec(0, -0.5, 0));
    floor.size = vec(20, 1, 20);
    floor.add(Solid { });
    return w;
}

private method(Entity) walker(w: World, place: Vec3) {
    let e = w.add("Joueur", place);
    e.add(Walker { });
    e.add(Eye { height: 0.7 });
    return e;
}

private method pass(w: World, seconds: double) { for (let i in 1..round(seconds * 60)) { w.update(1.0 / 60); } }
private method(bool) isNear(a: Vec3, b: Vec3) { return a.minus(b).length() < 1e-9; }

test "tout commence avant le premier pas" {
    let w = emptyWorld();
    let t = Teller { };
    let e = w.add("Score", vec(0, 0, 0));
    e.add(t);
    let c = w.add("Pièce", vec(0, 0, 0)).add(Counter { });
    w.begin();
    check(t.count == 1 && c.starts == 1 && c.steps == 0);
    w.update(0.1);
    check(c.starts == 1 && c.steps == 1);
    check(e.get<Teller>() == null && e.get<Counter>()!.steps == 0);         // retiré et ajouté pendant le pas
    w.update(0.1);
    check(e.get<Counter>()!.starts == 1 && e.get<Counter>()!.steps == 1);
}

test "les calculs de vecteurs" {
    check(vec(1, 2, 3).plus(vec(1, 1, 1)) == vec(2, 3, 4));
    check(vec(1, 0, 0).cross(vec(0, 1, 0)) == vec(0, 0, 1));
    check(vec(3, 4, 0).length() == 5);
    check(vec(0, 0, 0).unit() == vec(0, 0, 0));
    check(isNear(facing(0, 0), vec(0, 0, -1)));
    check(isNear(facing(90, 0), vec(-1, 0, 0)));        // un quart de tour vers la gauche
    check(isNear(facing(0, 90), vec(0, 1, 0)));
}

test "une caméra sait où se voit un point, et retrouve sa direction" {
    let c = Camera { place: vec(1, 2, 3), yaw: 40, pitch: -20 };
    let p = vec(-6, 1, -9);
    let seen = c.onImage(p, 800, 600)!;
    check(isNear(c.toward(seen.x, seen.y, 800, 600), p.minus(c.place).unit()));
    check(c.onImage(c.place.minus(c.front()), 800, 600) == null);
}

test "une pose se défait" {
    let p = posed(vec(1, 2, 3), vec(20, 30, 40), vec(2, 3, 4));
    check(isNear(p.within(p.point(vec(0.5, -1, 2)))!, vec(0.5, -1, 2)));
    check(isNear(turnOf(p.right.unit(), p.up.unit(), p.back.unit()), vec(20, 30, 40)));
    check(posed(vec(0, 0, 0), Vec3 { }, vec(1, 0, 1)).within(vec(1, 1, 1)) == null);
}

test "un objet porté suit celui qui le porte" {
    let w = emptyWorld();
    let a = w.add("Bras", vec(10, 0, 0));
    a.turn.y = 90;
    a.size = vec(2, 2, 2);
    let b = a.carry("Main", vec(1, 0, 0));
    check(isNear(b.worldPlace(), vec(10, 0, -2)));
    b.moveTo(vec(10, 5, 0));
    check(isNear(b.place, vec(0, 2.5, 0)));
    b.turn = vec(10, 20, 30);
    let before = b.pose();
    w.put(b, null, null);
    b.poseAs(before);
    check(isNear(b.pose().point(vec(1, 2, 3)), before.point(vec(1, 2, 3))));
    w.put(b, a, null);
    b.poseAs(before);
    check(isNear(b.pose().point(vec(1, 2, 3)), before.point(vec(1, 2, 3))));
    check(b.isIn(a) && !a.isIn(b));
    check(w.all().map(e => e.name) == ["Bras", "Main"]);
    w.delete(a);
    check(w.all().length == 0);
}

test "un composant se retrouve par sa classe" {
    let w = emptyWorld();
    let e = w.add("Pièce", vec(0, 0, 0));
    e.add(FastSpin { speed: 180 });
    check(e.get<Spin>()!.speed == 180);
    check(e.get<Shape>() == null);
    check(w.kindOf(e.get<Spin>()!) == "FastSpin");      // sa vraie classe, et non celle dont elle hérite
    w.update(0.5);
    check(e.turn.y == 90);
}

test "un composant commence une seule fois" {
    let w = emptyWorld();
    let c = w.add("Pièce", vec(0, 0, 0)).add(Counter { });
    pass(w, 0.1);
    check(c.starts == 1 && c.steps == 6);
}

test "un objet retiré disparaît du monde, avec ceux qu'il porte" {
    let w = ground();
    w.find("Sol")!.carry("Caillou", vec(0, 1, 0));
    w.find("Sol")!.remove();
    w.update(0.01);
    check(w.find("Sol") == null);
    check(w.all().length == 0);
}

test "on tombe sur le sol, et l'on s'y arrête" {
    let w = ground();
    let e = walker(w, vec(0, 5, 0));
    pass(w, 3);
    check(abs(e.place.y - 0.9) < 1e-6);
    check(e.get<Walker>()!.isOnGround());
}

test "même très rapide, on ne traverse pas le sol" {
    let w = ground();
    let e = walker(w, vec(0, 50, 0));
    e.get<Walker>()!.push(vec(0, -5000, 0));
    pass(w, 1);
    check(abs(e.place.y - 0.9) < 1e-6);
}

test "un mur arrête, et l'on glisse le long" {
    let w = ground();
    let wall = w.add("Mur", vec(0, 1, -3));
    wall.size = vec(20, 2, 1);
    wall.add(Solid { });
    let e = walker(w, vec(0, 0.9, 0));
    e.turn.y = 30;                                      // de biais, vers la gauche
    w.input.setKey(119, 26, true, false);
    pass(w, 2);
    check(abs(e.place.z - (-2.5 + 0.3)) < 1e-6);
    check(e.place.x < -1);
}

test "un saut lève d'un mètre, et l'on retombe" {
    let w = ground();
    let e = walker(w, vec(0, 0.9, 0));
    pass(w, 0.1);
    w.input.setKey(32, 44, true, false);
    w.update(1.0 / 60);
    w.input.setKey(32, 44, false, false);
    w.input.forget();                                   // l'image suivante
    var top = 0.0;
    for (let i in 1..60) { w.update(1.0 / 60); top = max(top, e.place.y); }
    check(top - 0.9 > 0.85 && top - 0.9 < 1.05);
    check(abs(e.place.y - 0.9) < 1e-6);
}

test "une scène se garde et se relit" {
    let w = ground();
    w.sky.fog = 0.1;
    let e = w.add("Pièce", vec(1, 2, 3));
    e.add(Shape { form: Form.Ball, color: Color.Gold });
    e.carry("Reflet", vec(0, 1, 0)).add(Spin { speed: 45 });
    let text = w.toText();
    let other = emptyWorld();
    other.fromText(text);
    check(other.toText() == text);
    check(other.find("Reflet")!.get<Spin>()!.speed == 45);
    check(other.find("Reflet")!.parent()!.name == "Pièce");
    check(other.find("Reflet")!.id == 3 && other.freshId() == 4);
}

test "un objet se copie, avec d'autres numéros" {
    let w = emptyWorld();
    let e = w.add("Pièce", vec(1, 2, 3));
    e.carry("Reflet", vec(0, 1, 0));
    let copy = w.fromText(w.textOf(e), null, null, true);
    check(copy.name == "Pièce" && copy.id != e.id);
    check(w.all().map(x => x.id) == [1, 2, 3, 4]);
}

test "un composant inconnu est nommé, ou gardé tel quel par l'éditeur" {
    let w = emptyWorld();
    w.add("Pièce", vec(0, 0, 0)).add(Spin { });
    let text = w.toText();
    var message = "";
    try { World(Input { }).fromText(text); } catch (e: EngineError) { message = e.message; }
    check(message.contains("« Spin »"));
    let patient = World(Input { });
    patient.isPatient = true;
    patient.fromText(text);
    check(patient.toText() == text);
}
