// Le panneau « Fichiers » : ceux du projet, rangés par dossiers, et montrés tels qu'on les verra. Un double clic en ouvre un ; tiré, il se pose dans la scène,
// sur un objet, ou dans un réglage.
import editor.editor;
import editor.look;
import editor.panels;
import editor.pictures;
import editor.things;
import platform.input;

method(bool) isScene(f: string) { return f.endsWith(".scene"); }
method(bool) isTemplate(f: string) { return f.endsWith(".prefab"); }
method(bool) isImage(f: string) { let l = f.toLower(); return l.endsWith(".png") || l.endsWith(".jpg") || l.endsWith(".jpeg"); }
method(bool) isModel(f: string) { let l = f.toLower(); return l.endsWith(".glb") || l.endsWith(".gltf") || l.endsWith(".obj"); }
method(bool) isSound(f: string) { let l = f.toLower(); return l.endsWith(".wav") || l.endsWith(".ogg"); }
method(bool) isCode(f: string) { return f.endsWith(".gp"); }
// Ce qu'un réglage attend.
enum Sort { Picture, Model, Sound, Font, Scene }
method(bool) isOf(f: string, s: Sort) { return match (s) { Picture => isImage(f); Model => isModel(f); Sound => isSound(f); Font => isFont(f); Scene => isScene(f); }; }
method(bool) isFont(f: string) { return f.toLower().endsWith(".ttf"); }
// Un texte que l'éditeur sait aussi montrer.
method(bool) isPlainText(f: string) { return !isScene(f) && !isTemplate(f) && [".toml", ".md", ".txt", ".blocks", ".json", ".csv", ".glsl", ".vert", ".frag"].any(e => f.toLower().endsWith(e)); }

// « modeles/robot.glb » devient « robot » ; et avec son dossier seul, « modeles ».
method(string) baseOf(f: string) {
    let name = nameIn(f);
    return name.substring(0, name.lastIndexOf(".") ?? name.length);
}
method(string) nameIn(f: string) { return f.substring((f.lastIndexOf("/") ?? -1) + 1, f.length); }
method(string) folderOf(f: string) { return f.substring(0, f.lastIndexOf("/") ?? 0); }

// Le signe de ce fichier, quand il n'a pas d'image.
method(Look) signFor(f: string) {
    return if (isScene(f)) Look { sign: Sign.Scene, ink: Ink.Blue } else if (isTemplate(f)) Look { sign: Sign.Template, ink: Ink.Yellow }
        else if (isImage(f)) Look { sign: Sign.Picture, ink: Ink.Violet } else if (isModel(f)) Look { sign: Sign.Model, ink: Ink.Red }
        else if (isCode(f)) Look { sign: Sign.Code, ink: Ink.Good } else if (isSound(f)) Look { sign: Sign.Sound, ink: Ink.Violet } else Look { sign: Sign.File, ink: Ink.Steel };
}

private let TREE = 200.0;                   // la largeur des dossiers
private let WIDE = 108.0;                   // celle d'une vignette,
private let TALL = 130.0;                   // et sa hauteur
private let GAP = 10.0;

class Files {
    let pictures: Pictures;
    var picked: string = "";                // le fichier choisi
    private var wanted: string = "";        // ce que l'on cherche
    private var here: string = "";          // le dossier que l'on voit ; vide pour celui du projet
    private let closed: bool[string] = [];  // les dossiers repliés

    private let isHeard: (string) => bool;  // écoute-t-on ce son ?

    constructor(folder: string, isHeard: (string) => bool) { pictures = Pictures(folder); this.isHeard = isHeard; }

    // Montre ce fichier, et le choisit.
    method reveal(f: string) { picked = f; here = folderOf(f); wanted = ""; }

    // Le fichier que tient la souris ; null si elle n'en tire aucun.
    static method(string?) carried(ui: Ui) { return if (ui.isDragging() && ui.heldId().startsWith("file ")) ui.heldId().substring(5) else null; }

    // Ce que montre l'éditeur : ni ce qu'il écrit lui-même, ni un programme construit.
    static method(string[]) shown(ed: Editor) { return ed.files.filter(f => f != "components.gp" && f != "gallop.lock" && nameIn(f).contains(".")); }

    method draw(ed: Editor, a: Area) {
        let ui = ed.ui;
        let all = shown(ed);
        let folders = foldersOf(all);
        if (here != "" && !folders.contains(here)) { here = ""; }
        var b = area(a.x + 8, a.y, a.width - 14, a.height - 6);
        let hasTree = b.width > 620;
        if (hasTree) {
            tree(ed, b.atLeft(TREE), folders);
            ui.rect(area(b.x + TREE + 5, b.y, 1, b.height), Ink.Line.color());
            b = b.afterLeft(TREE + 14);
        }
        let top = b.atTop(ROW);
        let code = top.atRight(28);
        let scene = area(code.x - 32, top.y, 28, ROW);
        if (ui.tool(scene, Sign.Scene, "Nouvelle scène", false, true)) { ed.newScene(); }
        if (ui.tool(code, Sign.Code, "Nouveau script", false, true)) { ed.askNewPart(false); }
        let isWide = b.width > 420;
        let now = plain(ui.search("find file", top.atLeft(if (isWide) 230 else b.width - 68), wanted, "Chercher un fichier", s => { wanted = s; }).trim());
        if (isWide) { path(ui, ed.name, area(top.x + 242, top.y, scene.x - top.x - 250, ROW)); }

        // Ce que l'on cherche peut être dans n'importe quel dossier.
        let inside = if (now == "" && !hasTree) folders.filter(f => f != "" && folderOf(f) == here) else [];
        let list = all.filter(f => if (now == "") folderOf(f) == here else plain(nameIn(f)).contains(now));
        let columns = max(1, int((b.width - 10 + GAP) / (WIDE + GAP)));
        let count = inside.length + list.length;
        ui.scroll("files", b.belowTop(ROW + 12), ceil(double(count) / columns) * (TALL + GAP), (offset, v) => {
            for (let i in 0..<count) {
                let t = area(v.x + i % columns * (WIDE + GAP), v.y + i / columns * (TALL + GAP) - offset, WIDE, TALL);
                if (t.bottom() < v.y || t.y > v.bottom()) { continue; }
                if (i < inside.length) { folder(ui, inside[i], t); } else { file(ed, list[i - inside.length], t); }
            }
            if (ui.wasRightClicked(v)) { ed.askFiles(ui.x, ui.y); }
        });
        if (count == 0) { ui.centered(b.belowTop(ROW + 12), if (now == "") "Ce dossier est vide." else "Aucun fichier de ce nom.", NORMAL, Ink.Faint.color()); }
    }

    // --- Les dossiers ---

    // Tous ceux du projet, chacun avant ceux qu'il contient ; "" est celui du projet.
    private static method(string[]) foldersOf(files: string[]) {
        let all = [""];
        for (let f in files) {
            var d = folderOf(f);
            while (d != "" && !all.contains(d)) { all.push(d); d = folderOf(d); }
        }
        all.sort();
        return all;
    }

    private method tree(ed: Editor, a: Area, folders: string[]) {
        let ui = ed.ui;
        let rows = folders.filter(f => f == "" || !isHidden(f));
        ui.scroll("folders", a, rows.length * ROW, (offset, b) => {
            for (let i, f in rows) {
                let r = area(b.x, b.y + i * ROW - offset, b.width, ROW);
                let depth = if (f == "") 0 else f.split("/").length;
                let isHere = f == here;
                ui.put("folder ${f}", r);
                let ground = area(r.x, r.y, r.width, ROW - 1);
                if (isHere) { ui.box(ground, Ink.Chosen.color(), 6); } else if (ui.isOver(r) && !ui.isBusy()) { ui.box(ground, Ink.Raised.color(), 6); }
                let x = r.x + 6 + depth * 16;
                if (folders.any(o => o != "" && folderOf(o) == f && o != f)) {
                    if (ui.mark(area(x - 2, r.y + 4, 17, 17), if (closed[f] ?? false) Sign.Right else Sign.Down, 12, Ink.Pale.color())) { closed[f] = !(closed[f] ?? false); return; }
                }
                ui.sign(Sign.Folder, x + 18, r.y + 5, 16, (if (isHere) Ink.Blue else Ink.Steel).color());
                ui.label(area(x + 41, r.y, r.right() - x - 44, ROW - 1), if (f == "") ed.name else nameIn(f), NORMAL, Ink.Text.color());
                if (ui.wasClicked(r)) { here = f; wanted = ""; }
            }
        });
    }
    private method(bool) isHidden(f: string) {
        if (closed[""] ?? false) { return true; }
        var d = folderOf(f);
        while (d != "") { if (closed[d] ?? false) { return true; } d = folderOf(d); }
        return false;
    }

    // Où l'on est : « Île aux pièces > objets ». Un clic y remonte.
    private method path(ui: Ui, project: string, a: Area) {
        var x = a.x;
        let steps = [""];
        if (here != "") { for (let i, p in here.split("/")) { steps.push(if (i == 0) p else steps.last() + "/" + p); } }
        for (let i, s in steps) {
            let name = if (s == "") project else nameIn(s);
            let isLast = i == steps.length - 1;
            let b = area(x, a.y, min(ui.textWidth(name, NORMAL) + 8, a.right() - x), a.height);
            if (b.width < 20) { return; }
            ui.label(b, name, NORMAL, (if (isLast || ui.isOver(b)) Ink.Text else Ink.Pale).color());
            if (!isLast && ui.isOver(b)) { ui.show(Pointer.Hand); }
            if (ui.wasClicked(b)) { here = s; wanted = ""; }
            x = b.right();
            if (!isLast) { ui.sign(Sign.Right, x, a.y + 7, 12, Ink.Faint.color()); x += 18; }
        }
    }

    // --- Les vignettes ---

    private method(bool) tile(ui: Ui, id: string, name: string, a: Area, isPicked: bool) {
        ui.put(id, a);
        let isHot = ui.isOver(a) && !ui.isBusy();
        ui.box(a, (if (isPicked) Ink.Chosen else if (isHot) Ink.Raised else Ink.Field).color(), 8);
        if (isPicked) { ui.frame(a, Ink.Blue.color(), 8); }
        let words = area(a.x + 6, a.bottom() - 25, a.width - 12, 20);
        if (ui.textWidth(name, SMALL) > words.width) { ui.label(words, name, SMALL, Ink.Text.color()); } else { ui.centered(words, name, SMALL, Ink.Text.color()); }
        return isHot;
    }

    private method folder(ui: Ui, f: string, a: Area) {
        if (tile(ui, "file ${f}", nameIn(f), a, false)) { ui.show(Pointer.Hand); }
        ui.sign(Sign.Folder, area(a.x + 6, a.y + 6, 96, 96), 44, Ink.Steel.color());
        if (ui.wasClicked(a)) { here = f; }
    }

    private method file(ed: Editor, f: string, a: Area) {
        let ui = ed.ui;
        // Le nom d'un code garde sa fin, qui le distingue d'un modèle du même nom.
        tile(ui, "file ${f}", if (isTemplate(f) || isScene(f) || isImage(f) || isModel(f) || isSound(f)) baseOf(f) else nameIn(f), a, f == picked);
        face(ui, f, area(a.x + 6, a.y + 6, 96, 96));
        ui.explain(a, "${f}\n${if (isScene(f)) "Un double clic l'ouvre ; tire-la dans une autre pour l'y poser tout entière" else if (isTemplate(f)) "Un double clic l'ouvre ; tire-le dans la scène pour en poser un exemplaire"
            else if (isImage(f)) "Tire-la sur un objet pour la coller dessus" else if (isModel(f)) "Tire-le dans la scène pour l'y poser" else if (isSound(f)) "Un double clic l'écoute ; tire-le dans la scène pour l'y poser"
            else if (isCode(f)) "Un double clic l'ouvre ; tire-le sur un objet pour lui donner ses composants" else "Un double clic l'ouvre"}");
        if (ui.wasRightClicked(a)) { picked = f; ed.askFile(f, ui.x, ui.y); return; }
        if (ui.wasClicked(a)) { picked = f; }
        if (ui.wasDoubleClicked(a)) { ed.openFile(f); return; }
        ui.hold("file ${f}", a);
    }

    // Son image, ou son signe.
    private method face(ui: Ui, f: string, a: Area) {
        let image = pictures.of(f) ?? {
            let look = signFor(f);
            ui.box(a, Ink.Raised.color(), 5);
            ui.sign(if (isSound(f) && isHeard(f)) Sign.Stop else look.sign, a, a.width * 0.36, look.ink.color());
            return;
        };
        let k = min(a.width / image.width, a.height / image.height);
        if (isImage(f)) { ui.box(a, Ink.Raised.color(), 5); }
        ui.picture(image, area(a.x + (a.width - image.width * k) / 2, a.y + (a.height - image.height * k) / 2, image.width * k, image.height * k), Color.White);
    }

    // Le fichier que l'on tire suit la souris, par-dessus les panneaux ; lâché dans la scène, il s'y pose.
    method drag(ed: Editor) {
        let ui = ed.ui;
        let f = carried(ui) ?? return;
        let b = area(ui.x + 12, ui.y + 10, 52, 52);
        ui.shadow(b);
        face(ui, f, b);
        if (ui.wasDropped() && ed.codes.front == null && ed.stage.place.has(ui.x, ui.y)) { ed.dropFile(f, null); }
    }
}

// Sans accents ni majuscules, pour chercher : « Épée » devient « epee ».
method(string) plain(text: string) {
    var s = "";
    for (let c in text.toLower()) {
        s += match (c) {
            'à', 'â', 'ä' => "a"; 'é', 'è', 'ê', 'ë' => "e"; 'î', 'ï' => "i"; 'ô', 'ö' => "o"; 'ù', 'û', 'ü' => "u"; 'ç' => "c"; 'œ' => "oe"; 'æ' => "ae";
            else => "${c}";
        };
    }
    return s;
}

test "le nom d'un fichier, son dossier, et chercher sans accents" {
    check(baseOf("modeles/robot.v2.glb") == "robot.v2" && nameIn("a/b/c.gp") == "c.gp" && folderOf("a/b/c.gp") == "a/b" && folderOf("main.gp") == "");
    check(plain("Épée d'Œdipe") == "epee d'oedipe");
}
