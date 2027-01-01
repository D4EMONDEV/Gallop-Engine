// À droite de l'éditeur : tout ce qui se règle sur l'objet choisi, ou le ciel si aucun ne l'est.
//
// Un composant n'a rien à décrire de plus que ses champs : l'éditeur les lit dans son JSON, et leurs types et leurs commentaires dans les sources.
import editor.docks;
import editor.editor;
import editor.files;
import editor.guide;
import editor.look;
import editor.panels;
import editor.stage;
import editor.things;
import platform.input;
import scene;
import template;

// Un réglage que l'on peut chercher : son nom, celui de son composant, et comment le montrer.
struct Setting { name: string; title: string; sign: Sign; ink: Ink; go: () => void; }

// Ceux du ciel et du soleil, et ceux de l'objet choisi.
method(Setting[]) settingsOf(ed: Editor) {
    let all: Setting[] = [];
    if (ed.chosen().length > 0) {
        for (let p in ed.chosen().last().all()) {
            let kind = ed.world.kindOf(p);
            for (let f in ed.guide.fieldsOf(kind)) {
                if (f.name != "isActive") { all.push(Setting { name: nameOf(f.name, f.owner) ?? spaced(f.name), title: titleOf(kind), sign: signOf(kind), ink: inkOf(kind), go: () => ed.reveal(kind) }); }
            }
        }
    }
    for (let f in ed.guide.kinds["Sky"]!.fields) {
        let isSun = SUN.contains(f.name);
        all.push(Setting { name: nameOf(f.name, f.owner) ?? spaced(f.name), title: if (isSun) "Soleil" else "Ciel", sign: if (isSun) Sign.Sun else Sign.Sky, ink: if (isSun) Ink.Yellow else Ink.Sky,
            go: () => { ed.docks.show(Panel.Settings); if (isSun) { ed.chooseSun(); } else { ed.choose(null, false); } } });
    }
    return all;
}

// `owner` : la classe où ce champ est écrit.
private method(string?) nameOf(name: string, owner: string) {
    return match (name) {
        "position" => "Position"; "rotation" => "Rotation"; "scale", "size" => "Taille"; "isActive" => "Actif"; "form" => "Forme"; "color" => "Couleur";
        "material" => "Matière"; "roughness" => "Rugueux"; "emission", "intensity" => "Force"; "hasGrid" => "Quadrillage"; "texture" => "Image"; "tiling" => "Répétée";
        "file" => "Fichier"; "animation" => "Mouvement"; "center" => "Décalé de"; "height" => "Hauteur"; "pitch" => if (owner == "AudioSource") "Ton" else "Tête levée";
        "fieldOfView" => "Vue, en degrés"; "body" => "Corps"; "speed" => "Vitesse"; "run" => "Course"; "jump" => "Saut"; "gravity", "gravityScale" => "Pesanteur";
        "sensitivity" => "Souris"; "isReal" => "Vrai ciel"; "sunHeight" => "Hauteur du soleil"; "sunTurn" => "Côté du soleil";
        "hasShadows" => "Ombres"; "ambient" => "Clarté à l'ombre"; "fog" => "Brouillard"; "halo" => "Halo"; "exposure" => "Exposition";
        "spotAngle" => "Faisceau"; "range" => "Portée"; "shape" => "Contour"; "friction" => "Accroche"; "bounce" => "Rebond"; "mass" => "Poids";
        "drag" => "Frein de l'air"; "freezeRotation" => "Ne tourne pas"; "velocity" => "Vitesse"; "angularVelocity" => "Tourne à";
        "volume" => "Volume"; "isLooping" => "En boucle"; "isOn" => "Allumé";
        else => null;
    };
}
private method(string?) kindName(name: string) {
    return match (name) {
        "Shape" => "Forme"; "Model" => "Fichier 3D"; "Light" => "Lumière"; "Collider" => "Collision"; "Camera" => "Caméra"; "CharacterController" => "Personnage";
        "RigidBody" => "Corps rigide"; "Trigger" => "Zone"; "AudioSource" => "Son";
        else => null;
    };
}
private method(string?) valueName(name: string) {
    return match (name) {
        "Box" => "Cube"; "Sphere" => "Boule"; "Cylinder" => "Cylindre"; "Cone" => "Cône"; "Plane" => "Sol plat"; "Plain" => "Ordinaire";
        "Polished" => "Polie"; "Metal" => "Métal"; "Glass" => "Verre"; "Light" => "Lumière"; "Same" => "Comme l'objet"; "Capsule" => "Gélule";
        else => null;
    };
}
private let WORDS = 112.0;                  // la largeur des noms
private let SUN = ["sunHeight", "sunTurn", "hasShadows"];          // du ciel, ce qui est au soleil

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
    private var start: double = 0;          // où est la première ligne,
    private var top: double = 0;            // et où dessiner la prochaine
    var isSun: bool = false;                // quand rien n'est choisi : le soleil, et non le ciel
    private var wanted: string? = null;     // le composant à montrer,
    private var shownAt: double? = null;    // à quelle hauteur il est,
    private var lit: string = "";           // et celui que l'on vient de montrer, qui s'éclaire un instant
    private var litAt: double = -10;

    // Montre ce composant de l'objet choisi, dès la prochaine image.
    method reveal(kind: string) { wanted = kind; folded[kind] = false; }

    method draw(ed: Editor, a: Area) {
        let ui = ed.ui;
        let all = ed.chosen();
        let list = if (all.length == 0) a.aboveBottom(8) else a.aboveBottom(46);
        ui.scroll("inspector", list, tall, (offset, inside) => {
            start = inside.y - offset;
            top = start;
            let b = area(inside.x + 14, 0, inside.width - 24, 0);
            if (all.length == 0) { sky(ed, b); } else { entity(ed, b, all.last(), all); }
            tall = top - start + 20;
        });
        if (let at = shownAt) { ui.reveal("inspector", at, 160, list.height); shownAt = null; }
        if (all.length == 0) { return; }
        let plus = area(a.x + 8, a.bottom() - 38, a.width - 16, 30);
        if (ui.button(plus, Sign.Plus, "Ajouter un composant")) { ed.askPart(plus, k => ed.addPart(k)); }
    }

    private method(Area) row(a: Area) {
        let r = area(a.x, top, a.width, ROW);
        top += ROW + 6;
        return r;
    }

    private method gap(size: double) { top += size; }

    // Une ligne : un nom, et la place de ce qui se règle. `back`, pour un exemplaire réglé à part, revient à la valeur de son modèle.
    private method(Area) named(ui: Ui, a: Area, name: string, help: string, back: (() => void)?) {
        let r = row(a);
        let left = r.atLeft(WORDS);
        ui.label(left.beforeRight(if (back == null) 8 else 28), name, NORMAL, (if (back == null) Ink.Pale else Ink.Text).color());
        if (help != "") { ui.explain(left.beforeRight(28), help); }
        if (let act = back) {
            let undo = area(left.right() - 26, r.y + 4, 18, 18);
            ui.put("back ${name}", undo);
            ui.explain(undo, "Différent du modèle : un clic y revient");
            if (ui.mark(undo, Sign.Undo, 12, Ink.Blue.color())) { act(); }
        }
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
        title(ed.ui, a, if (isSun) "Soleil" else "Ciel", if (isSun) Sign.Sun else Sign.Sky, if (isSun) Ink.Yellow else Ink.Sky, Ink.Text.color());
        let data = parseJson(toJson(ed.world.sky));
        for (let name, value in data.fields()) {
            if (SUN.contains(name) != isSun) { continue; }
            let info = ed.guide.kinds["Sky"]!.fields.find(f => f.name == name);
            field(ed, a, "sky " + name, info ?? FieldInfo { name: name, type: "", help: "" }, value, null, v => {
                data.fields()[name] = v;
                ed.change(if (isSun) "Le soleil" else "Le ciel", "sky " + name, () => { ed.world.sky = fromJson<Sky>(data); });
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
        model(ed, a, e);
        gap(2);
        title(ui, a, "Place", Sign.Axes, Ink.Red, Ink.Text.color());
        let o = if (e.lost == null) ed.world.originalOf(e) else null;
        for (let i, name in ["position", "rotation", "scale"]) {
            // La place d'un exemplaire est toujours à lui ; sa taille, et tout de ses pièces, vient du modèle.
            let isOwn = o != null && (i == 2 && e.scale != o.scale || e.isPiece() && (i == 0 && e.position != o.position || i == 1 && e.rotation != o.rotation));
            let r = named(ui, a, nameOf(name, "")!, ["Où est son milieu, en mètres, par rapport à celui qui le porte", "En degrés : penché vers nous, tourné comme une toupie, penché sur le côté",
                "Combien de fois plus grand"][i], if (isOwn) (() => back(ed, () => { if (i == 0) { e.position = o!.position; } else if (i == 1) { e.rotation = o!.rotation; } else { e.scale = o!.scale; } })) else null);
            let v = if (i == 0) e.position else if (i == 1) e.rotation else e.scale;
            for (let axis in 0..2) {
                ui.number("${name} ${axis}", r.share(axis, 3, 4), axisColor(axis), v.at(axis), [0.02, 0.5, 0.01][i], x => {
                    // Ce que l'on écrit vaut pour tous les objets choisis.
                    ed.change(["Déplacer", "Tourner", "Agrandir"][i], "${name} ${axis}", () => {
                        for (let o in all) {
                            if (i == 0) { o.position.set(axis, x); } else if (i == 1) { o.rotation.set(axis, x); } else { o.scale.set(axis, x); }
                        }
                    });
                });
            }
        }
        let like = if (o == null) [] else ed.world.originalParts(e);
        for (let rank, p in e.all().copy()) { part(ed, a, e, rank, p, if (rank < like.length) like[rank] else null); }
    }

    private static method back(ed: Editor, action: () => void) { ed.change("Revenir au modèle", "", action); }

    // Le modèle dont vient cet objet.
    private method model(ed: Editor, a: Area, e: Entity) {
        let ui = ed.ui;
        let file = e.head()?.template ?? e.template;
        if (file == "") { return; }
        let r = area(a.x, top - 3, a.width, 20);
        top += 22;
        if (e.lost != null) {
            ui.label(r, "Son modèle, ${file}, manque.", SMALL, Ink.Bad.color());
            ui.label(row(a), "Ce qu'en dit la scène est gardé.", SMALL, Ink.Pale.color());
            return;
        }
        let link = r.atRight(ui.textWidth("Ouvrir le modèle", SMALL) + 2);
        ui.label(r.beforeRight(link.width + 8), "${if (e.isPiece()) "Une partie de" else "Un exemplaire de"} « ${baseOf(file)} »", SMALL, Ink.Pale.color());
        ui.put("Ouvrir le modèle", link);
        ui.label(link, "Ouvrir le modèle", SMALL, (if (ui.isOver(link)) Ink.Text else Ink.Blue).color());
        if (ui.isOver(link)) { ui.show(Pointer.Hand); }
        if (ui.wasClicked(link)) { ed.openDoc(file); }
    }

    // `like` : le même composant, dans le modèle de l'objet.
    private method part(ed: Editor, a: Area, e: Entity, rank: int, p: Component, like: SavedPart?) {
        let ui = ed.ui;
        let kind = ed.world.kindOf(p);
        let info = ed.guide.kinds[kind];
        gap(6);
        let isFolded = folded[kind] ?? false;
        if (wanted == kind) { wanted = null; shownAt = top - start; lit = kind; litAt = clock(); }
        let head = title(ui, a, titleOf(kind), signOf(kind), inkOf(kind), if (info == null) Ink.Bad.color() else if (p.isActive) Ink.Text.color() else Ink.Faint.color());
        if (lit == kind && clock() - litAt < 0.7) { ui.frame(head, Ink.Blue.color(), 7); }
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
            // Ce qui vient du modèle ne se retire que là-bas ; ici, on peut le désactiver.
            let items = [Item { name: if (p.isActive) "Désactiver" else "Activer" }, Item { name: if (isFolded) "Déplier" else "Replier" }, Item { name: "" }, Item { name: "Retirer", isActive: like == null }];
            ui.menu(dots.right() - 170, dots.bottom() + 4, 170, items, i => {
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
        if (kind is "Model" && ed.stage.view.files.model(e.get<Model>()!.file) != null) {
            let motions = ed.stage.view.files.model(e.get<Model>()!.file)!.animations();
            if (motions.length > 0) {
                let r = named(ui, a, "Ses mouvements", "", null);
                ui.choice(r, motions, motions.indexOf(e.get<Model>()!.animation) ?? -1, i => change("Mouvement", "animation", Json.Text(motions[i])));
            }
        }
        let data = ed.world.dataOf(p);
        let own = if (like != null && like!.kind == kind) differences(like!.data, data) else [];
        for (let name, value in data.fields()) {
            if (name == "isActive" || isIdle(kind, name, data)) { continue; }
            field(ed, a, "${rank} ${name}", ed.guide.field(kind, name) ?? FieldInfo { name: name, type: "", help: "" }, value,
                if (own[name] == null) null else (() => change("Revenir au modèle", name, like!.data[name])), v => change("Régler", name, v));
            // Ce que dit le jeu de ses propres champs se lit dessous ; ce que dit le moteur des siens, en s'y attardant.
            let help = (ed.guide.field(kind, name)?.help ?? "").trim();
            if (help != "" && info != null && !info!.isOurs && ed.guide.kinds[ed.guide.ownerOf(kind, name) ?? kind]?.isOurs == false) {
                ui.label(area(a.x + WORDS + 1, top - 6, a.width - WORDS, 18), "${help[0].toUpper()}${help.substring(1)}", SMALL, Ink.Faint.color());
                gap(14);
            }
        }
    }

    // Ce réglage d'une forme ne sert-il à rien en ce moment ? Il reviendra avec la matière ou l'image qui s'en sert.
    private static method(bool) isIdle(kind: string, name: string, data: Json) {
        if (kind != "Shape") { return false; }
        let matter = data["material"].text() ?? "";
        return name == "roughness" && !(matter is "Polished" or "Metal" or "Glass") || name == "emission" && matter != "Light" || name == "tiling" && data["texture"].text() == "";
    }

    // --- Un champ, selon son type ---

    private method field(ed: Editor, a: Area, id: string, info: FieldInfo, value: Json, back: (() => void)?, change: (Json) => void) {
        let ui = ed.ui;
        let r = named(ui, a, nameOf(info.name, info.owner) ?? spaced(info.name), info.help, back);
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
                let isFile = info.name is "file" or "texture";
                let sort = if (info.name == "texture") Sort.Picture else if (info.owner == "AudioSource") Sort.Sound else Sort.Model;
                // Un fichier de la bonne sorte, tiré jusqu'ici, s'y met.
                if (let f = Files.carried(ui)) {
                    if (isFile && isOf(f, sort)) {
                        ui.frame(r, Ink.Blue.color(), 6);
                        if (r.has(ui.x, ui.y) && ui.wasDropped()) { change(Json.Text(f)); return; }
                    }
                }
                ui.field(id, if (isFile) r.beforeRight(if (sort == Sort.Sound) 56 else 30) else r, s, "", t => change(Json.Text(t)));
                if (isFile && sort == Sort.Sound && s != "") { hear(ed, r.beforeRight(28).atRight(26), s); }
                if (isFile) { ui.put("choose ${id}", r.atRight(26)); }
                if (isFile && ui.mark(r.atRight(26), Sign.Folder, 16, Ink.Steel.color())) { ed.chooseFile(r, sort, path => change(Json.Text(path))); }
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

    // Écouter ce son, ou le faire taire.
    private static method hear(ed: Editor, a: Area, file: string) {
        let isPlaying = ed.hearing.isPlaying(file);
        ed.ui.put("hear", a);
        ed.ui.explain(a, if (isPlaying) "Arrêter" else "Écouter");
        if (ed.ui.mark(a, if (isPlaying) Sign.Stop else Sign.Play, 14, Ink.Violet.color())) { ed.hear(file); }
    }

    private static method number(ui: Ui, id: string, r: Area, info: FieldInfo, x: double, change: (Json) => void) {
        let isWhole = info.type == "int";
        let set = (v: double) => change(if (isWhole) Json.Int(round(v)) else Json.Double(v));
        if (let s = info.span()) { ui.slider(id, r, x, s[0], s[1], isWhole, info.unit(), set); return; }
        let step = if (isWhole) 0.1 else if (abs(x) >= 20) 0.5 else if (abs(x) >= 2) 0.05 else 0.01;
        ui.number(id, r, null, x, step, info.unit(), set);
    }

    // Ce que l'éditeur ne sait pas mieux montrer s'écrit en JSON.
    private static method raw(ui: Ui, id: string, r: Area, value: Json, change: (Json) => void) {
        ui.field(id, r, string(value), "", s => { try { change(parseJson(s)); } catch (e: JsonError) { change(value); } });
    }

    private static method(Color) colorOf(value: Json) { try { return fromJson<Color>(value); } catch (e: JsonError) { return Color.White; } }
}
