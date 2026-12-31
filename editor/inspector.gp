// À droite de l'éditeur : tout ce qui se règle sur l'objet choisi, ou le ciel si aucun ne l'est.
//
// Un composant n'a rien à décrire de plus que ses champs : l'éditeur les lit dans son JSON, et leurs types et leurs commentaires dans les sources.
import editor.editor;
import editor.guide;
import editor.look;
import editor.panels;
import editor.stage;
import editor.things;
import platform.input;
import scene;

private method(string?) nameOf(name: string) {
    return match (name) {
        "place" => "Position"; "turn" => "Rotation"; "size" => "Taille"; "isActive" => "Actif"; "form" => "Forme"; "color" => "Couleur";
        "matter" => "Matière"; "rough" => "Rugueux"; "power" => "Force"; "hasGrid" => "Quadrillage"; "picture" => "Image"; "tiles" => "Répétée";
        "file" => "Fichier"; "motion" => "Mouvement"; "pace" => "Allure"; "middle" => "Décalé de"; "height" => "Hauteur"; "pitch" => "Tête levée";
        "angle" => "Vue, en degrés"; "body" => "Corps"; "speed" => "Vitesse"; "run" => "Course"; "jump" => "Saut"; "gravity" => "Pesanteur";
        "sensitivity" => "Souris"; "isReal" => "Vrai ciel"; "sunHeight" => "Hauteur du soleil"; "sunTurn" => "Côté du soleil";
        "hasShadows" => "Ombres"; "ambient" => "Clarté à l'ombre"; "fog" => "Brouillard"; "halo" => "Halo"; "exposure" => "Exposition";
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
private let WORDS = 112.0;                  // la largeur des noms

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
        let all = ed.chosen();
        let list = if (all.length == 0) a.aboveBottom(8) else a.aboveBottom(46);
        ui.scroll("inspector", list, tall, (offset, inside) => {
            let start = inside.y - offset;
            top = start;
            let b = area(inside.x + 14, 0, inside.width - 24, 0);
            if (all.length == 0) { sky(ed, b); } else { entity(ed, b, all.last(), all); }
            tall = top - start + 20;
        });
        if (all.length == 0) { return; }
        let plus = area(a.x + 8, a.bottom() - 38, a.width - 16, 30);
        if (ui.button(plus, Sign.Plus, "Ajouter un composant")) { ed.askPart(plus, k => ed.change("Ajouter un composant", "", () => { for (let o in all) { o.add(ed.newPart(k)); } })); }
    }

    private method(Area) row(a: Area) {
        let r = area(a.x, top, a.width, ROW);
        top += ROW + 6;
        return r;
    }

    private method gap(size: double) { top += size; }

    private method(Area) named(ui: Ui, a: Area, name: string, help: string) {
        let r = row(a);
        let left = r.atLeft(WORDS);
        ui.label(left.beforeRight(8), name, NORMAL, Ink.Pale.color());
        if (help != "") { ui.explain(left, help); }
        return r.afterLeft(WORDS);
    }

    // Le titre d'un bloc : une barre de sa couleur, son signe, et son nom. `end` : la place à laisser à droite.
    private method(Area) title(ui: Ui, a: Area, name: string, s: Sign, ink: Ink, text: Color) {
        let head = area(a.x - 8, top, a.width + 14, 29);
        top += 37;
        ui.put("part ${name}", head);
        ui.box(head, Ink.Raised.color(), 7);
        ui.box(area(head.x, head.y + 6, 3, 17), ink.color(), 1);
        ui.sign(s, head.x + 12, head.y + 6, 16, ink.color());
        ui.label(area(head.x + 36, head.y, head.width - 130, head.height), name, NORMAL, text, Face.Bold);
        return head;
    }

    // --- Le ciel ---

    private method sky(ed: Editor, a: Area) {
        title(ed.ui, a, "Ciel", Sign.Sky, Ink.Sky, Ink.Text.color());
        let data = parseJson(toJson(ed.world.sky));
        for (let name, value in data.fields()) {
            let info = ed.guide.kinds["Sky"]!.fields.find(f => f.name == name);
            field(ed, a, "sky " + name, info ?? FieldInfo { name: name, type: "", help: "" }, value, v => {
                data.fields()[name] = v;
                ed.change("Le ciel", "sky " + name, () => { ed.world.sky = fromJson<Sky>(data); });
            });
        }
        gap(6);
        ed.ui.label(row(a), "Choisis un objet pour le régler.", SMALL, Ink.Faint.color());
    }

    // --- Un objet ---

    private method entity(ed: Editor, a: Area, e: Entity, all: Entity[]) {
        let ui = ed.ui;
        let first = row(a);
        let look = lookOf(e);
        ui.sign(look.sign, first.x - 2, first.y + 3, 20, look.ink.color());
        ui.field("name", first.afterLeft(28), e.name, "Son nom", s => ed.change("Renommer", "", () => { e.name = s; }));
        if (all.length > 1) { ui.label(row(a), "${all.length} objets choisis : ce que tu écris vaut pour tous.", SMALL, Ink.Pale.color()); }
        gap(2);
        title(ui, a, "Place", Sign.Axes, Ink.Red, Ink.Text.color());
        for (let i, name in ["place", "turn", "size"]) {
            let r = named(ui, a, nameOf(name)!, ["Où est son milieu, en mètres, par rapport à celui qui le porte", "En degrés : penché vers nous, tourné comme une toupie, penché sur le côté",
                "Combien de fois plus grand"][i]);
            let v = if (i == 0) e.place else if (i == 1) e.turn else e.size;
            for (let axis in 0..2) {
                ui.number("${name} ${axis}", r.share(axis, 3, 4), axisColor(axis), v.at(axis), [0.02, 0.5, 0.01][i], x => {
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
    }

    private method part(ed: Editor, a: Area, e: Entity, rank: int, p: Component) {
        let ui = ed.ui;
        let kind = ed.world.kindOf(p);
        let info = ed.guide.kinds[kind];
        gap(6);
        let isFolded = folded[kind] ?? false;
        let head = title(ui, a, titleOf(kind), signOf(kind), inkOf(kind), if (info == null) Ink.Bad.color() else if (p.isActive) Ink.Text.color() else Ink.Faint.color());
        ui.explain(head.beforeRight(120), if (let i = info) i.help else "Le jeu n'a plus cette classe : ses réglages sont gardés tels quels");
        let dots = area(head.right() - 27, head.y + 4, 21, 21);
        if (let i = info) {
            if (!i.isOurs) {
                // Le code d'un composant du jeu est à un clic.
                let wide = ui.textWidth(i.file, SMALL, Face.Code);
                let link = area(dots.x - wide - 28, head.y + 4, wide + 24, 21);
                if (ui.isOver(link) && !ui.isBusy()) { ui.box(link, Ink.Hover.color(), 5); ui.show(Pointer.Hand); }
                ui.sign(Sign.Code, link.x + 3, link.y + 3, 15, Ink.Blue.color());
                ui.label(link.afterLeft(21), i.file, SMALL, Ink.Blue.color(), Face.Code);
                if (ui.wasClicked(link)) { ed.edit(ed.folder + i.file, i.line); return; }
            }
        }
        let change = (what: string, field: string, value: Json) => {
            let data = ed.world.dataOf(p);
            data.fields()[field] = value;
            ed.change(what, "${e.id} ${rank} ${field}", () => { e.replace(rank, ed.world.read(kind, data)); });
        };
        ui.put("more ${titleOf(kind)}", dots);
        if (ui.mark(dots, Sign.Dots, 15, Ink.Pale.color())) {
            ui.menu(dots.right() - 170, dots.bottom() + 4, 170, [if (p.isActive) "Désactiver" else "Activer", if (isFolded) "Déplier" else "Replier", "", "Retirer"], -1, i => {
                match (i) {
                    0 => change("Activer", "isActive", Json.Bool(!p.isActive));
                    1 => { folded[kind] = !isFolded; }
                    else => ed.change("Retirer un composant", "", () => e.replace(rank, null));
                }
            });
            return;
        }
        if (ui.wasClicked(head)) { folded[kind] = !isFolded; }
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
            // Ce que dit le jeu de ses propres champs se lit dessous ; ce que dit le moteur des siens, en s'y attardant.
            let help = (ed.guide.field(kind, name)?.help ?? "").trim();
            if (help != "" && info != null && !info!.isOurs && ed.guide.kinds[ed.guide.ownerOf(kind, name) ?? kind]?.isOurs == false) {
                ui.label(area(a.x + WORDS + 1, top - 6, a.width - WORDS, 18), "${help[0].toUpper()}${help.substring(1)}", SMALL, Ink.Faint.color());
                gap(14);
            }
        }
    }

    // --- Un champ, selon son type ---

    private method field(ed: Editor, a: Area, id: string, info: FieldInfo, value: Json, change: (Json) => void) {
        let ui = ed.ui;
        let r = named(ui, a, nameOf(info.name) ?? spaced(info.name), info.help);
        ui.put(id, r);
        if (let cases = ed.guide.enums[info.type]) {
            let now = value.text() ?? "";
            ui.choice(r, cases.map(c => valueName(c) ?? spaced(c)), cases.indexOf(now) ?? -1, i => change(Json.Text(cases[i])));
            return;
        }
        if (info.type == "Color") { ui.tint(r, colorOf(value), c => change(parseJson(toJson(c)))); return; }
        match (value) {
            Bool(b) => { let now = ui.check(r, b); if (now != b) { change(Json.Bool(now)); } }
            Int(n) => number(ui, id, r, info, n, change);
            Double(x) => number(ui, id, r, info, x, change);
            Text(s) => {
                let isFile = info.name is "file" or "picture";
                ui.field(id, if (isFile) r.beforeRight(30) else r, s, "", t => change(Json.Text(t)));
                if (isFile && ui.mark(r.atRight(26), Sign.Folder, 16, Ink.Steel.color())) { ed.askFile(r, info.name == "picture", path => change(Json.Text(path))); }
            }
            Object(o) => {
                if (o.length == 3 && o["x"] != null && o["y"] != null && o["z"] != null) {
                    for (let i, axis in ["x", "y", "z"]) {
                        ui.number(id + axis, r.share(i, 3, 4), axisColor(i), o[axis]!.toDouble() ?? 0, 0.02, x => { o[axis] = Json.Double(x); change(value); });
                    }
                } else { raw(ui, id, r, value, change); }
            }
            else => raw(ui, id, r, value, change);
        }
    }

    private static method number(ui: Ui, id: string, r: Area, info: FieldInfo, x: double, change: (Json) => void) {
        let isWhole = info.type == "int";
        let step = if (isWhole) 0.1 else if (abs(x) >= 20) 0.5 else if (abs(x) >= 2) 0.05 else 0.01;
        ui.number(id, r, null, x, step, v => change(if (isWhole) Json.Int(round(v)) else Json.Double(v)));
    }

    // Ce que l'éditeur ne sait pas mieux montrer s'écrit en JSON.
    private static method raw(ui: Ui, id: string, r: Area, value: Json, change: (Json) => void) {
        ui.field(id, r, string(value), "", s => { try { change(parseJson(s)); } catch (e: JsonError) { change(value); } });
    }

    private static method(Color) colorOf(value: Json) { try { return fromJson<Color>(value); } catch (e: JsonError) { return Color.White; } }
}
