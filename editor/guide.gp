// Ce que les sources d'un jeu disent de ses composants : leurs champs, leurs types, et les commentaires écrits à côté. L'éditeur les montre à qui
// règle un objet, et n'a donc rien d'autre à apprendre d'un nouveau composant.

let SHIPPED = "export/";                    // dans un projet, le dossier des jeux livrés

class FieldInfo {
    let name: string;
    let type: string;
    let help: string;
    let owner: string = "";                 // la classe qui le déclare
    let isFixed: bool = false;              // écrit avec `let` : il ne peut rien recevoir d'autre

    // Entre quoi il se règle, si son commentaire le dit : « de 0 à 10 ». L'éditeur montre alors un curseur.
    method(double[]?) span() {
        let words = help.replace(",", " ").replace(" :", " ").replace(";", " ").split(" ").filter(w => w != "");
        for (let i, w in words) {
            if (!(w is "de" or "De") || i + 3 >= words.length || words[i + 2] != "à") { continue; }
            let low = words[i + 1].toDouble() ?? continue;
            let high = (if (words[i + 3].endsWith(".")) words[i + 3].substring(0, words[i + 3].length - 1) else words[i + 3]).toDouble() ?? continue;
            if (high > low) { return [low, high]; }
        }
        return null;
    }

    // Ce qu'il mesure, si son commentaire le dit : « en mètres », « en degrés par seconde ».
    method(string) unit() {
        let h = help.toLower();
        let isRate = h.contains(" par seconde");
        return if (h.contains("en mètres")) (if (isRate) " m/s" else " m") else if (h.contains("en degrés")) (if (isRate) "°/s" else if (h.contains("par pixel")) "" else "°")
            else if (h.contains("en secondes")) " s" else if (h.contains("en kilos")) " kg" else "";
    }
}

// Une méthode qu'un signal peut appeler. `type` : ce qu'elle reçoit ; vide, rien.
class ActInfo { let name: string; let type: string; let help: string; let owner: string; }

class KindInfo {
    let name: string;
    let base: string;                       // la classe dont il hérite
    let help: string;
    let file: string;
    let line: int;
    let isAbstract: bool;
    let isOurs: bool;                       // du moteur, et non du jeu
    let fields: FieldInfo[] = [];
    let acts: ActInfo[] = [];
}

class Guide {
    let kinds: KindInfo[string] = [];
    let enums: string[][string] = [];       // les cas des enums sans données

    // Retient les composants du moteur.
    method readEngine() {
        read("scene.gp", readFile(inside("../scene.gp"))!, true);
        read("settings.gp", readFile(inside("../settings.gp"))!, true);
        read("physics.gp", readFile(inside("../physics.gp"))!, true);
        read("vehicle.gp", readFile(inside("../vehicle.gp"))!, true);
        read("audio.gp", readFile(inside("../audio.gp"))!, true);
        read("particles.gp", readFile(inside("../particles.gp"))!, true);
        read("widgets.gp", readFile(inside("../widgets.gp"))!, true);
        read("widgets/options.gp", readFile(inside("../widgets/options.gp"))!, true);
    }

    // Retient ce que contient ce fichier du jeu.
    method read(file: string, text: string) { read(file, text, false); }

    private method read(file: string, text: string, isOurs: bool) {
        var help = "";                      // le commentaire juste au-dessus
        var depth = 0;
        var kind: KindInfo? = null;
        var list: string? = null;           // l'enum en cours
        var cases = "";
        for (let i, line in text.split("\n")) {
            let cut = cutComment(line);
            let note = cut[1];
            if (cut[0].trim() == "") { help = if (note == "") "" else if (help == "") note else help + " " + note; continue; }
            for (let code in if (depth == 0) spreadOut(cut[0]) else [cut[0].trim()]) {
                let all = code.replace("{", " { ").replace(":", " : ").replace(",", " , ").split(" ").filter(w => w != "");
                let words = if (all[0] == "weak") all.slice(1, all.length) else all;
                if (depth == 0) {
                    let at = words.indexOf("class");
                    if (at != null && words[0] != "private" && words.length > at + 3 && words[at + 2] == "extends") {
                        let k = KindInfo { name: words[at + 1], base: words[at + 3], help: help, file: file, line: i + 1, isAbstract: words.contains("abstract"), isOurs: isOurs };
                        kinds[k.name] = k;
                        kind = k;
                    } else if (words[0] == "struct" && words.length > 1) {
                        let k = KindInfo { name: words[1], base: "", help: help, file: file, line: i + 1, isAbstract: true, isOurs: isOurs };
                        kinds[k.name] = k;
                        kind = k;
                    } else if (words[0] == "enum" && words.length > 2) { list = words[1]; cases = ""; }
                } else if (depth == 1 && kind != null && (words[0] is "var" or "let" && words.length > 3 && words[2] == ":" || kind.base == "" && words.length > 2 && words[1] == ":")) {
                    let type = code.substring(code.indexOf(":")! + 1, code.indexOf("=") ?? (code.indexOf(";") ?? code.length)).trim();
                    kind.fields.push(FieldInfo { name: if (words[1] == ":") words[0] else words[1], type: type, help: if (note != "") note else help, owner: kind.name, isFixed: words[0] == "let" });
                } else if (depth == 1 && kind != null && kind.base != "" && words[0] == "method") { if (let a = actIn(code, if (note != "") note else help, kind.name)) { kind.acts.push(a); } }
                if (let name = list) {
                    cases += " " + code;
                    if (cases.contains("}")) {
                        let inside = cases.substring(cases.indexOf("{")! + 1, cases.indexOf("}")!);
                        if (!inside.contains("(")) { enums[name] = inside.split(",").map(c => c.trim()).filter(c => c != ""); }
                        list = null;
                    }
                }
                for (let c in code) { if (c == '{') { depth++; } else if (c == '}') { depth--; } }
                if (depth <= 0) { depth = 0; kind = null; }
                help = "";
            }
        }
    }

    // Est-ce un composant, même d'assez loin ?
    method(bool) isPart(name: string) {
        var k = name;
        for (let i in 1..50) {
            if (k == "Component") { return true; }
            k = kinds[k]?.base ?? return false;
        }
        return false;
    }

    // Le composant du moteur dont il hérite, de près ou de loin ; null s'il n'hérite d'aucun, ou s'il est lui-même du moteur.
    method(string?) oursOf(name: string) {
        var k = kinds[name] ?? return null;
        if (k.isOurs) { return null; }
        for (let i in 1..50) {
            k = kinds[k.base] ?? return null;
            if (k.isOurs) { return if (k.isAbstract) null else k.name; }
        }
        return null;
    }

    // Les champs de ce composant, ceux dont il hérite d'abord.
    method(FieldInfo[]) fieldsOf(name: string) {
        let k = kinds[name] ?? return [];
        return fieldsOf(k.base) + k.fields;
    }
    method(FieldInfo?) field(kind: string, name: string) { return fieldsOf(kind).find(f => f.name == name); }

    // Ce que désigne ce champ : « Entity », ou une classe de composants ; null s'il ne désigne rien. Une liste en désigne plusieurs.
    method(string?) targetOf(f: FieldInfo) {
        let t = f.type;
        let isOne = t.endsWith("?") && !f.isFixed;
        if (!isOne && !isMany(f)) { return null; }
        let name = t.substring(0, t.length - (if (isOne) 1 else 2));
        return if (name == "Entity" || isPart(name)) name else null;
    }
    static method(bool) isMany(f: FieldInfo) { return f.type.endsWith("[]"); }

    // Ce qu'apporte ce signal : vide, rien ; null si ce champ n'en est pas un.
    static method(string?) signalOf(f: FieldInfo) {
        if (f.type == "Signal") { return ""; }
        return if (f.type.startsWith("SignalOf<") && f.type.endsWith(">")) f.type.substring(9, f.type.length - 1) else null;
    }

    // Ce qu'un signal peut demander à ce composant, à commencer par ce dont il hérite.
    method(ActInfo[]) actsOf(name: string) {
        let k = kinds[name] ?? return [];
        return actsOf(k.base) + k.acts.filter(a => a.type is "" or "int" or "double" or "bool" or "string" or "Vec3" or "Color" or "Entity" || isPart(a.type));
    }

    // Ce composant est-il de cette classe, ou d'une qui en hérite ?
    method(bool) isOf(kind: string, name: string) {
        var k = kind;
        for (let i in 1..50) {
            if (k == name) { return true; }
            k = kinds[k]?.base ?? return false;
        }
        return false;
    }

    // La classe qui déclare ce champ : celle-ci, ou l'une de celles dont elle hérite.
    method(string?) ownerOf(kind: string, field: string) {
        var k = kinds[kind] ?? return null;
        for (let i in 1..50) {
            if (k.fields.any(f => f.name == field)) { return k.name; }
            k = kinds[k.base] ?? return null;
        }
        return null;
    }

    // Ceux que l'on peut donner à un objet : ceux du moteur, ou ceux du jeu.
    method(KindInfo[]) parts(isOurs: bool) {
        let all: KindInfo[] = [];
        for (let name, k in kinds) { if (!k.isAbstract && name != "Unknown" && isPart(name) && k.isOurs == isOurs) { all.push(k); } }
        all.sortBy(k => k.name);
        return all;
    }
}

// Les fichiers d'un projet, à partir de son dossier, sans ce qui est caché, ses paquets, les jeux livrés, ni ce qui sert à Windows.
method(string[]) filesOf(folder: string) {
    let from = if (folder.endsWith("/")) folder else folder + "/";
    return (listAllFiles(from) ?? []).map(f => if (f.startsWith(from)) f.substring(from.length, f.length) else f)
        .filter(f => !f.startsWith("packages/") && !f.startsWith(SHIPPED) && !f.startsWith(".") && !f.contains("/.") && !f.endsWith(".dll") && !f.endsWith(".exe"));
}

// Une classe écrite sur une seule ligne, comme si elle l'était sur plusieurs.
private method(string[]) spreadOut(line: string) {
    if (!line.contains("class ")) { return [line.trim()]; }
    let all = [""];
    var depth = 0;
    var isText = false;
    for (let c in line) {
        all[all.length - 1] += "${c}";
        if (c == '"') { isText = !isText; }
        if (isText) { continue; }
        if (c == '{') { depth++; } else if (c == '}') { depth--; }
        if (c == '{' && depth == 1 || c is ';' or '}' && depth <= 1) { all.push(""); }
    }
    return all.map(s => s.trim()).filter(s => s != "" && s != ";");
}

// Ce que dit cette ligne d'une méthode qui ne rend rien, et reçoit au plus une valeur ; null si elle en reçoit d'autres.
private method(ActInfo?) actIn(code: string, help: string, owner: string) {
    let open = code.indexOf("(") ?? return null;
    let close = code.indexOf(")") ?? return null;
    let name = code.substring(7, open).trim();
    let inside = code.substring(open + 1, close).trim();
    if (name == "" || name.contains("<") || inside.contains(",") || inside.contains("(")) { return null; }
    if (inside == "") { return ActInfo { name: name, type: "", help: help, owner: owner }; }
    return ActInfo { name: name, type: inside.substring((inside.indexOf(":") ?? return null) + 1).trim(), help: help, owner: owner };
}

// Une ligne, et le commentaire qui la finit.
private method(string[2]) cutComment(line: string) {
    var isText = false;
    var before = ' ';
    for (let i, c in line) {
        if (c == '"' && before != '\\') { isText = !isText; }
        if (c == '/' && before == '/' && !isText) { return [line.substring(0, i - 1), line.substring(i + 1, line.length).trim()]; }
        before = c;
    }
    return [line, ""];
}

test "le guide lit les composants, leurs champs et leurs commentaires" {
    let g = Guide { };
    g.read("jeu.gp", """
        import engine;

        enum Mood { Calm, Angry,
            Asleep }
        enum Shape { Round(r: double) }

        // Un ennemi.
        // Il court.
        class Enemy extends CharacterController {
            var life: int = 3;              // ses points de vie
            var mood: Mood = Mood.Calm;
            // Où il va : "là-bas"
            var goal: Vec3 = Vec3 { };
            private var time: double = 0;
            override method update(seconds: double) { var n: int = 1; }
        }
        private class Hidden extends Component { }
        class Boss extends Enemy { }
        class Other { }
        """);
    g.readEngine();
    check(g.kinds["Enemy"]!.help == "Un ennemi. Il court.");
    let names = g.fieldsOf("Boss").map(f => f.name);
    check(names[0] == "body" && names.slice(names.length - 3, names.length) == ["life", "mood", "goal"]);      // ceux de CharacterController d'abord
    check(g.field("Boss", "life")!.help == "ses points de vie");
    check(g.ownerOf("Boss", "life") == "Enemy" && g.ownerOf("Boss", "speed") == "CharacterController" && g.ownerOf("Boss", "rien") == null);
    check(g.field("Boss", "goal")!.help == "Où il va : \"là-bas\"");
    check(g.field("Boss", "mood")!.type == "Mood");
    check(g.oursOf("Boss") == "CharacterController" && g.oursOf("CharacterController") == null && g.oursOf("Other") == null && g.oursOf("Absent") == null);
    check(g.enums["Mood"] == ["Calm", "Angry", "Asleep"]);
    check(g.enums["Shape"] == null);
    check(g.isPart("Boss") && !g.isPart("Hidden") && !g.isPart("Other"));
    check(g.parts(false).map(k => k.name) == ["Boss", "Enemy"]);
}

test "le guide sait ce qu'un composant désigne, envoie et sait faire" {
    let g = Guide { };
    g.readEngine();
    g.read("jeu.gp", """
        class Door extends Component {
            let opened: Signal = Signal { };
            let pushed: SignalOf<int> = SignalOf<int> { };
            weak var owner: Entity? = null;             // à qui elle est
            var next: Door? = null;
            let all: Door[] = [];
            let fixed: Door? = null;
            var name: string? = null;
            // Ouvre en grand.
            method open() { opened.send(); }
            method turn(angle: double) { }              // d'un cran
            method follow(d: Door) { }
            method both(a: int, b: int) { }
            method call(f: () => void) { }
            method other(s: Sky) { }
            method(bool) isOpen() { return false; }
            private method hide() { }
            override method update(seconds: double) { }
        }
        class Gate extends Door { method lock() { } }
        class Bell extends AudioSource { }
        """);
    let of = (name: string) => g.targetOf(g.field("Gate", name)!);
    check(of("owner") == "Entity" && of("next") == "Door" && of("all") == "Door" && of("fixed") == null && of("name") == null && of("opened") == null);
    check(g.field("Gate", "owner")!.help == "à qui elle est" && Guide.isMany(g.field("Gate", "all")!));
    let signal = (kind: string, name: string) => Guide.signalOf(g.field(kind, name)!);
    check(signal("Gate", "opened") == "" && signal("Gate", "pushed") == "int" && signal("Gate", "next") == null && signal("Trigger", "entered") == "Entity");
    check(g.actsOf("Gate").map(a => "${a.name} ${a.type}") == ["open ", "turn double", "follow Door", "lock "]);
    check(g.actsOf("Gate")[0].help == "Ouvre en grand." && g.actsOf("Gate")[1].help == "d'un cran");
    check(g.isOf("Gate", "Door") && g.isOf("Door", "Door") && !g.isOf("Door", "Gate") && g.isOf("Bell", "AudioSource"));
    check(g.actsOf("Bell").map(a => "${a.name} ${a.type}") == ["play ", "play string", "stop "]);
}

test "un commentaire dit entre quoi un nombre se règle, et ce qu'il mesure" {
    let f = (help: string) => FieldInfo { name: "x", type: "double", help: help };
    check(f("de 0 à 10 : sa force").span() == [0.0, 10.0] && f("sa force, de -1.5 à 2.").span() == [-1.5, 2.0] && f("en degrés, de 0 à 360, à droite").span() == [0.0, 360.0]);
    check(f("de quel côté").span() == null && f("de 5 à 1").span() == null && f("").span() == null && f("de 0 à").span() == null);
    check(f("en degrés par seconde").unit() == "°/s" && f("En mètres.").unit() == " m" && f("en mètres par seconde").unit() == " m/s" && f("en secondes").unit() == " s" && f("rien").unit() == "");
}

test "le guide connaît les composants du moteur" {
    let g = Guide { };
    g.readEngine();
    check(g.parts(true).map(k => k.name) == ["AudioSource", "Button", "Camera", "CharacterController", "CheckBox", "Collider", "Counter", "Dropdown", "Label", "Light", "Menu", "Model", "Panel", "ParticleSystem", "Picture", "ProgressBar", "RigidBody", "Shape", "Slider",
        "TextField", "Timer", "Trigger", "VehicleController", "WheelCollider", "Widget"]);
    check(g.enums["Form"]!.length == 5);
    check(g.kinds["Sky"]!.fields[0].name == "isReal" && g.kinds["Sky"]!.fields.length == 9);
    check(g.field("CharacterController", "jump")!.help.contains("6"));
    check(g.field("Shape", "roughness")!.span() == [0.0, 1.0] && g.field("Camera", "fieldOfView")!.span() == [20.0, 120.0] && g.field("CharacterController", "speed")!.unit() == " m/s");
    check(g.kinds["Sky"]!.fields.filter(f => f.span() != null).length == 6);
}
