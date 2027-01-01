// À droite de l'éditeur : tout ce qui se règle sur l'objet choisi, ou le ciel si aucun ne l'est.
//
// Un composant n'a rien à décrire de plus que ses champs : l'éditeur les lit dans son JSON, et leurs types et leurs commentaires dans les sources.
import editor.docks;
import editor.editor;
import editor.files;
import editor.guide;
import editor.look;
import editor.overlay;
import editor.panels;
import editor.stage;
import editor.things;
import links;
import particles;
import platform.input;
import scene;
import template;
import widgets;
import widgets.options;

// Un réglage que l'on peut chercher : son nom, celui de son composant, et comment le montrer.
struct Setting { name: string; title: string; sign: Sign; ink: Ink; go: () => void; }

// Ceux du ciel et du soleil, et ceux de l'objet choisi.
method(Setting[]) settingsOf(ed: Editor) {
    let all: Setting[] = [];
    if (ed.edited().length > 0) {
        for (let p in ed.edited().last().all()) {
            let kind = ed.world.kindOf(p);
            for (let f in ed.guide.fieldsOf(kind)) {
                if (f.name != "isActive") { all.push(Setting { name: nameOf(f.name, f.owner) ?? spaced(f.name), title: titleOf(kind), sign: signOf(kind), ink: inkOf(kind), go: () => ed.reveal(kind) }); }
            }
        }
    }
    for (let f in ed.guide.kinds["Sky"]!.fields) {
        let isSun = SUN.contains(f.name);
        all.push(Setting { name: nameOf(f.name, f.owner) ?? spaced(f.name), title: if (isSun) "Soleil" else "Ciel", sign: if (isSun) Sign.Sun else Sign.Sky, ink: if (isSun) Ink.Yellow else Ink.Sky,
            go: () => { ed.docks.show(Pane.Settings); if (isSun) { ed.chooseSun(); } else { ed.choose(null, false); } } });
    }
    return all;
}

// `owner` : la classe où ce champ est écrit.
private method(string?) nameOf(name: string, owner: string) {
    if (let own = widgetNameOf(name, owner)) { return own; }
    if (owner == "ParticleSystem") { if (let own = particleNameOf(name)) { return own; } }
    return match (name) {
        "position" => "Position"; "rotation" => "Rotation"; "scale", "size" => "Taille"; "isActive" => "Actif"; "form" => "Forme"; "color" => "Couleur";
        "material" => "Matière"; "roughness" => "Rugueux"; "emission", "intensity" => "Force"; "hasGrid" => "Quadrillage"; "texture" => "Image"; "tiling" => "Répétée";
        "file" => "Fichier"; "animation" => "Mouvement"; "center" => "Décalé de"; "height" => "Hauteur"; "pitch" => if (owner == "AudioSource") "Ton" else "Tête levée";
        "fieldOfView" => "Vue, en degrés"; "body" => "Corps"; "speed" => "Vitesse"; "run" => "Course"; "jump" => "Saut"; "gravity", "gravityScale" => "Pesanteur";
        "sensitivity" => "Souris"; "isReal" => "Vrai ciel"; "sunHeight" => "Hauteur du soleil"; "sunTurn" => "Côté du soleil";
        "hasShadows" => "Ombres"; "hasShadow" => "Fait de l'ombre"; "ambient" => "Clarté à l'ombre"; "fog" => "Brouillard"; "halo" => "Halo"; "exposure" => "Exposition";
        "spotAngle" => "Faisceau"; "range" => "Portée"; "shape" => "Contour"; "friction" => "Accroche"; "bounce" => "Rebond"; "mass" => "Poids";
        "drag" => "Frein de l'air"; "freezeRotation" => "Ne tourne pas"; "velocity" => "Vitesse"; "angularVelocity" => "Tourne à";
        "entered" => "Quand on entre"; "exited" => "Quand on sort"; "volume" => "Volume"; "dopplerLevel" => "Effet de passage"; "centerOfMass" => "Poids décalé de"; "isDriven" => "Motrice"; "isSteering" => "Directrice"; "radius" => "Rayon";
        "suspensionDistance" => "Débattement"; "stiffness" => "Raideur"; "damping" => "Amorti"; "motorTorque" => "Moteur"; "brakeTorque" => "Freins"; "steerAngle" => "Braquage";
        "maxSpeed" => "Vitesse max"; "acceleration" => "Accélération"; "braking" => "Freinage"; "hasTractionControl" => "Antipatinage"; "usesInput" => "Le joueur conduit";
        "throttle" => "Pédale"; "steering" => "Volant"; "handbrake" => "Frein à main"; "isLooping" => "En boucle"; "isOn" => "Allumé";
        else => null;
    };
}
// Ceux des particules.
private method(string?) particleNameOf(name: string) {
    return match (name) {
        "rate" => "Par seconde"; "burst" => "D'un coup"; "duration" => "Durée"; "lifetime" => "Chacune vit"; "spread" => "S'écartent de"; "area" => "Partent de"; "endSize" => "Taille à la fin";
        "endColor" => "Couleur à la fin"; "turbulence" => "Tourbillons"; "spin" => "Tournent de"; "randomness" => "Hasard"; "inheritVelocity" => "Gardent l'élan"; "followsEntity" => "Suivent l'objet";
        "removesEntity" => "L'objet s'en va"; "finished" => "Quand c'est fini"; "emission" => "Lumière";
        else => null;
    };
}
// Ceux des éléments d'écran : widgets.gp.
private method(string?) widgetNameOf(name: string, owner: string) {
    if (!(owner is "Widget" or "TextWidget" or "Label" or "Counter" or "Timer" or "Picture" or "ProgressBar" or "Panel" or "Menu" or "Button" or "Selectable")) { return optionNameOf(name, owner); }
    return match (name) {
        "anchor" => "Accroché"; "x" => "Vers la droite"; "y" => "Vers le bas"; "width" => "Largeur"; "text" => "Texte"; "align" => "Aligné"; "font" => "Police"; "hasShadow" => "Ombre";
        "value" => if (owner == "Counter") "Nombre" else "Remplie"; "prefix" => "Écrit avant"; "suffix" => "Écrit après"; "decimals" => "Décimales"; "seconds" => "Durée";
        "isCountdown" => "À rebours"; "isRunning" => "Avance"; "hasTenths" => "Dixièmes"; "finished" => "Quand c'est fini"; "background" => "Fond"; "radius" => "Arrondi";
        "layout" => "Range"; "gap" => "Entre deux"; "padding" => "Marge"; "isCentered" => "Au milieu"; "isOpen" => "Ouvert"; "control" => "Commande"; "pausesGame" => "Met en pause";
        "textColor" => "Lettres"; "isEnabled" => "Marche"; "action" => "Ce qu'il fait"; "scene" => "Scène"; "clicked" => "Quand on clique"; "size" => "Lettres de"; "file" => "Image";
        else => null;
    };
}
// Et ceux d'un écran d'options : widgets/options.gp.
private method(string?) optionNameOf(name: string, owner: string) {
    if (!(owner is "OptionWidget" or "CheckBox" or "Slider" or "Dropdown" or "TextField")) { return null; }
    return match (name) {
        "text" => "Texte"; "size" => "Lettres de"; "background" => "Fond"; "textColor" => "Lettres"; "font" => "Police"; "keepAs" => "Gardé sous"; "setting" => "Règle"; "changed" => "S'il change";
        "isChecked" => "Cochée"; "minValue" => "De"; "maxValue" => "À"; "step" => "Cran"; "showsValue" => "Écrit le nombre"; "isPercent" => "En pour cent"; "suffix" => "Écrit après"; "options" => "Lignes";
        "value" => match (owner) { "Slider" => "Valeur"; "Dropdown" => "Choisie"; else => "Écrit dedans"; }; "placeholder" => "S'il est vide"; "maxLength" => "Lettres au plus"; "submitted" => "Après Entrée";
        else => null;
    };
}
private method(string?) kindName(name: string) {
    return match (name) {
        "Shape" => "Forme"; "Model" => "Fichier 3D"; "Light" => "Lumière"; "Collider" => "Collision"; "Camera" => "Caméra"; "CharacterController" => "Personnage";
        "RigidBody" => "Corps rigide"; "Trigger" => "Zone"; "AudioSource" => "Son"; "ParticleSystem" => "Particules"; "WheelCollider" => "Roue"; "VehicleController" => "Conduite";
        "Widget" => "Groupe d'écran"; "Panel" => "Panneau"; "Label" => "Texte"; "Counter" => "Compteur"; "Timer" => "Chronomètre"; "Picture" => "Image"; "ProgressBar" => "Barre";
        "Button" => "Bouton"; "Menu" => "Menu"; "CheckBox" => "Case à cocher"; "Slider" => "Curseur"; "Dropdown" => "Liste de choix"; "TextField" => "Champ à écrire";
        else => null;
    };
}
private method(string?) valueName(name: string, type: string) {
    if (type == "Align") { return match (name) { "Left" => "À gauche"; "Center" => "Au milieu"; "Right" => "À droite"; else => null; }; }
    if (type == "Layout") { return match (name) { "None" => "Rien"; "Column" => "De haut en bas"; "Row" => "Côte à côte"; else => null; }; }
    if (type == "ParticleForm") { return match (name) { "Soft" => "Rond flou"; "Smoke" => "Bouffée"; "Spark" => "Étincelle"; "Square" => "Papier"; else => null; }; }
    if (type == "ButtonAction") {
        return match (name) { "None" => "Son signal"; "LoadScene" => "Ouvre une scène"; "Restart" => "Recommence"; "CloseMenu" => "Ferme le menu"; "Quit" => "Quitte le jeu"; else => null; };
    }
    if (type == "GameSetting") {
        return match (name) {
            "None" => "Rien du jeu"; "Volume" => "Le volume"; "Fullscreen" => "Le plein écran"; "Vsync" => "L'attente de l'écran"; "MaxFps" => "Images par seconde"; "Antialiasing" => "Le lissage"; "Shadows" => "Les ombres";
            "Halo" => "Le halo"; "RenderScale" => "La finesse"; else => null;
        };
    }
    return match (name) {
        "Box" => "Cube"; "Sphere" => "Boule"; "Cylinder" => "Cylindre"; "Cone" => "Cône"; "Plane" => "Sol plat"; "Plain" => "Ordinaire";
        "Polished" => "Polie"; "Metal" => "Métal"; "Glass" => "Verre"; "Light" => "Lumière"; "Same" => "Comme l'objet"; "Capsule" => "Gélule";
        else => null;
    };
}
// Ce que fait une méthode, pour qui branche un signal : « Alarm.ring », et « Son, jouer » pour ce que le moteur sait faire.
method(string) actName(kind: string, act: string) {
    let own = match (act) { "play" => "jouer"; "stop" => "arrêter"; "push" => "pousser"; "show" => "montrer"; "hide" => "cacher"; "toggle" => "montrer ou cacher"; "add" => "ajouter"; "set" => "régler";
        "reset" => "remettre au début"; "run" => "lancer"; "open" => "ouvrir"; "close" => "fermer"; "write" => "écrire"; "clear" => "effacer"; "emit" => "en lâcher"; else => null; };
    let of = kindName(kind);
    return if (own != null && of != null) "${of}, ${own}" else "${kind}.${act}";
}
private let WORDS = 112.0;                  // la largeur des noms
private let SUN = ["sunHeight", "sunTurn", "hasShadows"];          // du ciel, ce qui est au soleil

// Les mots de l'éditeur pour ce que le moteur contient. Ce qu'écrit un jeu garde les siens.

// Le nom d'une classe de composants, tel qu'on le montre.
method(string) titleOf(kind: string) { return kindName(kind) ?? spaced(kind); }

// « jumpHeight » devient « Jump height ».
method(string) spaced(name: string) {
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
    private var note: string = "";          // ce que le jeu dit du champ en cours, à écrire sous sa première ligne

    // Montre ce composant de l'objet choisi, dès la prochaine image.
    method reveal(kind: string) { wanted = kind; folded[kind] = false; }

    method draw(ed: Editor, a: Area) {
        let ui = ed.ui;
        let all = ed.edited();
        let list = if (all.length == 0) a.aboveBottom(8) else a.aboveBottom(46);
        ui.scroll("inspector", list, tall, (offset, inside) => {
            start = inside.y - offset;
            top = start;
            let b = area(inside.x + 14, 0, inside.width - 24, 0);
            if (all.length == 0) { sky(ed, b); } else if (ed.isSceneChosen()) { scene(ed, b, all[0]); } else { entity(ed, b, all.last(), all); }
            tall = top - start + 20;
        });
        if (let at = shownAt) { ui.reveal("inspector", at, 160, list.height); shownAt = null; }
        if (all.length == 0) { return; }
        let plus = area(a.x + 8, a.bottom() - 38, a.width - 16, 30);
        if (ui.button(plus, Sign.Plus, if (ed.isSceneChosen()) "Ajouter un script" else "Ajouter un composant")) { ed.askPart(plus); }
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

    // --- La scène ---

    // Elle n'est nulle part et n'a pas de nom à elle : il ne se règle que ses scripts.
    private method scene(ed: Editor, a: Area, e: Entity) {
        title(ed.ui, a, "Scène", Sign.Scene, Ink.Blue, Ink.Text.color());
        for (let line in ["Ce qui n'est à aucun objet : les règles de la partie,", "le score, la musique. world().scene() la rend."]) { ed.ui.label(area(a.x, top, a.width, 18), line, SMALL, Ink.Pale.color()); top += 18; }
        gap(6);
        for (let rank, p in e.all().copy()) { part(ed, a, e, rank, p, null); }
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
        let o = if (e.lost == null) ed.world.originalOf(e) else null;
        if (!isFlat(e)) { pose(ed, a, e, all, o); }
        let like = if (o == null) [] else ed.world.originalParts(e);
        for (let rank, p in e.all().copy()) { part(ed, a, e, rank, p, if (rank < like.length) like[rank] else null); }
    }

    // Un élément d'écran se place par ses propres réglages : où est son objet dans le monde ne change rien.
    private static method(bool) isFlat(e: Entity) { return e.get<Widget>() != null && e.all().all(p => shown(p) is Widget || p is Unknown); }

    // Sa place dans le monde.
    private method pose(ed: Editor, a: Area, e: Entity, all: Entity[], o: Entity?) {
        let ui = ed.ui;
        title(ui, a, "Place", Sign.Axes, Ink.Red, Ink.Text.color());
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
            ui.label(r, "${if (isScene(file)) "Sa scène" else "Son modèle"}, ${file}, manque.", SMALL, Ink.Bad.color());
            ui.label(row(a), "Ce qu'en dit la scène est gardé.", SMALL, Ink.Pale.color());
            return;
        }
        let open = openName(file);
        let link = r.atRight(ui.textWidth(open, SMALL) + 2);
        ui.label(r.beforeRight(link.width + 8), "${if (e.isPiece()) "Une partie de" else "Un exemplaire de"} « ${baseOf(file)} »", SMALL, Ink.Pale.color());
        ui.put(open, link);
        ui.label(link, open, SMALL, (if (ui.isOver(link)) Ink.Text else Ink.Blue).color());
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
            if (name == "isActive" || isIdle(ed, p, kind, name, data)) { continue; }
            if (name == "anchor" && shown(p) is Widget) {
                anchor(ed, a, "${rank} anchor", data, if (own[name] == null) null else (() => change("Revenir au modèle", name, like!.data[name])), () => {
                    ed.change("Accrocher", "", () => { e.replace(rank, ed.world.read(kind, data)); });
                });
                continue;
            }
            // Ce que dit le jeu de ses propres champs se lit dessous ; ce que dit le moteur des siens, en s'y attardant.
            let help = (ed.guide.field(kind, name)?.help ?? "").trim();
            note = if (info != null && !info!.isOurs && ed.guide.kinds[ed.guide.ownerOf(kind, name) ?? kind]?.isOurs == false) help else "";
            field(ed, a, "${rank} ${name}", ed.guide.field(kind, name) ?? FieldInfo { name: name, type: "", help: "" }, value,
                if (own[name] == null) null else (() => change("Revenir au modèle", name, like!.data[name])), v => change("Régler", name, v));
            explain(ui, a);
        }
    }
    private method explain(ui: Ui, a: Area) {
        if (note == "") { return; }
        ui.label(area(a.x + WORDS + 1, top - 6, a.width - WORDS, 18), "${note[0].toUpper()}${note.substring(1)}", SMALL, Ink.Faint.color());
        gap(14);
        note = "";
    }

    // Ce réglage d'une forme ne sert-il à rien en ce moment ? Il reviendra avec la matière ou l'image qui s'en sert.
    private static method(bool) isIdle(ed: Editor, p: Component, kind: string, name: string, data: Json) {
        if (shown(p) is Widget(w)) {
            // Ce qu'un panneau range n'a pas de place à lui.
            if (name is "x" or "y") { return deskOf(ed.world)?.isPlacedByHolder(w) ?? false; }
            // Un réglage du jeu se garde tout seul, et part de ce que dit le projet.
            if (w is OptionWidget && name is "keepAs" or "value" or "isChecked") { return (data["setting"].text() ?? "None") != "None"; }
            if (w is Slider && name == "suffix") { return data["isPercent"].toBool() ?? false; }
            return w is Button && name == "scene" && data["action"].text() != "LoadScene" || w is Panel && name is "gap" or "padding" or "isCentered" && data["layout"].text() == "None";
        }
        if (shown(p) is ParticleSystem(s)) {
            return name == "duration" && s.isLooping && s.burst == 0 || name == "removesEntity" && s.isLooping || name == "inheritVelocity" && s.followsEntity
                || name == "form" && s.texture != "" || name == "spin" && s.texture == "" && s.form is ParticleForm.Soft or ParticleForm.Spark;
        }
        if (kind != "Shape") { return false; }
        let matter = data["material"].text() ?? "";
        return name == "roughness" && !(matter is "Polished" or "Metal" or "Glass") || name == "emission" && matter != "Light" || name == "hasShadow" && matter is "Light" or "Glass" || name == "tiling" && data["texture"].text() == "";
    }

    // Neuf places : les coins, les bords et le milieu. Un clic y met l'élément.
    private method anchor(ed: Editor, a: Area, id: string, data: Json, back: (() => void)?, change: () => void) {
        let ui = ed.ui;
        let r = named(ui, a, "Accroché", "Le coin, le bord ou le milieu auquel il tient : il y reste, quelle que soit la fenêtre", back);
        gap(34);
        let whole = area(r.x, r.y, 96, 60);
        ui.box(whole, Ink.Field.color(), 6);
        let cases = ed.guide.enums["Anchor"]!;
        let now = cases.indexOf(data["anchor"].text() ?? "") ?? 4;
        for (let i, c in cases) {
            let b = area(whole.x + 3 + i % 3 * 30, whole.y + 3 + i / 3 * 18, 30, 18);
            ui.put("${id} ${c}", b);
            let isHot = ui.isOver(b) && !ui.isBusy();
            if (isHot) { ui.box(b, Ink.Hover.color(), 4); ui.show(Pointer.Hand); }
            ui.box(area(b.x + 11, b.y + 5, 8, 8), (if (i == now) Ink.Blue else if (isHot) Ink.Text else Ink.Faint).color(), 2);
            if (!ui.wasClicked(b) || i == now) { continue; }
            let from = fromJson<Anchor>(Json.Text(cases[now]));
            let to = fromJson<Anchor>(Json.Text(c));
            data.fields()["anchor"] = Json.Text(c);
            // Ce qui prend toute la place garde sa marge.
            data.fields()["x"] = Json.Double(offsetFor(data["x"].toDouble() ?? 0, acrossOf(from), acrossOf(to)));
            data.fields()["y"] = Json.Double(offsetFor(data["y"].toDouble() ?? 0, downOf(from), downOf(to)));
            change();
        }
    }

    // --- Un champ, selon son type ---

    private method field(ed: Editor, a: Area, id: string, info: FieldInfo, value: Json, back: (() => void)?, change: (Json) => void) {
        let ui = ed.ui;
        let r = named(ui, a, nameOf(info.name, info.owner) ?? spaced(info.name), info.help, back);
        ui.put(id, r);
        if (let all = ed.guide.enums[info.type]) {
            // Un curseur ne propose que ce qu'il sait régler.
            let cases = if (info.type == "GameSetting") settingsFor(info.owner).map(s => "${s}") else all;
            let now = value.text() ?? "";
            ui.choice(r, cases.map(c => valueName(c, info.type) ?? spaced(c)), cases.indexOf(now) ?? -1, i => change(Json.Text(cases[i])));
            return;
        }
        if (let kind = ed.guide.targetOf(info)) { if (Guide.isMany(info)) { targets(ed, a, id, r, kind, value, change); } else { target(ed, id, r, kind, value, change); } return; }
        if (let type = Guide.signalOf(info)) { plugs(ed, a, id, r, type, value, change); return; }
        if (info.type == "string[]") { texts(ed, a, id, r, value, change); return; }
        if (info.type == "Color") { ui.tint(r, colorOf(value), ed.guide.isOf(info.owner, "Widget") || info.owner == "ParticleSystem", c => change(parseJson(toJson(c)))); return; }
        match (value) {
            Bool(b) => { let now = ui.check(r, b); if (now != b) { change(Json.Bool(now)); } }
            Int(n) => number(ui, id, r, info, n, change);
            Double(x) => number(ui, id, r, info, x, change);
            Text(s) => {
                if (info.name == "control") {
                    ui.field(id, r.beforeRight(30), s, "", t => change(Json.Text(t)));
                    ui.put("choose ${id}", r.atRight(26));
                    if (ui.mark(r.atRight(26), Sign.Pad, 16, Ink.Steel.color())) { ed.chooseControl(r, info.owner == "Menu", c => change(Json.Text(c))); }
                    return;
                }
                let isFile = info.name is "file" or "texture" or "font" or "scene";
                let sort = if (info.name == "texture" || info.owner == "Picture") Sort.Picture else if (info.name == "font") Sort.Font else if (info.name == "scene") Sort.Scene else if (info.owner == "AudioSource") Sort.Sound else Sort.Model;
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

    // L'objet que l'on désigne : un clic en choisit un autre, et on peut aussi en tirer un de la liste. `kind` : Entity, ou la classe du composant qu'il doit avoir.
    private static method target(ed: Editor, id: string, r: Area, kind: string, value: Json, change: (Json) => void) {
        let ui = ed.ui;
        let isNone = value is Null;
        let b = if (isNone) r else r.beforeRight(26);
        designated(ed, b, kind, value);
        if (!isNone) { ui.put("none ${id}", r.atRight(22)); }
        if (!isNone && ui.mark(r.atRight(22), Sign.Close, 12, Ink.Pale.color())) { change(Json.Null); return; }
        if (let e = dropped(ed, r)) {
            if (isFit(ed, e, kind)) { change(refTo(e.id)); } else { ed.note("« ${e.name} » n'a pas de ${titleOf(kind)}", true); }
            return;
        }
        if (ui.wasClicked(b)) { ed.askEntity(kind, e => change(refTo(e.id))); return; }
        if (ui.wasRightClicked(b)) { if (let n = refIn(value)) { if (let e = ed.world.find(n)) { ui.menu(ui.x, ui.y, 200, ["Aller à « ${e.name} »"], -1, i => ed.choose(e, false)); } } }
    }

    // Plusieurs objets : un par ligne.
    private method targets(ed: Editor, a: Area, id: string, r: Area, kind: string, value: Json, change: (Json) => void) {
        let all = if (value is List(l)) l else [];
        let put = (e: Entity) => {
            if (!isFit(ed, e, kind)) { ed.note("« ${e.name} » n'a pas de ${titleOf(kind)}", true); return; }
            if (!all.any(v => refIn(v) == e.id)) { change(Json.List(all + [refTo(e.id)])); }
        };
        if (let e = dropped(ed, r)) { put(e); return; }
        if (plus(ed.ui, id, r, if (all.length == 0) "Aucun" else if (all.length == 1) "1 objet" else "${all.length} objets")) { ed.askEntity(kind, put); return; }
        explain(ed.ui, a);
        for (let i, v in all) {
            let line = row(a).afterLeft(WORDS);
            designated(ed, line.beforeRight(26), kind, v);
            if (isCut(ed.ui, "${id} ${i}", line)) { change(Json.List(all.filter(x => x != v))); return; }
        }
    }

    // Des textes : un par ligne.
    private method texts(ed: Editor, a: Area, id: string, r: Area, value: Json, change: (Json) => void) {
        let all = value.items().map(v => v.text() ?? "");
        let set = (list: string[]) => change(Json.List(list.map(s => Json.Text(s))));
        if (plus(ed.ui, id, r, if (all.length == 0) "Aucune" else if (all.length == 1) "1 ligne" else "${all.length} lignes")) { set(all + ["Ligne ${all.length + 1}"]); ed.ui.focus("${id} ${all.length}"); return; }
        explain(ed.ui, a);
        for (let i, s in all) {
            let line = row(a).afterLeft(WORDS);
            ed.ui.field("${id} ${i}", line.beforeRight(26), s, "", t => { all[i] = t; set(all); });
            if (isCut(ed.ui, "${id} ${i}", line)) { all.removeAt(i); set(all); return; }
        }
    }

    // Ce que ce signal fait faire : une méthode d'un composant par ligne.
    private method plugs(ed: Editor, a: Area, id: string, r: Area, type: string, value: Json, change: (Json) => void) {
        let all = value["calls"].items().map(v => v.text() ?? "");
        let set = (calls: string[]) => change(Json.Object(["calls": Json.List(calls.map(c => Json.Text(c)))]));
        let put = (c: string) => { if (!all.contains(c)) { set(all + [c]); } };
        if (let e = dropped(ed, r)) { ed.askAct(type, e, put); return; }
        if (plus(ed.ui, id, r, if (all.length == 0) "Rien de branché" else if (all.length == 1) "1 branché" else "${all.length} branchés")) { ed.askAct(type, null, put); return; }
        explain(ed.ui, a);
        for (let i, text in all) {
            let line = row(a).afterLeft(WORDS);
            let b = line.beforeRight(26);
            let c = orderIn(text);
            let e = if (c == null) null else ed.world.find(c.entity);
            let isRight = c != null && e != null && e.all().any(p => ed.guide.isOf(ed.world.kindOf(p), c.kind)) && ed.guide.actsOf(c.kind).any(x => x.name == c.act && (x.type == "" || x.type == type));
            let name = if (c == null) text else "${e?.name ?? "Objet parti"} : ${actName(c.kind, c.act)}";
            held(ed.ui, b, if (isRight) lookOf(e!) else Look { sign: Sign.Warning, ink: Ink.Bad }, name, isRight);
            ed.ui.put("plug ${id} ${i}", b);
            ed.ui.explain(b, if (isRight) name else "${name}\nCette méthode, ce composant ou cet objet n'est plus là : rien ne se passera");
            if (e != null && ed.ui.wasClicked(b)) { ed.choose(e, false); return; }
            if (isCut(ed.ui, "${id} ${i}", line)) { set(all.filter(x => x != text)); return; }
        }
    }

    // Une case qui montre un objet.
    private static method held(ui: Ui, a: Area, look: Look, name: string, isRight: bool) {
        ui.box(a, Ink.Field.color(), 6);
        if (ui.isOver(a) && !ui.isBusy()) { ui.frame(a, Ink.Line.color(), 6); ui.show(Pointer.Hand); }
        ui.sign(look.sign, a.x + 7, a.y + 5, 16, look.ink.color());
        ui.label(a.afterLeft(29).beforeRight(5), name, NORMAL, (if (isRight) Ink.Text else Ink.Bad).color());
    }
    private static method designated(ed: Editor, a: Area, kind: string, value: Json) {
        let wish = if (kind == "Entity") "Un objet" else titleOf(kind);
        let n = refIn(value) ?? { held(ed.ui, a, Look { sign: Sign.Empty, ink: Ink.Faint }, "Aucun", true); ed.ui.explain(a, "${wish} : un clic le choisit, ou tire-le de la liste des objets"); return; };
        let e = ed.world.find(n) ?? { held(ed.ui, a, Look { sign: Sign.Warning, ink: Ink.Bad }, "Objet parti", false); ed.ui.explain(a, "L'objet ${n} n'est plus dans la scène"); return; };
        let isRight = isFit(ed, e, kind);
        held(ed.ui, a, if (isRight) lookOf(e) else Look { sign: Sign.Warning, ink: Ink.Bad }, e.name, isRight);
        ed.ui.explain(a, if (isRight) "${e.name}\nUn clic en choisit un autre, un clic droit y va" else "« ${e.name} » n'a plus de ${titleOf(kind)}");
    }
    static method(bool) isFit(ed: Editor, e: Entity, kind: string) { return kind == "Entity" || e.all().any(p => ed.guide.isOf(ed.world.kindOf(p), kind)); }

    // L'objet que l'on vient de lâcher ici. Tant qu'on le tient au-dessus, la case s'éclaire.
    private static method(Entity?) dropped(ed: Editor, r: Area) {
        let all = Things.moving(ed);
        if (all.length == 0) { return null; }
        ed.ui.frame(r, Ink.Blue.color(), 6);
        return if (r.has(ed.ui.x, ed.ui.y) && ed.ui.wasDropped()) all[0] else null;
    }

    // Combien il y en a, et de quoi en ajouter un. Vrai si l'on vient de le demander.
    private static method(bool) plus(ui: Ui, id: string, r: Area, text: string) {
        ui.label(r.beforeRight(30), text, NORMAL, Ink.Pale.color());
        ui.put("plus ${id}", r.atRight(24));
        return ui.mark(r.atRight(24), Sign.Plus, 15, Ink.Blue.color());
    }
    private static method(bool) isCut(ui: Ui, id: string, line: Area) {
        ui.put("none ${id}", line.atRight(22));
        return ui.mark(line.atRight(22), Sign.Close, 12, Ink.Pale.color());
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
