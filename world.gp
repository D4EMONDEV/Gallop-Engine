// Le monde du jeu : des objets, faits de composants.
//
//     class Spin extends Component {
//         var speed: double = 90;
//         override method(string) kind() { return "Spin"; }
//         override method update(seconds: double) { entity().turn.y += speed * seconds; }
//     }
//
//     let coin = world.add("Pièce", vec(0, 1, -3));
//     coin.add(Shape { form: Form.Ball, color: Color.Gold });
//     coin.add(Spin { speed: 180 });
import screen;
import vectors;

// Un morceau d'objet : ce qu'il montre, ce qu'il sait faire. Un jeu écrit les siens.
abstract class Component {
    var isActive: bool = true;
    private weak var owner: Entity? = null;

    // Son nom dans une scène sauvée : celui de sa classe.
    abstract method(string) kind();

    // Fait avancer le jeu. `seconds` est toujours court, un soixantième de seconde au plus.
    method update(seconds: double) { }

    method(Entity) entity() { return owner ?? throw EngineError { message: "ce composant « ${kind()} » n'est dans aucun objet" }; }
    method(World) world() { return entity().world(); }

    // Pour Entity.
    method join(e: Entity) {
        if (owner != null) { throw EngineError { message: "ce composant « ${kind()} » est déjà dans un objet" }; }
        owner = e;
    }
}

class Entity {
    let name: string;
    var place: Vec3;                        // le milieu de l'objet
    var turn: Vec3 = Vec3 { };              // penché vers nous (x), tourné comme une toupie (y), penché sur le côté (z), en degrés
    var isGone: bool = false;
    private weak var home: World? = null;
    private let parts: Component[] = [];

    constructor(home: World, name: string, place: Vec3) {
        this.home = home;
        this.name = name;
        this.place = place;
    }

    method(World) world() { return home ?? throw EngineError { message: "« ${name} » n'est plus dans aucun monde" }; }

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

    // Le retire du monde, à la fin de ce pas de jeu.
    method remove() { isGone = true; }

    method(Component[]) all() { return parts; }

    method update(seconds: double) {
        for (let p in parts) { if (p.isActive && !isGone) { p.update(seconds); } }
    }
}

// Ce qui est écrit d'une scène.
private struct SavedPart { kind: string; data: Json; }
private struct SavedEntity { name: string; place: Vec3; turn: Vec3 = Vec3 { }; parts: SavedPart[] = []; }
private struct SavedWorld { sun: Vec3; light: Color; sky: Color; ambient: double; fog: double; entities: SavedEntity[]; }

class World {
    let input: Input;
    var sun: Vec3 = vec(0.5, 1, 0.3);       // de quel côté est le soleil
    var light: Color = rgb(255, 244, 224);
    var sky: Color = rgb(96, 150, 220);
    var ambient: double = 0.45;             // la part de lumière qui reste à l'ombre, de 0 à 1
    var fog: double = 0.006;                // 0.02 en met un peu, 0.2 cache tout à vingt pas
    private var entities: Entity[] = [];
    private let kinds: ((Json) => Component)[string] = [];

    constructor(input: Input) {
        this.input = input;
        know("Shape", d => fromJson<Shape>(d));
        know("Solid", d => fromJson<Solid>(d));
        know("Eye", d => fromJson<Eye>(d));
        know("Walker", d => fromJson<Walker>(d));
    }

    // Un nouvel objet, vide, à cet endroit.
    method(Entity) add(name: string, place: Vec3) {
        let e = Entity(this, name, place);
        entities.push(e);
        return e;
    }

    // Le premier objet qui porte ce nom.
    method(Entity?) find(name: string) { return entities.find(e => e.name == name && !e.isGone); }

    method(Entity[]) all() { return entities; }

    // Tous les composants de cette classe : world.every<Solid>().
    method(T[]) every<T>() {
        let found: T[] = [];
        for (let e in entities) {
            if (e.isGone) { continue; }
            for (let p in e.all()) { if (p.isActive && p is T(t)) { found.push(t); } }
        }
        return found;
    }

    method update(seconds: double) {
        for (let e in entities.copy()) { if (!e.isGone) { e.update(seconds); } }
        if (entities.any(e => e.isGone)) { entities = entities.filter(e => !e.isGone); }
    }

    // --- Garder une scène dans un fichier ---

    // Dit comment relire un composant écrit par le jeu : world.know("Spin", d => fromJson<Spin>(d));
    method know(kind: string, read: (Json) => Component) { kinds[kind] = read; }

    method(string) toText() {
        return toJson(SavedWorld { sun: sun, light: light, sky: sky, ambient: ambient, fog: fog, entities: entities.map(e =>
            SavedEntity { name: e.name, place: e.place, turn: e.turn, parts: e.all().map(p => SavedPart { kind: p.kind(), data: parseJson(toJson(p)) }) }) }, 2);
    }

    // Remplace tout ce que contient ce monde par cette scène.
    method fromText(text: string) {
        try {
            let s = fromJson<SavedWorld>(text);
            let read: Entity[] = [];
            for (let saved in s.entities) {
                let e = Entity(this, saved.name, saved.place);
                e.turn = saved.turn;
                for (let p in saved.parts) {
                    let make = kinds[p.kind] ?? throw EngineError { message: "la scène contient un composant « ${p.kind} » inconnu : il manque world.know(\"${p.kind}\", ...)" };
                    e.add(make(p.data));
                }
                read.push(e);
            }
            sun = s.sun;
            light = s.light;
            sky = s.sky;
            ambient = s.ambient;
            fog = s.fog;
            entities = read;
        } catch (e: JsonError) {
            throw EngineError { message: "cette scène ne se lit pas : ${e.message}" };
        }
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
            let l = s.low();
            let h = s.high();
            if (high.at(b) <= l.at(b) + TOUCH || low.at(b) >= h.at(b) - TOUCH || high.at(c) <= l.at(c) + TOUCH || low.at(c) >= h.at(c) - TOUCH) { continue; }
            if (left > 0 && l.at(axis) >= high.at(axis) - TOUCH) { left = min(left, max(0, l.at(axis) - high.at(axis))); }
            if (left < 0 && h.at(axis) <= low.at(axis) + TOUCH) { left = max(left, min(0, h.at(axis) - low.at(axis))); }
        }
        return left;
    }
}

private let TOUCH = 1e-6;                   // deux faces plus proches que cela, en mètres, se touchent sans se chevaucher

// --- Les composants du moteur ---

enum Form { Box, Ball }

// Ce que l'on voit d'un objet.
class Shape extends Component {
    var form: Form = Form.Box;
    var size: Vec3 = Vec3 { x: 1, y: 1, z: 1 };
    var color: Color = Color.White;
    var grid: double = 0;                   // des lignes tous les mètres : 0 n'en met pas, 1 les fait noires
    override method(string) kind() { return "Shape"; }
}

// Il arrête ce qui bouge. C'est une boîte bien droite : `turn` n'y change rien.
class Solid extends Component {
    var size: Vec3 = Vec3 { x: 1, y: 1, z: 1 };
    override method(string) kind() { return "Solid"; }
    method(Vec3) low() { return entity().place.minus(size.times(0.5)); }
    method(Vec3) high() { return entity().place.plus(size.times(0.5)); }
}

// L'œil du joueur. Le premier du monde est celui qui sert.
class Eye extends Component {
    var height: double = 0;                 // au-dessus du milieu de l'objet
    var pitch: double = 0;                  // de combien il lève la tête, en degrés ; entity().turn.y dit de quel côté il regarde
    var angle: double = 70;                 // ce qu'il voit de haut en bas, en degrés
    override method(string) kind() { return "Eye"; }
}

// Quelqu'un que l'on dirige à la première personne : ZQSD ou les flèches, la souris, Espace pour sauter et Maj pour courir.
class Walker extends Component {
    var size: Vec3 = Vec3 { x: 0.6, y: 1.8, z: 0.6 };
    var speed: double = 4.5;                // en mètres par seconde
    var run: double = 1.7;                  // combien de fois plus vite avec Maj
    var jump: double = 6;                   // sa vitesse vers le haut quand il saute : 6 le lève d'un mètre
    var gravity: double = 18;
    var sensitivity: double = 0.12;         // en degrés par pixel de la souris
    var velocity: Vec3 = Vec3 { };
    var isOnGround: bool = false;
    override method(string) kind() { return "Walker"; }

    override method update(seconds: double) {
        let me = entity();
        let input = world().input;
        let look = input.look();
        me.turn.y -= look[0] * sensitivity;
        if (let eye = me.get<Eye>()) { eye.pitch = max(-89, min(89, eye.pitch - look[1] * sensitivity)); }

        let wish = facing(me.turn.y, 0).times(input.ahead()).plus(facing(me.turn.y - 90, 0).times(input.side())).unit()
            .times(speed * (if (input.isDown(Key.Shift)) run else 1));
        let grip = min(1, seconds * (if (isOnGround) 14 else 3));       // en l'air, on se dirige moins bien
        velocity.x += (wish.x - velocity.x) * grip;
        velocity.z += (wish.z - velocity.z) * grip;
        if (isOnGround && input.isDown(Key.Space)) { velocity.y = jump; }
        velocity.y -= gravity * seconds;

        velocity.x = slide(me, 0, velocity.x * seconds) / seconds;
        velocity.z = slide(me, 2, velocity.z * seconds) / seconds;
        let fall = velocity.y * seconds;
        let done = slide(me, 1, fall);
        isOnGround = fall < 0 && done > fall;
        if (done != fall) { velocity.y = 0; }
    }

    // Avance sur cet axe autant qu'il le peut, et dit de combien.
    private method(double) slide(me: Entity, axis: int, wanted: double) {
        let half = size.times(0.5);
        let d = world().free(me.place.minus(half), me.place.plus(half), axis, wanted, me);
        me.place = me.place.plus(vec(if (axis == 0) d else 0, if (axis == 1) d else 0, if (axis == 2) d else 0));
        return d;
    }
}

// --- Les tests ---

private class Spin extends Component {
    var speed: double = 90;
    override method(string) kind() { return "Spin"; }
    override method update(seconds: double) { entity().turn.y += speed * seconds; }
}

private method(World) ground() {
    let w = World(Input { });
    let floor = w.add("Sol", vec(0, -0.5, 0));
    floor.add(Solid { size: vec(20, 1, 20) });
    return w;
}

private method(Entity) walker(w: World, place: Vec3) {
    let e = w.add("Joueur", place);
    e.add(Walker { });
    e.add(Eye { height: 0.7 });
    return e;
}

private method pass(w: World, seconds: double) { for (let i in 1..round(seconds * 60)) { w.update(1.0 / 60); } }

test "un composant se retrouve par sa classe" {
    let w = World(Input { });
    let e = w.add("Pièce", vec(0, 0, 0));
    e.add(Spin { speed: 180 });
    check(e.get<Spin>()!.speed == 180);
    check(e.get<Shape>() == null);
    w.update(0.5);
    check(e.turn.y == 90);
}

test "un objet retiré disparaît du monde" {
    let w = ground();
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
    check(e.get<Walker>()!.isOnGround);
}

test "même très rapide, on ne traverse pas le sol" {
    let w = ground();
    let e = walker(w, vec(0, 50, 0));
    e.get<Walker>()!.velocity.y = -5000;
    pass(w, 1);
    check(abs(e.place.y - 0.9) < 1e-6);
}

test "un mur arrête, et l'on glisse le long" {
    let w = ground();
    w.add("Mur", vec(0, 1, -3)).add(Solid { size: vec(20, 2, 1) });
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
    var top = 0.0;
    for (let i in 1..60) { w.update(1.0 / 60); top = max(top, e.place.y); }
    check(top - 0.9 > 0.85 && top - 0.9 < 1.05);
    check(abs(e.place.y - 0.9) < 1e-6);
}

test "une scène se garde et se relit" {
    let w = ground();
    w.sky = rgb(1, 2, 3);
    let e = w.add("Pièce", vec(1, 2, 3));
    e.add(Shape { form: Form.Ball, color: Color.Gold });
    e.add(Spin { speed: 45 });
    let text = w.toText();
    let other = World(Input { });
    other.know("Spin", d => fromJson<Spin>(d));
    other.fromText(text);
    check(other.toText() == text);
    check(other.find("Pièce")!.get<Spin>()!.speed == 45);
    check(other.find("Pièce")!.get<Spin>()!.entity().name == "Pièce");
}

test "un composant inconnu est nommé" {
    let w = World(Input { });
    w.add("Pièce", vec(0, 0, 0)).add(Spin { });
    let text = w.toText();
    var message = "";
    try { World(Input { }).fromText(text); } catch (e: EngineError) { message = e.message; }
    check(message.contains("« Spin »"));
}
