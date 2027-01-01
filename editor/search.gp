// Chercher partout, par Ctrl K : une action des menus, un objet, un fichier, un réglage, un composant à ajouter. On tape quelques lettres, Entrée y va.
import editor.docks;
import editor.editor;
import editor.files;
import editor.inspector;
import editor.look;
import editor.panels;
import editor.things;
import platform.input;
import scene;

// Une chose que l'on peut trouver. `detail` dit ce qu'elle est.
struct Found { name: string; detail: string; sign: Sign; ink: Ink; go: () => void; }

private let TALL = 30.0;                    // une ligne
private let MOST = 60;                      // au-delà, il faut taper une lettre de plus

class Search {
    private var text: string = "";
    private var at: int = 0;                // celle que prendrait Entrée

    // Le champ du haut de la fenêtre.
    method field(ed: Editor, a: Area) {
        let ui = ed.ui;
        ui.put("Chercher partout", a);
        let isHot = ui.isOver(a) && !ui.isBusy();
        ui.box(a, (if (isHot) Ink.Raised else Ink.Card).color(), 7);
        ui.sign(Sign.Search, a.x + 9, a.y + 6, 14, Ink.Faint.color());
        ui.label(a.afterLeft(29).beforeRight(52), "Chercher partout", NORMAL, Ink.Faint.color());
        let key = area(a.right() - 48, a.y + 4, 42, a.height - 8);
        ui.box(key, Ink.Raised.color(), 4);
        ui.centered(key, "Ctrl K", 10.5, Ink.Pale.color());
        if (isHot) { ui.show(Pointer.Hand); }
        if (ui.wasClicked(a)) { open(ed); }
    }

    method open(ed: Editor) { ask(ed, "Un objet, un fichier, un réglage, une action...", s => found(ed, s)); }

    // Fait choisir l'une de ces choses.
    method pick(ed: Editor, hint: string, all: Found[]) {
        ask(ed, hint, s => {
            let words = wordsIn(s);
            let best: Found[][] = [[], [], []];
            for (let f in all) { best[if (words.length == 0) 0 else rankOf(plain(f.name), plain(f.detail), words) ?? continue].push(f); }
            return best[0] + best[1] + best[2];
        });
    }

    private method ask(ed: Editor, hint: string, find: (string) => Found[]) {
        let ui = ed.ui;
        text = "";
        at = 0;
        let wide = min(620, ui.width - 40);
        let tall = min(66 + 13 * TALL, ui.height - 100);
        ui.open(area((ui.width - wide) / 2, 58, wide, tall), false, a => {
            ui.field("search", area(a.x + 12, a.y + 12, a.width - 24, 32), text, hint, s => { text = s; });
            let input = ui.input;
            if (input.wasPressed(Key.Escape)) { ui.close(); return; }
            let now = ui.valueOf("search", text);
            if (now != text) { text = now; at = 0; }
            let all = find(now);
            if (input.wasTyped(Key.Down)) { at++; }
            if (input.wasTyped(Key.Up)) { at--; }
            at = if (all.length == 0) 0 else (at + all.length) % all.length;
            let list = area(a.x + 8, a.y + 54, a.width - 14, a.height - 62);
            if (input.wasTyped(Key.Down) || input.wasTyped(Key.Up)) { ui.reveal("found", at * TALL, TALL, list.height); }
            if (all.length == 0) { ui.centered(list, "Rien ne porte ce nom.", NORMAL, Ink.Faint.color()); }
            var chosen: Found? = if (all.length > 0 && input.wasPressed(Key.Enter)) all[at] else null;
            ui.scroll("found", list, all.length * TALL, (offset, b) => {
                for (let i, f in all) {
                    let r = area(b.x, b.y + i * TALL - offset, b.width, TALL - 2);
                    if (r.bottom() < b.y || r.y > b.bottom()) { continue; }
                    ui.put("found ${f.name}", r);
                    if (ui.isOver(r) && (ui.movedX != 0 || ui.movedY != 0)) { at = i; }
                    if (i == at) { ui.box(r, Ink.Chosen.color(), 6); }
                    ui.sign(f.sign, r.x + 9, r.y + 6, 16, f.ink.color());
                    let wide = ui.textWidth(f.detail, SMALL) + 14;
                    ui.label(r.afterLeft(36).beforeRight(wide + 6), f.name, NORMAL, Ink.Text.color());
                    ui.label(r.atRight(wide), f.detail, SMALL, Ink.Faint.color());
                    if (ui.isOver(r)) { ui.show(Pointer.Hand); }
                    if (ui.wasClicked(r)) { chosen = f; }
                }
            });
            if (let f = chosen) { ui.close(); f.go(); }
        });
        ui.focus("search");
    }

    // Ce qui porte ces mots, le plus proche d'abord. Sans rien taper : les actions.
    private static method(Found[]) found(ed: Editor, text: string) {
        let words = wordsIn(text);
        let all: Found[][] = [[], [], []];
        let look = (f: Found) => {
            let name = plain(f.name);
            let rank = if (words.length == 0) 0 else rankOf(name, plain(f.detail), words) ?? return;
            all[rank].push(f);
        };
        for (let m in 0..<ed.bar.count()) { for (let c in ed.bar.menu(ed, m)) { if (c.item.name != "" && c.item.isActive) { look(Found { name: c.item.name, detail: "menu ${c.menu}", sign: c.item.sign ?? Sign.Right, ink: Ink.Blue, go: c.act }); } } }
        if (words.length == 0) { return all[0]; }
        // Des objets de même nom, au même endroit, ne font qu'une ligne, qui les choisit tous.
        let same: Entity[][string] = [];
        for (let e in ed.world.all()) {
            let key = "${e.name}\n${if (let p = e.parent()) "dans ${p.name}" else "objet"}";
            if (let s = same[key]) { s.push(e); } else { same[key] = [e]; }
        }
        if (!ed.doc.isTemplate()) { look(Found { name: "Scène", detail: "ses scripts", sign: Sign.Scene, ink: Ink.Blue, go: () => { ed.docks.show(Pane.Things); ed.chooseScene(); } }); }
        for (let key, s in same) {
            let k = lookOf(s[0]);
            let detail = key.substring(s[0].name.length + 1);
            look(Found { name: s[0].name, detail: if (s.length == 1) detail else "${s.length} objets${if (detail == "objet") "" else " " + detail}", sign: k.sign, ink: k.ink,
                go: () => { ed.docks.show(Pane.Things); for (let i, e in s) { ed.choose(e, i > 0); } ed.stage.focus(ed); } });
        }
        for (let f in Files.shown(ed)) {
            let k = signFor(f);
            let isOpened = isScene(f) || isTemplate(f) || isCode(f);
            look(Found { name: if (isCode(f)) nameIn(f) else baseOf(f), detail: if (folderOf(f) == "") "fichier" else "dans ${folderOf(f)}", sign: k.sign, ink: k.ink,
                go: () => { ed.fileList.reveal(f); if (isOpened) { ed.openFile(f); } else { ed.docks.show(Pane.Files); } } });
        }
        for (let s in settingsOf(ed)) { look(Found { name: s.name, detail: "réglage de ${s.title}", sign: s.sign, ink: s.ink, go: s.go }); }
        if (ed.edited().length > 0) {
            for (let k in ed.guide.parts(false) + (if (ed.isSceneChosen()) [] else ed.guide.parts(true))) {
                look(Found { name: titleOf(k.name), detail: "${if (k.isOurs) "composant" else "script"} à ajouter à ${if (ed.isSceneChosen()) "la scène" else ed.chosen().last().name}", sign: Sign.Plus, ink: Ink.Good, go: () => ed.addPart(k.name) });
            }
        }
        let best = all[0] + all[1] + all[2];
        return if (best.length > MOST) best.slice(0, MOST) else best;
    }
}

private method(string[]) wordsIn(text: string) { return plain(text).split(" ").filter(w => w != ""); }

// 0 : le nom commence ainsi ; 1 : l'un de ses mots ; 2 : ces lettres y sont ; null : il manque un mot.
private method(int?) rankOf(name: string, detail: string, words: string[]) {
    if (!words.all(w => name.contains(w) || detail.contains(w)) || !words.any(w => name.contains(w))) { return null; }
    return if (name.startsWith(words[0])) 0 else if (name.contains(" " + words[0])) 1 else 2;
}

test "le plus proche d'abord" {
    check(rankOf("piece", "dans pieces", ["pi"]) == 0 && rankOf("la piece", "", ["pi"]) == 1 && rankOf("epi", "", ["pi"]) == 2);
    check(rankOf("sol", "dans maison", ["mai"]) == null && rankOf("sol", "dans maison", ["so", "mai"]) == 0 && rankOf("sol", "", ["so", "x"]) == null);
}
