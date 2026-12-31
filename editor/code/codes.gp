// Les onglets de code : les ouvrir, les enregistrer, suivre ce que d'autres programmes en font, et ce qui touche plusieurs fichiers à la fois.
import editor.code.page;
import editor.code.server;
import editor.code.text;
import editor.code.tracker;
import editor.code.typing;
import editor.editor;
import editor.files;
import editor.look;
import editor.panels;
import platform.system;

private let SIZES = [9.0, 10.0, 11.0, 12.0, 13.0, 14.0, 15.0, 16.0, 18.0, 20.0, 24.0];

// Ce que l'on garde d'un onglet d'une fois à l'autre.
struct SavedPage {
    path: string = "";
    content: string = "";                   // ce qu'il contenait, s'il n'était pas enregistré ;
    isChanged: bool = false;
    line: int = 0;
    column: int = 0;
    offset: double = 0;                     // et de combien il avait défilé
}

class Codes {
    var pages: Page[] = [];
    var front: Page? = null;                // celui de devant ; null : une scène, ou un modèle
    var size: double = 13;                  // celle des lettres
    let server: Server;
    let tracker: Tracker;
    let problems: string[] = [];
    private let folder: string;
    private var compareAt: double = 0;      // quand regarder de nouveau si des fichiers ont changé

    constructor(folder: string) {
        this.folder = folder;
        let p = problems;
        server = Server(folder, s => p.push(s));
        tracker = Tracker(folder);
    }

    // --- Ouvrir ---

    // Un fichier du jeu se nomme depuis son dossier ; un autre, par son chemin complet.
    method(string) nameOf(path: string) {
        if (!isWholePath(path)) { return path; }
        let p = fullPath(path) ?? path;
        return if (p.startsWith(folder)) p.substring(folder.length) else p;
    }
    private method(string) wholeOf(path: string) { return if (isWholePath(path)) path else folder + path; }
    method(string) dateOf(p: Page) { return string(fileDate(wholeOf(p.path)) ?? return ""); }

    // Ouvre ce fichier, ou y retourne ; à cette ligne, ou là où l'on en était si elle vaut 0.
    method(Page?) open(ed: Editor, file: string, line: int) {
        let path = nameOf(slashed(file));
        let old = pages.find(p => p.path == path);
        let p = old ?? {
            let text = readFile(wholeOf(path)) ?? { ed.note("Impossible de lire « ${path} »", true); return null; };
            let new = Page(path, text, isWholePath(path) || path.startsWith("packages/") || path == "components.gp", tracker);
            new.date = dateOf(new);
            pages.push(new);
            tracker.fit(path, new.text.lines.length);
            give new;
        };
        ed.showCode(p);
        if (line > 0) { let at = p.text.fit(placeAt(line - 1, 0)); p.goTo(placeAt(at.line, indentOf(p.text.lines[at.line])), placeAt(at.line, indentOf(p.text.lines[at.line]))); }
        return p;
    }

    // --- Enregistrer ---

    method(bool) save(ed: Editor, p: Page) {
        if (p.isLocked) { return true; }
        if (p.isStale) { ed.note("Un autre programme a changé « ${p.path} » : choisis d'abord, en haut de son onglet, ce que tu gardes", true); return false; }
        if (!writeFile(wholeOf(p.path), p.content())) { ed.note("Impossible d'écrire « ${p.path} »", true); return false; }
        p.keep(dateOf(p));
        ed.note("${p.path} est enregistré", false);
        ed.look();
        return true;
    }

    // Regarde aussitôt si des fichiers ont changé.
    method look() { compareAt = 0; }

    // Reprend ce que contient le fichier.
    method reload(ed: Editor, p: Page) {
        p.take(readFile(wholeOf(p.path)) ?? { ed.note("Impossible de lire « ${p.path} »", true); return; });
        p.keep(dateOf(p));
    }

    // Des fichiers ont peut-être changé hors d'ici : ceux que l'on n'a pas touchés suivent, les autres demandent.
    method compare(ed: Editor) {
        if (clock() < compareAt) { return; }
        compareAt = clock() + 0.5;
        for (let p in pages) {
            let date = dateOf(p);
            if (date == p.date || p.isStale) { continue; }
            if (date == "") { p.isChanged = true; p.date = ""; continue; }          // il n'existe plus : l'onglet le garde
            if (readFile(wholeOf(p.path)) == p.content()) { p.keep(date); }
            else if (p.isChanged) { p.isStale = true; } else { reload(ed, p); }
        }
    }

    // --- Un fichier change de nom, ou s'en va ---

    method follow(from: string, to: string) {
        tracker.rename(from, to);
        for (let p in pages) { if (p.path == from) { p.path = to; p.date = dateOf(p); } }
    }
    method(bool) hasUnsaved(files: string[]) { return pages.any(p => p.isChanged && files.contains(p.path)); }

    // --- Plusieurs fichiers à la fois ---

    // Fait ces changements. Un fichier ouvert les montre dans son onglet ; un autre change sur le disque. `isSaved` enregistre tout.
    method apply(ed: Editor, edits: Edit[], isSaved: bool) {
        let files: Edit[][string] = [];
        for (let e in edits) { let f = nameOf(e.path); if (let all = files[f]) { all.push(e); } else { files[f] = [e]; } }
        for (let f, all in files) {
            let p = pages.find(p => p.path == f);
            if (p == null && isWholePath(f) || p != null && p.isLocked) { ed.note("« ${f} » n'est pas dans ton jeu : il n'a pas changé", true); continue; }
            let t = p?.text ?? Text(readFile(folder + f) ?? continue, false);
            all.sortDownBy(e => e.from.line * 1000000 + e.from.column);
            t.act("", () => { for (let e in all) { t.change(inText(t, e.from), inText(t, e.to), e.text); } });
            if (p != null) { p.settle(); if (isSaved) { save(ed, p); } }
            else if (!writeFile(folder + f, t.whole())) { ed.note("Impossible d'écrire « ${f} »", true); }
        }
        ed.look();
    }

    method goToDeclaration(ed: Editor, p: Page, at: Place) {
        server.declaration(p, at, w => { if (w == null) { ed.note("Ce nom n'est déclaré dans aucun fichier : il vient de Gallop", false); } else { go(ed, w); } });
    }
    private method go(ed: Editor, w: Where) {
        let p = open(ed, w.path, 0) ?? return;
        p.goTo(inText(p.text, w.from), inText(p.text, w.to));
    }

    // Partout où ce nom sert, dans une liste.
    method showUses(ed: Editor, p: Page, at: Place, x: double, y: double) {
        server.uses(p, at, all => {
            if (all.length == 0) { ed.note("Aucun nom à chercher ici", false); return; }
            let texts: string[][string] = [];
            let names = all.map(w => {
                let f = nameOf(w.path);
                let lines = pages.find(p => p.path == f)?.text.lines ?? texts[f] ?? { let l = readLines(w.path) ?? []; texts[f] = l; give l; };
                let line = if (w.from.line < lines.length) lines[w.from.line].trim() else "";
                return "${editor.files.nameIn(f)}:${w.from.line + 1}   ${if (line.length > 70) line.substring(0, 70) + "..." else line}";
            });
            ed.ui.menu(x, y, 300, names, -1, i => go(ed, all[i]));
        });
    }

    method askRename(ed: Editor, p: Page) {
        let at = p.text.wordAt(p.text.caret)[0];
        server.canRename(p, at, (name, problem) => {
            if (name == null) { ed.note(if (problem == "") "Il n'y a pas de nom à changer ici" else problem, true); return; }
            ed.askName("Un autre nom pour « ${name} », partout où il sert", "", name, "Renommer", new => {
                if (new == name) { return; }
                server.rename(p, at, new, (edits, problem) => {
                    if (problem != "") { ed.note(problem, true); return; }
                    apply(ed, edits, true);
                    ed.note("« ${name} » s'appelle maintenant « ${new} » : ${edits.length} ${if (edits.length > 1) "endroits ont changé" else "endroit a changé"}", false);
                });
            });
        });
    }

    method askLine(ed: Editor, p: Page) {
        ed.askName("Aller à la ligne", "1 à ${p.text.lines.length}", "", "Aller", s => {
            let line = s.toInt() ?? { ed.note("« ${s} » n'est pas un numéro de ligne", true); return; };
            let at = p.text.fit(placeAt(line - 1, 0));
            p.goTo(at, at);
        });
    }

    // Le menu du clic droit.
    method ask(ed: Editor, p: Page, x: double, y: double) {
        let at = p.text.caret;
        let word = p.text.wordAt(at);
        let isName = p.text.isCode && word[0] != word[1] && !p.text.isQuoted(placeAt(at.line, word[0].column + 1));
        let isFree = !p.isLocked;
        let all: Item[] = [];
        let acts: (() => void)[] = [];
        let add = (item: Item, act: () => void) => { all.push(item); acts.push(act); };
        if (p.text.isCode) {
            add(Item { name: "Aller à sa déclaration", keys: "Ctrl + clic", isActive: isName }, () => goToDeclaration(ed, p, word[0]));
            add(Item { name: "Voir où il sert", isActive: isName }, () => showUses(ed, p, word[0], x, y));
            add(Item { name: "Renommer partout...", keys: "F2", isActive: isName && isFree }, () => askRename(ed, p));
            add(Item { name: "" }, () => { });
        }
        add(Item { name: "Couper", keys: "Ctrl X", isActive: isFree }, () => p.cut(ed.ui));
        add(Item { name: "Copier", keys: "Ctrl C" }, () => p.copy(ed.ui));
        add(Item { name: "Coller", keys: "Ctrl V", isActive: isFree }, () => p.paste(ed.ui));
        add(Item { name: "" }, () => { });
        if (p.text.isCode) { add(Item { name: "Mettre en commentaire", keys: "Ctrl /", isActive: isFree }, () => p.text.comment()); }
        add(Item { name: "Chercher", sign: Sign.Search, keys: "Ctrl F" }, () => p.finder.open(ed.ui, p, false));
        ed.ui.menu(x, y, 220, all, i => acts[i]());
    }

    method zoom(way: double) {
        let i = SIZES.indexOf(size) ?? 4;
        size = SIZES[max(0, min(i + (if (way > 0) 1 else -1), SIZES.length - 1))];
    }

    // --- Reprendre où l'on en était ---

    method(int) edits() { return pages.map(p => p.text.edits).sum(); }
    method(SavedPage[]) state(hasContent: bool) {
        return pages.map(p => SavedPage { path: p.path, content: if (hasContent && p.isChanged) p.content() else "", isChanged: hasContent && p.isChanged,
            line: p.text.caret.line, column: p.text.caret.column, offset: p.offset() });
    }
    method resume(ed: Editor, all: SavedPage[]) {
        for (let s in all) {
            let isHere = fileExists(wholeOf(s.path));
            if (!isHere && !s.isChanged) { continue; }
            if (!isHere) { pages.push(Page(s.path, "", false, tracker)); }
            let p = (if (isHere) open(ed, s.path, 0) else pages.last()) ?? continue;
            if (s.isChanged) {
                p.take(s.content);
                p.isChanged = true;
                ed.note("L'éditeur s'était arrêté sans enregistrer « ${p.path} » : le voici tel qu'il était", true);
            }
            p.text.go(placeAt(s.line, s.column), false);
            p.slideTo(s.offset);
        }
    }
}
