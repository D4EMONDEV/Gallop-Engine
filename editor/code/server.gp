// Ce que Gallop sait du code que l'on écrit : ses fautes et comment les corriger, ce qui peut suivre, où est déclaré un nom, qui s'en sert.
//
// « gallop lsp » y répond, dans un programme à part, selon le protocole LSP que suivent aussi les autres éditeurs. On ne l'attend jamais : chaque question
// dit que faire de sa réponse, quand elle viendra.
import core;
import editor.code.page;
import editor.code.text;
import platform.partner;
import platform.system;

// Une faute, ou un conseil, à cet endroit.
struct Mark {
    from: Place;
    to: Place;
    text: string;
    help: string = "";                      // sa solution
    why: string = "";
    isAdvice: bool = false;
    isUnused: bool = false;                 // rien ne s'en sert : cela se lit en plus pâle
}

// Un morceau de ce fichier à remplacer. Le chemin est complet.
struct Edit { path: string; from: Place; to: Place; text: string; }

// Ce qui peut suivre le curseur.
struct Offer {
    name: string;
    sort: Sort;
    detail: string;                         // son type, ou sa déclaration
    help: string;
    text: string;                           // ce qui s'écrit ; « $0 » y marque la place du curseur
    order: string;                          // les plus proches d'abord
    module: string;                         // ce qu'il faut importer pour s'en servir,
    more: Edit[];                           // et ce que cela écrit plus haut
}
enum Sort { Method, Name, Type, Case, Constant, Word, File }

// La méthode que l'on est en train d'appeler. « from » et « to » : son paramètre du moment, dans `text`.
struct Usage { text: string; from: int; to: int; help: string; rank: int; count: int; }

struct Fix { title: string; edits: Edit[]; }
struct Where { path: string; from: Place; to: Place; }

private let START_AGAIN = 3;                // combien de fois le relancer s'il s'arrête

class Server {
    private let folder: string;             // celui du jeu, avec un / à la fin
    private let say: (string) => void;      // ce qui ne va pas
    private var partner: Partner? = null;
    private var isReady: bool = false;      // il a répondu à la première question
    private var isOff: bool = false;
    private var falls: int = 0;
    private var number: int = 0;
    private let asked: ((Json, string) => void)[int] = [];
    private let known: Page[string] = [];   // les fichiers qu'il a, par leur chemin

    constructor(folder: string, say: (string) => void) { this.folder = folder; this.say = say; }

    // --- Chaque image ---

    // Lui dit ce qui a changé dans ces fichiers, et lit ce qu'il répond.
    method watch(pages: Page[]) {
        let all = pages.filter(p => p.text.isCode);
        if (all.length == 0 && partner == null || isOff) { return; }
        if (partner == null) { start(); }
        let p = partner ?? return;
        for (let m in p.messages()) { try { hear(parseJson(m)); } catch (e: JsonError) { say("« gallop lsp » : ${e.message}"); } }
        for (let s in p.complaints()) { say(s); }
        if (!p.isRunning()) { fall(); return; }
        if (!isReady) { return; }
        for (let path, old in known.copy()) { if (!all.any(o => o == old && pathOf(o) == path)) { close(path); } }
        // Une analyse à la fois : pendant une frappe rapide, celles du milieu ne serviraient à rien.
        for (let o in all) { if (o.awaited == 0) { sync(o); } }
    }

    // Attend-on encore une réponse ?
    method(bool) isBusy() { return !isOff && (!isReady || asked.length > 0 || known.values().any(p => p.awaited > 0 || p.sent != p.text.edits)); }

    private method start() {
        try { partner = Partner("gallop", ["lsp"], folder.substring(0, folder.length - 1)); } catch (e: EngineError) {
            isOff = true;
            say("Le code s'écrira sans l'aide de Gallop : ${e.message}");
            return;
        }
        ask("initialize", ["rootUri": Json.Text(uriOf(folder.substring(0, folder.length - 1))),
            "capabilities": parseJson("{\"textDocument\": {\"completion\": {\"completionItem\": {\"snippetSupport\": true}}}}")], (r, problem) => { isReady = true; });
    }

    // Il s'est arrêté : un autre reprend tout.
    private method fall() {
        partner = null;
        isReady = false;
        asked.clear();
        for (let p in known.values()) { p.awaited = 0; p.sent = -1; }
        known.clear();
        falls++;
        if (falls > START_AGAIN) { isOff = true; }
        say(if (isOff) "« gallop lsp » s'arrête sans cesse : le code s'écrira sans son aide" else "« gallop lsp » s'est arrêté, et se relance");
    }

    private method hear(m: Json) {
        if (let id = m["id"].toInt()) {
            let then = asked[id] ?? return;
            asked.remove(id);
            then(m["result"], m["error"]["message"].text() ?? "");
            return;
        }
        if (m["method"].text() != "textDocument/publishDiagnostics") { return; }
        let page = known[pathIn(m["params"]["uri"].text() ?? "")] ?? return;
        // Des questions ont pu envoyer deux textes de suite : seules comptent les fautes du dernier.
        page.awaited = max(0, page.awaited - 1);
        if (page.awaited > 0) { return; }
        page.marks = m["params"]["diagnostics"].items().map(d => markOf(page.text, d, page.since));
    }

    // --- Ses fichiers ---

    private method(string) pathOf(p: Page) { return if (isWholePath(p.path)) p.path else folder + p.path; }

    // Lui envoie ce texte, s'il a changé depuis la dernière fois.
    private method sync(p: Page) {
        if (p.sent == p.text.edits && known[pathOf(p)] == p) { return; }
        let uri = Json.Text(uriOf(pathOf(p)));
        let text = Json.Text(p.text.whole());
        if (known[pathOf(p)] == p) { tell("textDocument/didChange", ["textDocument": Json.Object(["uri": uri, "version": Json.Int(p.text.edits)]), "contentChanges": Json.List([Json.Object(["text": text])])]); }
        else { tell("textDocument/didOpen", ["textDocument": Json.Object(["uri": uri, "languageId": Json.Text("gallop"), "version": Json.Int(p.text.edits), "text": text])]); }
        known[pathOf(p)] = p;
        p.sent = p.text.edits;
        p.since.clear();
        p.awaited++;
    }
    private method close(path: string) {
        known.remove(path);
        tell("textDocument/didClose", ["textDocument": Json.Object(["uri": Json.Text(uriOf(path))])]);
    }
    // Ces fichiers ont changé sur le disque.
    method moved(files: string[]) {
        if (!isReady || files.length == 0) { return; }
        tell("workspace/didChangeWatchedFiles", ["changes": Json.List(files.map(f => Json.Object(["uri": Json.Text(uriOf(folder + f)), "type": Json.Int(2)])))]);
    }

    private method tell(name: string, params: Json[string]) {
        partner!.send(toJson(Json.Object(["jsonrpc": Json.Text("2.0"), "method": Json.Text(name), "params": Json.Object(params)])));
    }
    private method ask(name: string, params: Json[string], then: (Json, string) => void) {
        number++;
        asked[number] = then;
        partner!.send(toJson(Json.Object(["jsonrpc": Json.Text("2.0"), "id": Json.Int(number), "method": Json.Text(name), "params": Json.Object(params)])));
    }

    // --- Lui demander ---

    // Une question sur cet endroit de ce fichier, tel qu'il est maintenant.
    private method ask(name: string, p: Page, at: Place, more: Json[string], then: (Json, string) => void) {
        if (!isReady || !p.text.isCode) { then(Json.Null, ""); return; }
        sync(p);
        let params = ["textDocument": Json.Object(["uri": Json.Text(uriOf(pathOf(p)))]), "position": spot(p.text, at)];
        for (let k, v in more) { params[k] = v; }
        ask(name, params, then);
    }

    // Ce qui peut s'écrire ici.
    method complete(p: Page, at: Place, then: (Offer[]) => void) {
        ask("textDocument/completion", p, at, [], (r, problem) => {
            then(r.items().map(o => Offer { name: o["label"].text() ?? "", sort: sortOf(o["kind"].toInt() ?? 0), detail: o["detail"].text() ?? "",
                help: o["documentation"]["value"].text() ?? "", text: o["textEdit"]["newText"].text() ?? "", order: o["sortText"].text() ?? "",
                module: (o["labelDetails"]["description"].text() ?? "").replace("import ", ""), more: editsIn(o["additionalTextEdits"], pathOf(p), p.text) }));
        });
    }

    // La méthode dont on écrit les valeurs.
    method usage(p: Page, at: Place, then: (Usage?) => void) {
        ask("textDocument/signatureHelp", p, at, [], (r, problem) => {
            let all = r["signatures"].items();
            if (all.length == 0) { then(null); return; }
            let best = min(r["activeSignature"].toInt() ?? 0, all.length - 1);
            let params = all[best]["parameters"].items();
            let i = r["activeParameter"].toInt() ?? 0;
            let ends = if (i < params.length) params[i]["label"].items().map(e => e.toInt() ?? 0) else [0, 0];
            then(Usage { text: all[best]["label"].text() ?? "", from: ends[0], to: ends[1], help: all[best]["documentation"]["value"].text() ?? "", rank: best, count: all.length });
        });
    }

    // Ce qu'est ce nom : du Markdown, vide s'il n'y a rien à en dire.
    method explain(p: Page, at: Place, then: (string) => void) { ask("textDocument/hover", p, at, [], (r, problem) => then(r["contents"]["value"].text() ?? "")); }

    // Comment corriger cette faute.
    method fixes(p: Page, m: Mark, then: (Fix[]) => void) {
        let range = Json.Object(["start": spot(p.text, m.from), "end": spot(p.text, m.to)]);
        ask("textDocument/codeAction", p, m.from, ["range": range, "context": parseJson("{\"diagnostics\": []}")], (r, problem) => {
            then(r.items().map(f => Fix { title: f["title"].text() ?? "", edits: changesIn(f["edit"], p) }));
        });
    }

    method declaration(p: Page, at: Place, then: (Where?) => void) { ask("textDocument/definition", p, at, [], (r, problem) => then(if (r.isNull()) null else whereOf(r))); }
    method uses(p: Page, at: Place, then: (Where[]) => void) {
        ask("textDocument/references", p, at, ["context": parseJson("{\"includeDeclaration\": true}")], (r, problem) => then(r.items().map(w => whereOf(w))));
    }

    // Ce nom peut-il changer ? Rend ce nom, ou pourquoi il ne le peut pas.
    method canRename(p: Page, at: Place, then: (string?, string) => void) { ask("textDocument/prepareRename", p, at, [], (r, problem) => then(r["placeholder"].text(), problem)); }
    method rename(p: Page, at: Place, name: string, then: (Edit[], string) => void) {
        ask("textDocument/rename", p, at, ["newName": Json.Text(name)], (r, problem) => then(changesIn(r, p), problem));
    }

    // --- Lire ses réponses ---

    private method(Edit[]) changesIn(r: Json, p: Page) {
        let all: Edit[] = [];
        for (let uri, list in r["changes"].fields()) { all.pushAll(editsIn(list, pathIn(uri), p.text)); }
        return all;
    }
    private static method(Edit[]) editsIn(list: Json, path: string, text: Text) {
        return list.items().map(e => Edit { path: path, from: rawPlace(e["range"]["start"]), to: rawPlace(e["range"]["end"]), text: e["newText"].text() ?? "" });
    }
    private static method(Where) whereOf(r: Json) { return Where { path: pathIn(r["uri"].text() ?? ""), from: rawPlace(r["range"]["start"]), to: rawPlace(r["range"]["end"]) }; }
}

private method(Sort) sortOf(kind: int) {
    return match (kind) { 2, 3 => Sort.Method; 7, 8, 13, 22, 25 => Sort.Type; 20 => Sort.Case; 21 => Sort.Constant; 14 => Sort.Word; 9, 17 => Sort.File; else => Sort.Name; };
}

// Un message de Gallop : sa phrase, puis « Pourquoi : ... » et « Solution : ... », chacun sur sa ligne.
//
// Elle est celle du texte envoyé : ce que l'on a tapé depuis, `since`, l'a peut-être déplacée.
private method(Mark) markOf(t: Text, d: Json, since: Change[]) {
    var text = "";
    var why = "";
    var help = "";
    for (let l in (d["message"].text() ?? "").split("\n")) {
        if (l.startsWith("Solution : ")) { help = l.substring(11); }
        else if (l.startsWith("Pourquoi : ")) { why = l.substring(11); }
        else { text += if (text == "") l else " " + l; }
    }
    // Des précisions, qui ont parfois leur propre solution ; plusieurs fichiers disent souvent la même.
    for (let r in d["relatedInformation"].items()) {
        let parts = (r["message"].text() ?? "").split("\n");
        if (!why.contains(parts[0])) { why += (if (why == "") "" else " ") + parts[0]; }
        if (help == "") { if (let s = parts.find(l => l.startsWith("Solution : "))) { help = s.substring(11); } }
    }
    let place = (r: Json) => {
        var p = rawPlace(r);
        for (let c in since) { p = p.after(c); }
        return inText(t, p);
    };
    return Mark { from: place(d["range"]["start"]), to: place(d["range"]["end"]), text: text, help: help, why: why, isAdvice: d["severity"].toInt() != 1,
        isUnused: d["tags"].items().length > 0 };
}

// --- Des endroits ---

// Le protocole compte une lettre très rare, comme un emoji, pour deux. Un texte n'en a presque jamais : seule sa ligne est alors relue.
private method(Json) spot(t: Text, p: Place) {
    var c = p.column;
    for (let l in t.lines[p.line].substring(0, p.column)) { if (l > '\u{FFFF}') { c++; } }
    return Json.Object(["line": Json.Int(p.line), "character": Json.Int(c)]);
}
private method(Place) rawPlace(r: Json) { return placeAt(r["line"].toInt() ?? 0, r["character"].toInt() ?? 0); }

// Cet endroit que donne le protocole, dans ce texte.
method(Place) inText(t: Text, p: Place) {
    if (p.line >= t.lines.length) { return t.end(); }
    var left = p.column;
    var i = 0;
    let l = t.lines[p.line];
    while (left > 0 && i < l.length) { left -= if (l[i] > '\u{FFFF}') 2 else 1; i++; }
    return placeAt(p.line, i);
}

// --- Des adresses ---

private let PLAIN = "/-._~";

// « /home/Mes jeux/a.gp » devient « file:///home/Mes%20jeux/a.gp ». Windows y écrit la lettre du disque en minuscule.
private method(string) uriOf(path: string) {
    var uri = "file://";
    for (let c in if (path.startsWith("/")) path else "/${path.substring(0, 1).toLower()}${path.substring(1)}") {
        if (c >= 'a' && c <= 'z' || c >= 'A' && c <= 'Z' || c >= '0' && c <= '9' || PLAIN.contains("${c}")) { uri += c; continue; }
        for (let b in "${c}".toBytes()) { uri += "%${b.toHex(2).toUpper()}"; }
    }
    return uri;
}
private method(string) pathIn(uri: string) {
    let parts = uri.replace("file://", "").split("%");
    let bytes = parts[0].toBytes();
    for (let p in parts.slice(1, parts.length)) {
        bytes.push((if (p.length < 2) null else p.substring(0, 2).toInt(16)) ?? return uri);
        bytes.pushAll(p.substring(2).toBytes());
    }
    let path = bytes.toText() ?? return uri;
    return if (onWindows() && path.length > 2 && path[2] == ':') path.substring(1, 2).toUpper() + path.substring(2) else path;
}

test "une adresse et son chemin" {
    check(uriOf("/home/a/Mes jeux/été.gp") == "file:///home/a/Mes%20jeux/%C3%A9t%C3%A9.gp");
    check(pathIn("file:///home/a/Mes%20jeux/%C3%A9t%C3%A9.gp") == "/home/a/Mes jeux/été.gp");
    check(uriOf("C:/jeux/a.gp") == "file:///c%3A/jeux/a.gp");
}

test "un message de Gallop se lit en trois parties" {
    let d = parseJson("""
        {"range": {"start": {"line": 0, "character": 3}, "end": {"line": 0, "character": 5}}, "severity": 2, "tags": [1],
         "message": "« x » ne change jamais.\\nPourquoi : rien ne l'écrit.\\nSolution : « let » suffit."}
        """);
    check(markOf(Text("😀 abc", false), d, []) == Mark { from: placeAt(0, 2), to: placeAt(0, 4), text: "« x » ne change jamais.", why: "rien ne l'écrit.", help: "« let » suffit.",
        isAdvice: true, isUnused: true });
}
