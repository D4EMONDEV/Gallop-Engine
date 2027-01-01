// Ce que les sources d'un jeu disent de ses composants : leurs champs, leurs types, et les commentaires écrits à côté. L'éditeur les montre à qui
// règle un objet, et n'a donc rien d'autre à apprendre d'un nouveau composant.

class FieldInfo {
    let name: string;
    let type: string;
    let help: string;
    let owner: string = "";                 // la classe qui le déclare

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

class KindInfo {
    let name: string;
    let base: string;                       // la classe dont il hérite
    let help: string;
    let file: string;
    let line: int;
    let isAbstract: bool;
    let isOurs: bool;                       // du moteur, et non du jeu
    let fields: FieldInfo[] = [];
}

class Guide {
    let kinds: KindInfo[string] = [];
    let enums: string[][string] = [];       // les cas des enums sans données

    // Retient les composants du moteur.
    method readEngine() {
        read("scene.gp", readFile(inside("../scene.gp"))!, true);
        read("physics.gp", readFile(inside("../physics.gp"))!, true);
        read("audio.gp", readFile(inside("../audio.gp"))!, true);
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
            let code = cut[0].trim();
            let note = cut[1];
            if (code == "") { help = if (note == "") "" else if (help == "") note else help + " " + note; continue; }
            let words = code.replace("{", " { ").replace(":", " : ").replace(",", " , ").split(" ").filter(w => w != "");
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
                kind.fields.push(FieldInfo { name: if (words[1] == ":") words[0] else words[1], type: type, help: if (note != "") note else help, owner: kind.name });
            }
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

// Les fichiers d'un projet, à partir de son dossier, sans ce qui est caché, ses paquets, ni ce qui sert à Windows.
method(string[]) filesOf(folder: string) {
    let from = if (folder.endsWith("/")) folder else folder + "/";
    return (listAllFiles(from) ?? []).map(f => if (f.startsWith(from)) f.substring(from.length, f.length) else f)
        .filter(f => !f.startsWith("packages/") && !f.startsWith(".") && !f.contains("/.") && !f.endsWith(".dll") && !f.endsWith(".exe"));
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

test "un commentaire dit entre quoi un nombre se règle, et ce qu'il mesure" {
    let f = (help: string) => FieldInfo { name: "x", type: "double", help: help };
    check(f("de 0 à 10 : sa force").span() == [0.0, 10.0] && f("sa force, de -1.5 à 2.").span() == [-1.5, 2.0] && f("en degrés, de 0 à 360, à droite").span() == [0.0, 360.0]);
    check(f("de quel côté").span() == null && f("de 5 à 1").span() == null && f("").span() == null && f("de 0 à").span() == null);
    check(f("en degrés par seconde").unit() == "°/s" && f("En mètres.").unit() == " m" && f("en mètres par seconde").unit() == " m/s" && f("en secondes").unit() == " s" && f("rien").unit() == "");
}

test "le guide connaît les composants du moteur" {
    let g = Guide { };
    g.readEngine();
    check(g.parts(true).map(k => k.name) == ["AudioSource", "Camera", "CharacterController", "Collider", "Light", "Model", "RigidBody", "Shape", "Trigger"]);
    check(g.enums["Form"]!.length == 5);
    check(g.kinds["Sky"]!.fields[0].name == "isReal" && g.kinds["Sky"]!.fields.length == 9);
    check(g.field("CharacterController", "jump")!.help.contains("6"));
    check(g.field("Shape", "roughness")!.span() == [0.0, 1.0] && g.field("Camera", "fieldOfView")!.span() == [20.0, 120.0] && g.field("CharacterController", "speed")!.unit() == " m/s");
    check(g.kinds["Sky"]!.fields.filter(f => f.span() != null).length == 6);
}
