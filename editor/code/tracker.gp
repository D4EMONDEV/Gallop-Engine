// Suivre le jeu pas à pas : où il doit s'arrêter, par quels appels il en est arrivé là, et ce que valent alors ses noms.
//
// « gallop debug » lance le jeu à notre place, et nous rejoint par un port, selon le protocole DAP que suivent aussi les autres éditeurs. Le jeu, lui, garde
// ses entrées et ses sorties : play.gp lui parle comme d'habitude. On n'attend jamais : chaque question dit que faire de sa réponse, quand elle viendra.
import editor.code.text;
import editor.editor;
import platform.system;
import platform.wire;

// Un point d'arrêt.
class Stop {
    var path: string;                       // « spin.gp » ; complet si ce fichier n'est pas du jeu
    var line: int;                          // à partir de 0
    var condition: string = "";             // le jeu ne s'y arrête que si elle est vraie
    var words: string = "";                 // il écrit cela dans le journal, au lieu de s'arrêter
    var isOn: bool = true;
    var problem: string = "";               // pourquoi il ne sert à rien
    var text: string = "";                  // sa ligne de code, pour la montrer

    constructor(path: string, line: int) { this.path = path; this.line = line; }
}
struct SavedStop { path: string = ""; line: int = 0; condition: string = ""; words: string = ""; isOn: bool = true; text: string = ""; }

// Un appel en cours. `line` : à partir de 0, dans le code tel qu'il est maintenant.
struct Call { id: int; name: string; path: string; line: int; isOurs: bool; }

// Ce que vaut un nom, et ce qu'il contient.
class Value {
    let name: string;
    let path: string;                       // « this.rotation.x » : pour le retrouver au prochain arrêt
    let type: string;
    let text: string;
    let code: int;                          // de quoi demander ce qu'il contient ; 0 s'il ne contient rien
    let count: int;                         // combien d'éléments, si c'est un long tableau
    var isNew: bool = false;                // il a changé depuis l'arrêt d'avant
    var isOpen: bool = false;
    var parts: Value[] = [];

    // Un nombre à virgule, sans ses dernières décimales : « 0.016667 ».
    method(string) brief() { return if (type is "double" or "double?") rounded(text) else text; }

    constructor(name: string, path: string, type: string, text: string, code: int, count: int) {
        this.name = name; this.path = path; this.type = type; this.text = text; this.code = code; this.count = count;
    }
}

enum Trip { Off, Starting, Running, Halted }
private enum Way { Over, In, Out }

let MOST_PARTS = 100;                       // combien d'éléments d'un tableau arrivent à la fois
private let PATIENT = 0.008;                // une réponse amène souvent une question : on l'attend un peu, en secondes
private let SHORT = 0.2;                    // un pas dure moins que cela : on montre encore l'arrêt d'avant
private let TRIES = 40;                     // combien d'appels du moteur traverser dans une même ligne

class Tracker {
    let stops: Stop[] = [];
    let watched: string[] = [];             // ce que l'on surveille
    var state: Trip = Trip.Off;
    var calls: Call[] = [];                 // le plus récent d'abord
    var call: int = 0;                      // celui que l'on regarde
    var values: Value[] = [];               // ce que valent ses noms,
    var extras: Value?[] = [];              // et ce que l'on surveille, dans l'ordre de watched ; null si cela ne se lit pas ici
    var fault: string = "";                 // celle qui arrête le jeu
    var isOver: bool = false;               // le jeu a fini ; gallop, lui, range encore
    var version: int = 0;                   // augmente dès que tout cela change
    private let folder: string;             // celui du jeu, avec un / à la fin,
    private let whole: string;              // et sans lien sur le chemin
    private var wire: Wire? = null;
    private var number: int = 0;
    private let asked: ((Json, string) => void)[int] = [];
    private var isReady: bool = false;      // il attend nos points d'arrêt
    private var thread: int = 1;
    private var movedAt: double = -10;
    private let opened: bool[string] = ["this": true];              // ce que l'on a déplié
    private var old: string[string] = [];                           // les valeurs de l'arrêt d'avant
    private let moves: Change[][string] = [];                       // ce que l'on a tapé depuis que le jeu est parti
    // Le pas en cours.
    private var way: Way = Way.Over;
    private var from: Call? = null;                                 // d'où il part ; null hors du jeu
    private var depth: int = 0;
    private var wasOut: bool = false;                               // on vient de ressortir du moteur
    private var tries: int = 0;

    constructor(folder: string) {
        this.folder = folder;
        whole = (fullPath(folder) ?? folder) + "/";
    }

    // --- Les points d'arrêt ---

    method(Stop?) stopAt(path: string, line: int) { return stops.find(s => s.path == path && s.line == line); }

    method toggle(path: string, line: int, text: string) {
        if (let s = stopAt(path, line)) { remove(s); return; }
        let s = Stop(path, line);
        s.text = text.trim();
        stops.push(s);
        stops.sortBy(s => "${s.path} ${"${s.line}".alignRight(8)}");
        place(path);
    }
    method remove(s: Stop) { let i = stops.indexOf(s) ?? return; stops.removeAt(i); place(s.path); }

    // Redit au jeu où s'arrêter dans ce fichier.
    method place(path: string) {
        version++;
        if (!isReady) { return; }
        let all = stops.filter(s => s.path == path && s.isOn);
        let lines = all.map(s => {
            let o = ["line": Json.Int(before(path, s.line) + 1)];
            if (s.condition != "") { o["condition"] = Json.Text(readable(s.condition)); }
            if (s.words != "") { o["logMessage"] = Json.Text(readable(s.words)); }
            return Json.Object(o);
        });
        ask("setBreakpoints", ["source": Json.Object(["path": Json.Text(if (isWholePath(path)) path else folder + path)]), "breakpoints": Json.List(lines)], (r, problem) => {
            for (let i, b in r["breakpoints"].items()) {
                if (i >= all.length) { break; }
                let s = all[i];
                s.problem = if (b["verified"].toBool() ?? false) "" else capital(b["message"].text() ?? "ce point ne sert à rien");
                // La ligne ne fait rien : le jeu s'arrêtera à la suivante.
                if (s.problem == "") { s.line = after(path, (b["line"].toInt() ?? 1) - 1); }
            }
            merge(path);
        });
    }
    // Deux points au même endroit n'en font qu'un.
    private method merge(path: string) {
        var i = 0;
        while (i < stops.length) {
            let s = stops[i];
            if (s.path == path && stops.indexOf(stopAt(path, s.line)!) != i) { stops.removeAt(i); } else { i++; }
        }
        version++;
    }

    // Ce fichier change : ses points suivent leur ligne.
    method follow(path: string, c: Change) {
        if (state != Trip.Off) { if (let all = moves[path]) { all.push(c); } else { moves[path] = [c]; } }
        if (!c.old.contains("\n") && !c.new.contains("\n")) { return; }
        for (let s in stops) { if (s.path == path) { s.line = placeAt(s.line, 0).after(c).line; } }
        merge(path);
    }
    // Ce fichier n'a que tant de lignes : on y avait tapé, sans l'enregistrer.
    method fit(path: string, count: int) {
        for (let s in stops) { if (s.path == path) { s.line = min(s.line, count - 1); } }
        merge(path);
    }
    method rename(from: string, to: string) { for (let s in stops) { if (s.path == from) { s.path = to; } } version++; }
    method forget(path: string) { for (let s in stops.filter(s => s.path == path)) { remove(s); } }

    // Une ligne du jeu qui tourne est maintenant là ; et l'inverse.
    private method(int) after(path: string, line: int) {
        var p = placeAt(line, 0);
        for (let c in moves[path] ?? []) { p = p.after(c); }
        return p.line;
    }
    private method(int) before(path: string, line: int) {
        let all = moves[path] ?? return line;
        var l = line;
        for (var i = all.length - 1; i >= 0; i--) { l = lineBefore(l, all[i]); }
        return l;
    }

    // --- Lancer, arrêter ---

    // Se prépare à suivre un jeu. Renvoie ce qu'il faut dire à gallop pour qu'il lance celui-ci.
    method(string[]) begin(scene: string) {
        end();
        let w = Wire();
        wire = w;
        state = Trip.Starting;
        moves.clear();
        for (let s in stops) { s.problem = ""; }
        ask("initialize", [], (r, problem) => { });
        ask("launch", [], (r, problem) => { });
        return ["debug", "--editor", "${w.port}", "main.gp", "--editor", scene];
    }

    // Cesse de le suivre : gallop l'arrête, et range. Rend la liaison, à garder jusqu'à ce qu'il ait fini.
    method(Wire?) end() {
        let w = wire;
        if (w != null) { ask("disconnect", [], (r, problem) => { }); }
        wire = null;
        asked.clear();
        old = [];
        isOver = false;
        leave();
        return w;
    }
    private method leave() {
        state = Trip.Off;
        isReady = false;
        from = null;
        clear();
    }
    private method clear() {
        calls = [];
        call = 0;
        values = [];
        extras = [];
        fault = "";
        version++;
    }

    method(bool) isOn() { return state != Trip.Off; }
    method(bool) isHalted() { return state == Trip.Halted; }
    // Arrêté, ou entre deux pas : ce que l'on sait du dernier arrêt se montre encore.
    method(bool) isShown() { return calls.length > 0 && (isHalted() || clock() - movedAt < SHORT); }
    // Le jeu a-t-il repris pour de bon ?
    method(bool) isAway() { return state != Trip.Halted && clock() - movedAt >= SHORT; }
    method(Call?) current() { return if (isShown()) calls[call] else null; }

    // --- Avancer ---

    method go() { if (isHalted()) { from = null; move("continue"); } }
    method over() { step(Way.Over); }
    method into() { step(Way.In); }
    method out() { step(Way.Out); }
    // Arrête le jeu là où il en est : pris dans une boucle sans fin, par exemple.
    method halt() { if (state == Trip.Running) { ask("pause", [], (r, problem) => { }); } }

    private method step(w: Way) {
        if (!isHalted()) { return; }
        way = w;
        from = if (calls[0].isOurs) calls[0] else null;
        depth = calls.length;
        wasOut = false;
        tries = 0;
        move(nameOf(w));
    }
    private static method(string) nameOf(w: Way) { return match (w) { Over => "next"; In => "stepIn"; Out => "stepOut"; }; }
    private method move(name: string) {
        if (isHalted()) { old = []; remember(values, "${calls[call].name} "); for (let e in extras) { if (let v = e) { old["= ${v.name}"] = v.text; } } movedAt = clock(); }
        state = Trip.Running;
        ask(name, ["threadId": Json.Int(thread)], (r, problem) => { });
    }
    private method remember(all: Value[], who: string) { for (let v in all) { old[who + v.path] = v.text; remember(v.parts, who); } }

    // Un pas mène parfois dans le moteur, qui n'intéresse pas celui qui écrit un jeu : on en ressort, ou le jeu continue. Vrai si un autre pas est parti.
    private method(bool) goesOn(all: Call[]) {
        let f = from ?? return false;
        if (all.length == 0) { move("continue"); return true; }
        if (all[0].isOurs) {
            // Revenu au milieu de la même ligne : elle appelle peut-être encore autre chose.
            if (!(wasOut && way == Way.In && all.length == depth && all[0].line == f.line && tries < TRIES)) { return false; }
            wasOut = false;
            tries++;
            move("stepIn");
            return true;
        }
        if (all.length > depth) { wasOut = true; move("stepOut"); } else { move("continue"); }
        return true;
    }

    // --- Chaque image ---

    // Lit ce que dit gallop.
    method watch(ed: Editor) {
        let w = wire ?? return;
        let until = clock() + PATIENT;
        while (true) {
            let isNear = (asked.length > 0 || state == Trip.Running && clock() - movedAt < SHORT) && clock() < until;
            let m = w.receive(if (isNear) 0.002 else 0) ?? { if (isNear) { continue; } return; };
            hear(ed, parseJson(m));
        }
    }

    private method hear(ed: Editor, m: Json) {
        let body = m["body"];
        if (m["type"].text() == "response") {
            let id = m["request_seq"].toInt() ?? return;
            let then = asked[id] ?? return;
            asked.remove(id);
            then(body, if (m["success"].toBool() ?? false) "" else m["message"].text() ?? "?");
            return;
        }
        match (m["event"].text() ?? "") {
            "initialized" => {
                isReady = true;
                let paths: string[] = [];
                for (let s in stops) { if (!paths.contains(s.path)) { paths.push(s.path); } }
                for (let p in paths) { place(p); }
                ask("setExceptionBreakpoints", ["filters": Json.List([Json.Text("perdues")])], (r, problem) => { });
                ask("configurationDone", [], (r, problem) => { state = Trip.Running; });
            }
            "stopped" => halted(ed, body);
            "output" => ed.note((body["output"].text() ?? "").trim(), false);
            "terminated" => { leave(); isOver = true; }
            else => { }
        }
    }

    private method ask(name: string, params: Json[string], then: (Json, string) => void) {
        number++;
        asked[number] = then;
        wire!.send(toJson(Json.Object(["seq": Json.Int(number), "type": Json.Text("request"), "command": Json.Text(name), "arguments": Json.Object(params)])));
    }

    // --- Un arrêt ---

    private method halted(ed: Editor, body: Json) {
        thread = body["threadId"].toInt() ?? 1;
        let reason = body["reason"].text() ?? "";
        ask("stackTrace", ["threadId": Json.Int(thread)], (r, problem) => {
            let all = r["stackFrames"].items().map(f => callOf(f));
            if (reason == "step" && goesOn(all)) { return; }
            state = Trip.Halted;
            clear();
            calls = all;
            fault = if (reason == "exception") body["text"].text() ?? "" else "";
            if (all.length == 0) { return; }
            pick(all.indexOf(all.find(c => c.isOurs) ?? all[0])!);
            ed.halted();
        });
    }
    private method(Call) callOf(f: Json) {
        let path = nameIn(f["source"]["path"].text() ?? "");
        return Call { id: f["id"].toInt() ?? 0, name: f["name"].text() ?? "", path: path, line: after(path, (f["line"].toInt() ?? 1) - 1),
            isOurs: !isWholePath(path) && !path.startsWith("packages/") };
    }
    private method(string) nameIn(path: string) {
        let p = slashed(path);
        return if (p.startsWith(folder)) p.substring(folder.length) else if (p.startsWith(whole)) p.substring(whole.length) else p;
    }

    // Regarde cet appel.
    method pick(i: int) {
        call = i;
        values = [];
        let none: Value? = null;
        extras = watched.map(w => none);
        version++;
        let who = "${calls[i].name} ";
        ask("scopes", ["frameId": Json.Int(calls[i].id)], (r, problem) => {
            let all = r["scopes"].items();
            for (let k, s in all) {
                let code = s["variablesReference"].toInt() ?? 0;
                // Ceux des classes ne se lisent que si on les demande : il y en a beaucoup.
                if (k > 0) { values.push(Value(s["name"].text() ?? "", "static", "", "", code, 0)); continue; }
                load(code, "", 0, who, found => { values = found + values; version++; });
            }
        });
        for (let k, w in watched) { watch(k, w); }
    }
    private method watch(rank: int, expression: string) {
        read(expression, v => {
            if (rank >= extras.length || v == null) { return; }
            v.isNew = (old["= ${expression}"] ?? v.text) != v.text;
            extras[rank] = v;
            if (opened[v.path] ?? false) { open(v); }
            version++;
        });
    }

    // Ce que contient cette valeur, à partir de ce rang.
    private method load(code: int, path: string, start: int, who: string, then: (Value[]) => void) {
        ask("variables", ["variablesReference": Json.Int(code), "start": Json.Int(start), "count": Json.Int(MOST_PARTS)], (r, problem) => {
            var all = r["variables"].items();
            // D'un composant, on montre ce qu'en écrit le jeu, et l'objet qui le porte.
            let isPart = path == "this" && all.any(v => v["name"].text() == "myEntity") && all.any(v => v["name"].text() == "amStarted");
            if (isPart) { all = all.filter(v => !(v["name"].text() is "amStarted" or "myKind" or "myTies")); all.sortBy(v => if (v["name"].text() is "myEntity" or "isActive") 1 else 0); }
            let found = all.map(v => {
                let name = v["name"].text() ?? "";
                let n = valueOf(v, if (isPart && name == "myEntity") "entity()" else name, if (path == "") name else "${path}.${name}");
                n.isNew = (old[who + n.path] ?? n.text) != n.text;
                return n;
            });
            for (let v in found) { if (v.code != 0 && (opened[v.path] ?? false)) { open(v); } }
            then(found);
        });
    }
    private static method(Value) valueOf(v: Json, name: string, path: string) {
        return Value(name, path, v["type"].text() ?? "", (v["value"].text() ?? v["result"].text()) ?? "", v["variablesReference"].toInt() ?? 0, v["indexedVariables"].toInt() ?? 0);
    }

    // Déplie cette valeur, ou la replie.
    method fold(v: Value) {
        if (v.isOpen) { v.isOpen = false; opened.remove(v.path); version++; } else { opened[v.path] = true; open(v); }
    }
    private method open(v: Value) {
        v.isOpen = true;
        if (v.parts.length == 0) { more(v); }
        version++;
    }
    // La suite d'un long tableau.
    method more(v: Value) { if (isHalted()) { load(v.code, v.path, v.parts.length, "${calls[call].name} ", found => { v.parts.pushAll(found); version++; }); } }

    // --- Lire une expression ---

    // Ce que vaut cette expression, dans l'appel que l'on regarde ; null si elle ne s'y lit pas.
    method read(expression: string, then: (Value?) => void) {
        if (!isHalted()) { then(null); return; }
        ask("evaluate", ["expression": Json.Text(readable(expression)), "frameId": Json.Int(calls[call].id), "context": Json.Text("hover")], (r, problem) => {
            then(if (problem == "") valueOf(r, expression, "= ${expression}") else null);
        });
    }
    method watchFor(expression: string) {
        if (watched.contains(expression)) { return; }
        watched.push(expression);
        extras.push(null);
        version++;
        if (isHalted()) { watch(watched.length - 1, expression); }
    }
    method unwatch(i: int) { watched.removeAt(i); if (i < extras.length) { extras.removeAt(i); } version++; }

    // --- D'une fois à l'autre ---

    method(SavedStop[]) saved() { return stops.map(s => SavedStop { path: s.path, line: s.line, condition: s.condition, words: s.words, isOn: s.isOn, text: s.text }); }
    method resume(all: SavedStop[], expressions: string[]) {
        for (let a in all) {
            let s = Stop(a.path, a.line);
            s.condition = a.condition;
            s.words = a.words;
            s.isOn = a.isOn;
            s.text = a.text;
            stops.push(s);
        }
        watched.pushAll(expressions);
    }
}

// Le débogueur lit les champs, et n'appelle aucune méthode : celles-ci ne font que rendre un champ de Component et d'Entity.
private method(string) readable(expression: string) { return expression.replace("entity()", "myEntity").replace("world()", "myEntity.home"); }

private method(string) capital(s: string) { return if (s == "") s else "${s[0]}".toUpper() + s.substring(1); }

// Où était cette ligne, avant ce changement.
private method(int) lineBefore(line: int, c: Change) {
    let end = c.end().line;
    return if (line <= c.from.line) line else if (line > end) line - end + c.oldEnd().line else min(line, c.oldEnd().line);
}

// « 0.016666666666666666 » devient « 0.0166667 ».
private method(string) rounded(text: string) {
    if (text.length < 9 || text.contains("e")) { return text; }
    let x = text.toDouble() ?? return text;
    let size = abs(x);
    if (size >= 1e6 || size < 1e-6) { return text; }
    // Six chiffres qui comptent, sans les zéros de la fin.
    var kept = 5;
    var top = 10.0;
    while (top <= size) { top *= 10; kept--; }
    top = 1.0;
    while (size < top) { top /= 10; kept++; }
    let unit = pow(10.0, kept);
    let whole = round(size * unit);
    let first = int(whole / unit);
    var rest = "${whole - first * round(unit)}";
    while (rest.length < kept) { rest = "0" + rest; }
    while (rest.length > 1 && rest.last() == '0') { rest = rest.substring(0, rest.length - 1); }
    return "${if (x < 0) "-" else ""}${first}.${rest}";
}

test "un nombre se lit sans ses dernières décimales" {
    for (let a, b in ["0.016666666666666666": "0.0166667", "-45.000000000000014": "-45.0", "1.5": "1.5", "999.9999999999": "1000.0", "123456.789012": "123457.0", "0.00012345678912": "0.000123457", "null": "null",
        "1.2345678e-20": "1.2345678e-20", "12345678.123": "12345678.123"]) { if (rounded(a) != b) { println("${a} : ${rounded(a)}"); } check(rounded(a) == b); }
}

// Ce que l'on montre dans cette ligne : le nom qui est là, et ce dont il est un champ. « entity().rotation.y », la souris sur « y » ; vide s'il n'y a pas de nom.
method(string) expressionAt(line: string, column: int) {
    let isIn = (i: int) => i >= 0 && i < line.length && isNamed(line[i]);
    if (!isIn(column)) { return ""; }
    var to = column;
    while (isIn(to)) { to++; }
    var from = column;
    while (true) {
        while (isIn(from - 1)) { from--; }
        if (from < 2 || line[from - 1] != '.') { break; }
        if (isIn(from - 2)) { from--; continue; }
        let call = ["entity()", "world()"].copy().find(w => line.substring(0, from - 1).endsWith(w)) ?? return "";
        from -= call.length + 1;
        if (from > 0 && (isIn(from - 1) || line[from - 1] == '.')) { return ""; }
        break;
    }
    // Le nom d'une méthode n'a pas de valeur ; un nombre se lit déjà.
    if (to < line.length && line[to] is '(' or '<' || line[from] >= '0' && line[from] <= '9') { return ""; }
    return line.substring(from, to);
}
method(bool) isNamed(c: char) { return c >= 'a' && c <= 'z' || c >= 'A' && c <= 'Z' || c >= '0' && c <= '9' || c == '_'; }

test "l'expression que montre la souris" {
    let line = "    entity().rotation.y += speed * this.bag.coins[2] - floor(x1);";
    let at = (word: string) => expressionAt(line, line.indexOf(word)!);
    check(at("y +=") == "entity().rotation.y" && at("rotation") == "entity().rotation" && at("speed") == "speed" && at("eed") == "speed");
    check(at("coins") == "this.bag.coins" && at("bag") == "this.bag" && at("this") == "this");
    check(at("entity") == "" && at("floor") == "" && at("2]") == "" && at("* ") == "" && at("x1") == "x1");
    check(expressionAt("a.b().c", 6) == "" && expressionAt("", 0) == "" && expressionAt("x", 0) == "x" && expressionAt("x", 1) == "");
}

test "les points d'arrêt suivent leur ligne pendant que l'on écrit" {
    let t = Tracker("/jeu/");
    t.toggle("spin.gp", 7, "  a();  ");
    t.toggle("spin.gp", 3, "b();");
    t.toggle("door.gp", 7, "c();");
    let lines = () => t.stops.map(s => "${s.path}:${s.line}").join(" ");
    check(lines() == "door.gp:7 spin.gp:3 spin.gp:7" && t.stops[2].text == "a();");
    let down = Change { from: placeAt(4, 2), old: "", new: "\n  x\n" };
    t.follow("spin.gp", down);
    check(lines() == "door.gp:7 spin.gp:3 spin.gp:9");
    t.follow("spin.gp", Change { from: placeAt(3, 0), old: "b\nc\nd\ne\nf\ng\nh", new: "" });            // les deux sur la même ligne
    check(lines() == "door.gp:7 spin.gp:3");
    t.toggle("spin.gp", 3, "");
    check(lines() == "door.gp:7");
    // Une ligne d'avant ce changement, et la même après.
    for (let l in [0, 3, 4, 5, 6, 20]) { check(lineBefore(placeAt(l, 0).after(down).line, down) == l); }
    let less = Change { from: placeAt(4, 2), old: "\n  x\n", new: "" };
    for (let l in [0, 4, 7, 20]) { check(lineBefore(placeAt(l, 0).after(less).line, less) == l); }
}
