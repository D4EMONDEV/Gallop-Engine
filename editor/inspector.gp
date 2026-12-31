// À droite de l'éditeur : tout ce qui se règle sur l'objet choisi, ou le ciel si aucun ne l'est.
//
// Un composant n'a rien à décrire de plus que ses champs : l'éditeur les lit dans son JSON, et leurs types et leurs commentaires dans les sources.
import editor.editor;
import editor.guide;
import editor.panels;
import editor.stage;
import scene;

private method(string?) nameOf(name: string) {
    return match (name) {
        "place" => "Place"; "turn" => "Tourné"; "size" => "Taille"; "isActive" => "Actif"; "form" => "Forme"; "color" => "Couleur";
        "matter" => "Matière"; "rough" => "Rugueux"; "power" => "Force"; "hasGrid" => "Quadrillage"; "picture" => "Image"; "tiles" => "Répétée";
        "file" => "Fichier"; "motion" => "Mouvement"; "pace" => "Allure"; "middle" => "Décalé de"; "height" => "Hauteur"; "pitch" => "Tête levée";
        "angle" => "Vue, en degrés"; "body" => "Corps"; "speed" => "Vitesse"; "run" => "Course"; "jump" => "Saut"; "gravity" => "Pesanteur";
        "sensitivity" => "Souris"; "isReal" => "Vrai ciel"; "sunHeight" => "Hauteur du soleil"; "sunTurn" => "Côté du soleil";
        "hasShadows" => "Ombres"; "ambient" => "Lumière à l'ombre"; "fog" => "Brouillard"; "halo" => "Halo"; "exposure" => "Exposition";
        "beam" => "Faisceau"; "reach" => "Portée";
        else => null;
    };
}
private method(string?) kindName(name: string) {
    return match (name) {
        "Shape" => "Forme"; "Figure" => "Modèle"; "Lamp" => "Lampe"; "Solid" => "Solide"; "Eye" => "Œil"; "Walker" => "Marcheur";
        else => null;
    };
}
private method(string?) valueName(name: string) {
    return match (name) {
        "Box" => "Cube"; "Ball" => "Boule"; "Tube" => "Cylindre"; "Cone" => "Cône"; "Plane" => "Sol plat"; "Plain" => "Ordinaire";
        "Polished" => "Polie"; "Metal" => "Métal"; "Glass" => "Verre"; "Light" => "Lumière";
        else => null;
    };
}
private let WORDS = 108.0;                  // la largeur des noms

// Les mots de l'éditeur pour ce que le moteur contient. Ce qu'écrit un jeu garde les siens.

// Le nom d'une classe de composants, tel qu'on le montre.
method(string) titleOf(kind: string) { return kindName(kind) ?? spaced(kind); }

// « jumpHeight » devient « Jump height ».
private method(string) spaced(name: string) {
    var text = "";
    for (let i, c in name) { text += if (i == 0) "${c.toUpper()}" else if (c >= 'A' && c <= 'Z') " ${c.toLower()}" else "${c}"; }
    return text;
}

class Inspector {
    private let folded: bool[string] = [];
    private var tall: double = 0;
    private var top: double = 0;            // où dessiner la prochaine ligne

    method draw(ed: Editor, a: Area) {
        let ui = ed.ui;
        ui.rect(a, Ink.Panel.color());
        let all = ed.chosen();
        ui.label(a.atTop(34).inner(12), if (all.length == 0) "Le ciel" else if (all.length == 1) "Objet" else "${all.length} objets", NORMAL, Ink.Pale.color());
        ui.scroll("inspector", a.belowTop(34), tall, (offset, inside) => {
            let start = inside.y - offset;
            top = start;
            let b = area(inside.x + 12, 0, inside.width - 20, 0);
            if (all.length == 0) { sky(ed, b); } else { entity(ed, b, all.last(), all); }
            tall = top - start + 20;
        });
    }

    private method(Area) row(a: Area) {
        let r = area(a.x, top, a.width, ROW);
        top += ROW + 5;
        return r;
    }

    private method gap(size: double) { top += size; }

    private method(Area) named(ui: Ui, a: Area, name: string, help: string) {
        let r = row(a);
        let left = r.atLeft(WORDS);
        ui.label(left.beforeRight(6), name, SMALL, Ink.Pale.color());
        if (help != "") { ui.explain(left, help); }
        return r.afterLeft(WORDS);
    }

    // --- Le ciel ---

    private method sky(ed: Editor, a: Area) {
        let data = parseJson(toJson(ed.world.sky));
        for (let name, value in data.fields()) {
            let info = ed.guide.kinds["Sky"]!.fields.find(f => f.name == name);
            field(ed, a, "sky " + name, info ?? FieldInfo { name: name, type: "", help: "" }, value, v => {
                data.fields()[name] = v;
                ed.change("Le ciel", "sky " + name, () => { ed.world.sky = fromJson<Sky>(data); });
            });
        }
        gap(10);
        let note = row(a);
        ui(ed).label(note, "Choisis un objet pour le régler.", SMALL, Ink.Faint.color());
    }

    private static method(Ui) ui(ed: Editor) { return ed.ui; }

    // --- Un objet ---

    private method entity(ed: Editor, a: Area, e: Entity, all: Entity[]) {
        let ui = ed.ui;
        ui.field("name", row(a), e.name, "Son nom", s => ed.change("Renommer", "", () => { e.name = s; }));
        gap(4);
        for (let i, name in ["place", "turn", "size"]) {
            let r = named(ui, a, nameOf(name)!, ["Où est son milieu, en mètres, par rapport à celui qui le porte", "En degrés : penché vers nous, tourné comme une toupie, penché sur le côté",
                "Combien de fois plus grand"][i]);
            let v = if (i == 0) e.place else if (i == 1) e.turn else e.size;
            for (let axis in 0..2) {
                ui.number("${name} ${axis}", r.share(axis, 3, 4), ["x", "y", "z"][axis], axisColor(axis), v.at(axis), [0.02, 0.5, 0.01][i], x => {
                    // Ce que l'on écrit vaut pour tous les objets choisis.
                    ed.change(["Déplacer", "Tourner", "Agrandir"][i], "${name} ${axis}", () => {
                        for (let o in all) {
                            if (i == 0) { o.place.set(axis, x); } else if (i == 1) { o.turn.set(axis, x); } else { o.size.set(axis, x); }
                        }
                    });
                });
            }
        }
        for (let rank, p in e.all().copy()) { part(ed, a, e, rank, p); }
        gap(12);
        let r = row(a);
        if (ui.button(r, "+ Ajouter un composant")) { ed.askPart(r, k => ed.change("Ajouter un composant", "", () => { for (let o in all) { o.add(ed.newPart(k)); } })); }
    }

    private method part(ed: Editor, a: Area, e: Entity, rank: int, p: Component) {
        let ui = ed.ui;
        let kind = ed.world.kindOf(p);
        let info = ed.guide.kinds[kind];
        gap(10);
        let head = area(a.x - 6, top, a.width + 10, ROW + 2);
        top += ROW + 8;
        ui.box(head, Ink.Raised.color(), 5);
        let isFolded = folded[kind] ?? false;
        let name = area(head.x + 4, head.y, head.width - 60, head.height);
        ui.label(name.atLeft(16), if (isFolded) "▸" else "▾", SMALL, Ink.Pale.color());
        ui.label(name.afterLeft(16), titleOf(kind), NORMAL, if (info == null) Ink.Bad.color() else if (p.isActive) Ink.Text.color() else Ink.Faint.color());
        if (let i = info) { ui.explain(name, i.help); }
        if (info == null) { ui.explain(name, "Le jeu n'a plus cette classe : ses réglages sont gardés tels quels"); }
        if (ui.wasClicked(name)) { folded[kind] = !isFolded; }
        let change = (what: string, field: string, value: Json) => {
            let data = ed.world.dataOf(p);
            data.fields()[field] = value;
            ed.change(what, "${e.id} ${rank} ${field}", () => { e.replace(rank, ed.world.read(kind, data)); });
        };
        let isOn = ui.check(area(head.right() - 50, head.y, 16, head.height), p.isActive);
        if (isOn != p.isActive) { change("Activer", "isActive", Json.Bool(isOn)); }
        if (ui.mark(area(head.right() - 26, head.y + 3, 20, 20), "✕", Ink.Pale.color())) { ed.change("Retirer un composant", "", () => e.replace(rank, null)); return; }
        if (isFolded) { return; }
        if (kind is "Figure" && ed.stage.view.files.model(e.get<Figure>()!.file) != null) {
            let motions = ed.stage.view.files.model(e.get<Figure>()!.file)!.animations();
            if (motions.length > 0) {
                let r = named(ui, a, "Ses mouvements", "");
                ui.choice(r, motions, motions.indexOf(e.get<Figure>()!.motion) ?? -1, i => change("Mouvement", "motion", Json.Text(motions[i])));
            }
        }
        for (let name, value in ed.world.dataOf(p).fields()) {
            if (name == "isActive") { continue; }
            field(ed, a, "${rank} ${name}", ed.guide.field(kind, name) ?? FieldInfo { name: name, type: "", help: "" }, value, v => change("Régler", name, v));
        }
    }

    // --- Un champ, selon son type ---

    private method field(ed: Editor, a: Area, id: string, info: FieldInfo, value: Json, change: (Json) => void) {
        let ui = ed.ui;
        let r = named(ui, a, nameOf(info.name) ?? spaced(info.name), info.help);
        if (let cases = ed.guide.enums[info.type]) {
            let now = value.text() ?? "";
            ui.choice(r, cases.map(c => valueName(c) ?? spaced(c)), cases.indexOf(now) ?? -1, i => change(Json.Text(cases[i])));
            return;
        }
        if (info.type == "Color") { ui.tint(area(r.x, r.y + 2, 60, r.height - 4), colorOf(value), c => change(parseJson(toJson(c)))); return; }
        match (value) {
            Bool(b) => { let now = ui.check(r, b); if (now != b) { change(Json.Bool(now)); } }
            Int(n) => number(ui, id, r, info, n, change);
            Double(x) => number(ui, id, r, info, x, change);
            Text(s) => {
                let isFile = info.name is "file" or "picture";
                ui.field(id, if (isFile) r.beforeRight(28) else r, s, "", t => change(Json.Text(t)));
                if (isFile && ui.button(r.atRight(24), "…")) { ed.askFile(r, info.name == "picture", path => change(Json.Text(path))); }
            }
            Object(o) => {
                if (o.length == 3 && o["x"] != null && o["y"] != null && o["z"] != null) {
                    for (let i, axis in ["x", "y", "z"]) {
                        ui.number(id + axis, r.share(i, 3, 4), axis, axisColor(i), o[axis]!.toDouble() ?? 0, 0.02, x => { o[axis] = Json.Double(x); change(value); });
                    }
                } else { raw(ui, id, r, value, change); }
            }
            else => raw(ui, id, r, value, change);
        }
    }

    private static method number(ui: Ui, id: string, r: Area, info: FieldInfo, x: double, change: (Json) => void) {
        let isWhole = info.type == "int";
        let step = if (isWhole) 0.1 else if (abs(x) >= 20) 0.5 else if (abs(x) >= 2) 0.05 else 0.01;
        ui.number(id, r, x, step, v => change(if (isWhole) Json.Int(round(v)) else Json.Double(v)));
    }

    // Ce que l'éditeur ne sait pas mieux montrer s'écrit en JSON.
    private static method raw(ui: Ui, id: string, r: Area, value: Json, change: (Json) => void) {
        ui.field(id, r, string(value), "", s => { try { change(parseJson(s)); } catch (e: JsonError) { change(value); } });
    }

    private static method(Color) colorOf(value: Json) { try { return fromJson<Color>(value); } catch (e: JsonError) { return Color.White; } }
}
