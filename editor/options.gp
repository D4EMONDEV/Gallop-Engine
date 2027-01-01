// La fenêtre « Réglages du projet » : le nom du jeu, sa première scène, sa fenêtre, ses images... Elle se lit dans settings.gp, avec les commentaires qui y
// sont écrits : un réglage ajouté là-bas paraît ici tout seul. Tout est gardé à mesure dans projet.blocks.
import editor.editor;
import editor.files;
import editor.guide;
import editor.inspector;
import editor.look;
import editor.panels;
import saves;
import scene;
import settings;

private let LINE = 42.0;
private let HEAD = 40.0;
private let NAMES = 170.0;                  // la largeur des noms,
private let ROOM = 250.0;                   // et de ce qui se règle

// `part` : le champ de ProjectSettings qui le contient ; vide, aucun.
private struct Line { part: string; info: FieldInfo? = null; }

class SettingsBox {
    private let data: Json;
    private let usual: Json = parseJson(toJson(ProjectSettings { }));
    private let lines: Line[] = [];
    private let hasTried: bool;             // l'écran d'options du jeu a déjà servi, dans l'éditeur

    constructor(ed: Editor) {
        data = parseJson(toJson(ed.options));
        hasTried = (listFolder(ed.folder + TRIALS + PLAYER) ?? []).length > 0;
        let kinds = ed.guide.kinds;
        let all = kinds["ProjectSettings"]!.fields;
        lines.push(Line { part: "" });
        for (let f in all) { if (kinds[f.type] == null) { lines.push(Line { part: "", info: f }); } }
        for (let f in all) {
            let k = kinds[f.type] ?? continue;
            lines.push(Line { part: f.name });
            for (let g in k.fields) { lines.push(Line { part: f.name, info: g }); }
        }
    }

    method draw(ed: Editor, a: Area) {
        let ui = ed.ui;
        let wasTyping = ui.isTyping();
        let b = a.inner(20);
        ui.label(b.atTop(24), "Réglages du projet", NORMAL, Ink.Text.color(), Face.Bold);
        ui.label(area(b.x, b.y + 24, b.width, 20), "Le jeu commence avec eux, et peut les changer en jouant : world().graphics.maxFps = 60.", SMALL, Ink.Pale.color());
        let tallOf = (l: Line) => if (l.info == null) HEAD else LINE;
        ui.scroll("settings", area(b.x, b.y + 52, b.width, b.height - 52 - 44), lines.map(l => tallOf(l)).sum(), (offset, v) => {
            var top = v.y - offset;
            for (let l in lines) {
                let r = area(v.x, top, v.width - 8, tallOf(l));
                top += r.height;
                if (r.bottom() < v.y || r.y > v.bottom()) { continue; }
                if (let f = l.info) { row(ed, r, l.part, f); } else { ui.label(area(r.x, r.y + 12, r.width, 24), headOf(l.part), NORMAL, Ink.Blue.color(), Face.Bold); }
            }
        });
        let end = area(b.x, b.bottom() - 30, b.width, 30);
        if (ed.isRunning()) { ui.label(end.beforeRight(110), "Le jeu qui tourne les prendra quand tu le relanceras.", SMALL, Ink.Pale.color()); }
        else if (hasTried) { ui.label(end.beforeRight(110), "En jouant, tu as choisi des options : elles passent avant, jusqu'à « Projet, Effacer les parties d'essai ».", SMALL, Ink.Yellow.color()); }
        if (ui.button(end.atRight(100), "Fermer", true, true) || !wasTyping && !ui.isBusy() && ui.input.wasPressed(Key.Escape)) { ui.close(); }
    }

    private method row(ed: Editor, a: Area, part: string, f: FieldInfo) {
        let ui = ed.ui;
        let r = area(a.x, a.y, a.width, a.height - 5);
        ui.label(r.afterLeft(12).atLeft(NAMES - 40), nameOf(part, f.name) ?? spaced(f.name), NORMAL, Ink.Text.color());
        let fields = fieldsOf(data, part);
        let value = fields[f.name]!;
        let first = fieldsOf(usual, part)[f.name]!;
        if (part != "" && value != first) {
            let undo = area(r.x + NAMES - 26, r.y + (r.height - 18) / 2, 18, 18);
            ui.put("back ${f.name}", undo);
            ui.explain(undo, "Remettre comme au début");
            if (ui.mark(undo, Sign.Undo, 12, Ink.Blue.color())) { keep(ed, part, f.name, first); return; }
        }
        setter(ed, area(r.x + NAMES, r.y + 5, ROOM, r.height - 10), part, f, value);
        let words = r.afterLeft(NAMES + ROOM + 16).beforeRight(8);
        let help = if (f.help == "") "" else "${f.help[0].toUpper()}${f.help.substring(1)}";
        let text = ui.wrap(help, SMALL, Face.Plain, words.width);
        let count = min(text.length, 2);
        for (let i in 0..<count) { ui.label(area(words.x, r.y + r.height / 2 - count * 8 + i * 16, words.width, 16), if (i == 1) text.slice(1, text.length).join(" ") else text[i], SMALL, Ink.Pale.color()); }
    }

    private method setter(ed: Editor, r: Area, part: string, f: FieldInfo, value: Json) {
        let ui = ed.ui;
        let id = "${part} ${f.name}".trim();
        ui.put(id, r);
        let change = (v: Json) => keep(ed, part, f.name, v);
        if (let cases = ed.guide.enums[f.type]) {
            ui.choice(r, cases.map(c => valueName(c, f.type) ?? spaced(c)), cases.indexOf(value.text() ?? "") ?? -1, i => change(Json.Text(cases[i])));
            return;
        }
        match (value) {
            Bool(b) => { let now = ui.check(r, b); if (now != b) { change(Json.Bool(now)); } }
            Text(s) => {
                let sort = if (f.name == "scene") Sort.Scene else if (f.name == "icon") Sort.Picture else null;
                ui.field(id, if (sort == null) r else r.beforeRight(30), s, if (sort == null) "" else "Aucune", t => change(Json.Text(t.trim())));
                if (sort == null) { return; }
                ui.put("choose ${id}", r.atRight(26));
                if (ui.mark(r.atRight(26), Sign.Folder, 16, Ink.Steel.color())) { ed.chooseFile(r, sort, path => change(Json.Text(path))); }
            }
            else => {
                let x = value.toDouble() ?? 0;
                let isWhole = f.type == "int";
                let set = (v: double) => change(if (isWhole) Json.Int(round(v)) else Json.Double(v));
                if (let s = f.span()) { ui.slider(id, r, x, s[0], s[1], isWhole, "", set); } else { ui.number(id, r.atLeft(90), null, x, if (isWhole) 1 else 0.05, set); }
            }
        }
    }

    private static method(Json[string]) fieldsOf(data: Json, part: string) { return if (part == "") data.fields() else data[part].fields(); }

    private method keep(ed: Editor, part: string, name: string, value: Json) {
        fieldsOf(data, part)[name] = value;
        ed.keepOptions(fromJson<ProjectSettings>(data));
    }
}

private method(string) headOf(part: string) {
    return match (part) { "" => "Le jeu"; "window" => "Sa fenêtre"; "graphics" => "L'image"; "physics" => "La physique"; "audio" => "Le son"; else => spaced(part); };
}
private method(string?) nameOf(part: string, name: string) {
    return match (name) {
        "name" => "Nom"; "version" => "Version"; "icon" => "Icône"; "scene" => "Première scène"; "saves" => "Dossier des parties";
        "width" => "Largeur"; "height" => "Hauteur"; "isFullscreen" => "Plein écran"; "isResizable" => "Taille libre";
        "antialiasing" => "Lissage des bords"; "shadows" => "Ombres"; "hasHalo" => "Halo"; "renderScale" => "Finesse"; "hasVsync" => "Attend l'écran"; "maxFps" => "Images max";
        "gravity" => "Pesanteur"; "ticksPerSecond" => "Pas par seconde"; "volume" => "Volume";
        else => null;
    };
}
private method(string?) valueName(name: string, type: string) {
    return match (name) {
        "None" => if (type == "ShadowQuality") "Aucune" else "Aucun"; "FXAA" => "FXAA"; "MSAA2" => "MSAA 2x"; "MSAA4" => "MSAA 4x"; "MSAA8" => "MSAA 8x";
        "Low" => "Simples"; "Medium" => "Moyennes"; "High" => "Fines";
        else => null;
    };
}
