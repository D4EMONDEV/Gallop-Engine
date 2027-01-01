// Le panneau « Scène » : ses objets, rangés les uns dans les autres.
import audio;
import editor.editor;
import editor.files;
import editor.inspector;
import editor.look;
import editor.panels;
import particles;
import physics;
import scene;
import vehicle;
import widgets;
import widgets.options;

// Une ligne de la liste, et où poser les objets que l'on déplace.
private struct Row { entity: Entity; depth: int; }
private struct Drop { parent: Entity?; rank: int; }
// Un petit signe à droite d'un objet, et les composants dont il parle.
private struct Mark { sign: Sign; kinds: string[]; }

private let STEP = 17.0;                    // de combien un objet porté est décalé

class Things {
    private let folded: bool[int] = [];     // les objets repliés
    private var wanted: string = "";        // ce que l'on cherche
    private var dropAt: Drop? = null;
    private var renaming: int? = null;
    private var isNaming: bool = false;

    method rename(e: Entity) { renaming = e.id; }

    // Ouvre ceux qui portent cet objet, pour qu'il se voie.
    method unfold(e: Entity) {
        var p = e.parent();
        while (p != null) { folded[p.id] = false; p = p.parent(); }
    }

    method draw(ed: Editor, a: Area) {
        let ui = ed.ui;
        let top = area(a.x + 8, a.y, a.width - 16, ROW);
        let now = ui.search("find object", top.beforeRight(34), wanted, "Chercher un objet", s => { wanted = s; }).trim().toLower();
        let plus = top.atRight(28);
        if (ui.tool(plus, Sign.Plus, "Ajouter un objet", false, true)) { ed.askObject(plus.x, plus.bottom() + 4, null); }

        let rows: Row[] = [];
        if (now == "") { for (let e in ed.world.tops()) { gather(e, 0, rows); } }
        else { for (let e in ed.world.all()) { if (e.name.toLower().contains(now)) { rows.push(Row { entity: e, depth: 0 }); } } }
        dropAt = null;
        let hasScene = !ed.doc.isTemplate();
        let fixed = if (hasScene) 3 else 2;
        ui.scroll("objects", area(a.x + 6, a.y + 34, a.width - 10, a.height - 40), (rows.length + fixed) * ROW + 30, (offset, b) => {
            let first = area(b.x, b.y - offset, b.width, ROW);
            let isAlone = ed.edited().length == 0;
            if (hasScene) { scene(ed, first); }
            let sun = area(b.x, first.y + (fixed - 2) * ROW, b.width, ROW);
            if (sky(ui, sun, "Soleil", Sign.Sun, Ink.Yellow, isAlone && ed.isSunChosen())) { ed.chooseSun(); }
            if (sky(ui, area(b.x, sun.y + ROW, b.width, ROW), "Ciel", Sign.Sky, Ink.Sky, isAlone && !ed.isSunChosen())) { ed.choose(null, false); }
            for (let i, r in rows) {
                let place = area(b.x, first.y + (i + fixed) * ROW, b.width, ROW);
                if (place.bottom() < b.y || place.y > b.bottom()) { continue; }
                row(ed, r, place);
            }
            let end = first.y + (rows.length + fixed) * ROW;
            let rest = area(b.x, end, b.width, max(30, b.bottom() - end));
            if (ui.wasClicked(rest)) { ed.choose(null, false); }
            if (ui.wasRightClicked(rest)) { ed.askObject(ui.x, ui.y, null); }
            if (isMoving(ed) && rest.has(ui.x, ui.y)) { dropAt = Drop { parent: null, rank: ed.world.tops().length }; ui.rect(rest.atTop(2), Ink.Blue.color()); }
        });
        if (!isMoving(ed)) { return; }
        if (let d = dropAt) {
            if (!ui.wasDropped()) { return; }
            let e = moving(ed)[0];
            if (!ed.isChosen(e)) { ed.choose(e, false); }
            move(ed, d);
        }
    }

    // L'objet que l'on déplace suit la souris, par-dessus les panneaux.
    method drag(ed: Editor) {
        let ui = ed.ui;
        let all = moving(ed);
        if (all.length == 0) { return; }
        let text = if (all.length == 1) all[0].name else "${all.length} objets";
        let b = area(ui.x + 12, ui.y + 6, ui.textWidth(text, SMALL) + 20, 24);
        ui.box(b, Ink.Hover.color(), 6);
        ui.centered(b, text, SMALL, Ink.Text.color());
    }

    // L'objet que l'on tire de la liste, ou tous ceux qui sont choisis s'il en est : vers un autre objet, ou vers un réglage qui en attend un.
    static method(Entity[]) moving(ed: Editor) {
        if (!ed.ui.isDragging() || !ed.ui.heldId().startsWith("object ")) { return []; }
        let e = ed.world.find(ed.ui.heldId().substring(7).toInt() ?? return []) ?? return [];
        return if (ed.isChosen(e)) ed.chosen() else [e];
    }
    private static method(bool) isMoving(ed: Editor) { return !ed.isRunning() && moving(ed).length > 0; }

    private method gather(e: Entity, depth: int, rows: Row[]) {
        if (e.isGone) { return; }
        rows.push(Row { entity: e, depth: depth });
        if (isFolded(e)) { return; }
        for (let c in e.children()) { gather(c, depth + 1, rows); }
    }

    // Un exemplaire se montre d'un bloc, tant qu'on ne l'ouvre pas.
    private method(bool) isFolded(e: Entity) { return folded[e.id] ?? (e.head() == e && e.lost == null); }

    // Ce qui est derrière une ligne : du bleu si elle est choisie.
    private static method ground(ui: Ui, a: Area, isOn: bool) {
        let b = area(a.x, a.y, a.width, a.height - 1);
        if (isOn) { ui.box(b, Ink.Chosen.color(), 6); ui.box(area(b.x, b.y + 5, 3, b.height - 10), Ink.Blue.color(), 1); }
        else if (ui.isOver(a) && !ui.isBusy()) { ui.box(b, Ink.Raised.color(), 6); }
    }

    // Le soleil et le ciel se règlent quand aucun objet n'est choisi. Vrai si l'on vient d'y cliquer.
    private static method(bool) sky(ui: Ui, a: Area, name: string, sign: Sign, ink: Ink, isOn: bool) {
        ui.put(name, a);
        ground(ui, a, isOn);
        ui.sign(sign, a.x + 21, a.y + 4, 17, ink.color());
        ui.label(area(a.x + 45, a.y, a.width - 50, a.height), name, NORMAL, Ink.Text.color());
        return ui.wasClicked(a);
    }

    // La scène elle-même, qui a ses scripts. On peut aussi y lâcher un fichier de code.
    private static method scene(ed: Editor, a: Area) {
        let ui = ed.ui;
        ui.put("the scene", a);
        ground(ui, a, ed.isSceneChosen());
        ui.sign(Sign.Scene, a.x + 21, a.y + 4, 17, Ink.Blue.color());
        let e = ed.world.scene();
        let end = signs(ed, e, Sign.Scene, a, ed.isSceneChosen()) ?? return;
        ui.label(area(a.x + 45, a.y, end - a.x - 34, a.height), "Scène", NORMAL, Ink.Text.color());
        if (ui.wasClicked(a)) { ed.chooseScene(); }
        if (let f = Files.carried(ui)) {
            if (a.has(ui.x, ui.y)) { ui.frame(a, Ink.Blue.color(), 6); if (ui.wasDropped()) { ed.dropFile(f, e); } }
        }
    }

    // À droite d'une ligne, ce dont l'objet est fait en plus. Rend où ils commencent, ou null si l'on vient de cliquer sur l'un d'eux.
    private static method(double?) signs(ed: Editor, e: Entity, main: Sign, a: Area, isOn: bool) {
        let ui = ed.ui;
        var end = a.right() - 24;
        for (let m in marksOf(ed, e, main)) {
            let spot = area(end - 3, a.y + 3, 19, 19);
            ui.put("sign ${m.kinds[0]} ${e.name}", spot);
            ui.explain(spot, if (m.sign == Sign.Template) openName(e.template) else if (m.sign == Sign.Code) "Ouvrir son code" else "Régler : ${m.kinds.map(k => titleOf(k).toLower()).join(", ")}");
            if (ui.mark(spot, m.sign, 13, (if (isOn) Ink.Pale else Ink.Faint).color())) { follow(ed, e, m, spot); return null; }
            end -= 19;
        }
        return end;
    }

    private method row(ed: Editor, r: Row, a: Area) {
        let ui = ed.ui;
        let e = r.entity;
        let isMine = ed.isChosen(e);
        ui.put("object ${e.name}", a);
        ground(ui, a, isMine);
        let at = a.x + 6 + r.depth * STEP;
        for (let d in 1..<r.depth + 1) { ui.rect(area(a.x + 12 + (d - 1) * STEP, a.y, 1, a.height), Ink.Line.color()); }
        if (e.children().length > 0) {
            let arrow = area(at - 3, a.y + 4, 17, 17);
            ui.put("fold ${e.name}", arrow);
            if (ui.mark(arrow, if (isFolded(e)) Sign.Right else Sign.Down, 12, Ink.Pale.color())) { folded[e.id] = !isFolded(e); return; }
        }
        let look = lookOf(e);
        ui.sign(look.sign, at + 15, a.y + 4, 17, look.ink.color());
        let end = signs(ed, e, look.sign, a, isMine) ?? return;
        let words = area(at + 39, a.y, end - at - 28, a.height - 1);
        if (renaming == e.id || isNaming && isMine) {
            ui.field("rename", area(words.x - 6, a.y + 1, a.right() - words.x + 2, a.height - 3), e.name, "", s => ed.change("Renommer", "", () => { e.name = s; }));
            if (renaming == e.id) {
                if (ui.isWriting()) { return; }
                ui.focus("rename");
                renaming = null;
                isNaming = true;
            } else if (!ui.isWriting()) { isNaming = false; }
            return;
        }
        ui.label(words, e.name, NORMAL, Ink.Text.color());
        if (ui.wasDoubleClicked(a)) { ed.stage.focus(ed); return; }
        if (ui.wasRightClicked(a)) { if (!isMine) { ed.choose(e, false); } ed.askAbout(e, ui.x, ui.y); return; }
        if (ui.wasClicked(a)) {
            let isMore = ui.input.isDown(Key.Control);
            if (ui.input.isDown(Key.Shift) && ed.chosen().length > 0) { ed.chooseTo(e); } else if (isMore) { ed.choose(e, true); }
        }
        ui.hold("object ${e.id}", a);
        // Il se choisit quand on le relâche : on peut ainsi le tirer vers un réglage d'un autre. Pris parmi plusieurs, il les emmène ; un simple clic ne garde que lui.
        if (ui.wasTapped("object ${e.id}") && !ui.input.isDown(Key.Control) && !ui.input.isDown(Key.Shift)) { ed.choose(e, false); }
        if (let f = Files.carried(ui)) {
            if (a.has(ui.x, ui.y)) { ui.frame(a, Ink.Blue.color(), 6); if (ui.wasDropped()) { ed.dropFile(f, e); } }
        }
        if (!isMoving(ed) || !a.has(ui.x, ui.y) || moving(ed).any(c => c == e || e.isIn(c))) { return; }
        // Dans l'objet, ou entre deux.
        let part = (ui.y - a.y) / a.height;
        let line = (y: double) => ui.rect(area(at + 12, y - 1, a.right() - at - 12, 2), Ink.Blue.color());
        if (part < 0.28) { dropAt = Drop { parent: e.parent(), rank: ed.world.rankOf(e) }; line(a.y); }
        else if (part > 0.72 && e.children().length == 0) { dropAt = Drop { parent: e.parent(), rank: ed.world.rankOf(e) + 1 }; line(a.bottom()); }
        else { dropAt = Drop { parent: e, rank: e.children().length }; ui.frame(a, Ink.Blue.color(), 6); }
    }

    // Les autres composants d'un objet, par leur signe : ce que ne dit pas déjà celui qui est devant son nom. Et son modèle, s'il en a un.
    private static method(Mark[]) marksOf(ed: Editor, e: Entity, main: Sign) {
        let all: Mark[] = [];
        if (e.template != "") { all.push(Mark { sign: Sign.Template, kinds: ["model"] }); }
        for (let p in e.all()) {
            let kind = ed.world.kindOf(p);
            let k = ed.guide.kinds[kind];
            let s = if (k == null || !k.isOurs) Sign.Code else signOf(k.name);
            if (s == main && s != Sign.Code) { continue; }
            if (let same = all.find(m => m.sign == s)) { same.kinds.push(kind); } else { all.push(Mark { sign: s, kinds: [kind] }); }
        }
        return all;
    }

    // Un clic sur un signe va à ce qu'il montre : le modèle, le code, ou le réglage.
    private static method follow(ed: Editor, e: Entity, m: Mark, spot: Area) {
        if (m.sign == Sign.Template) { ed.openDoc(e.template); return; }
        if (e.isScene()) { ed.chooseScene(); } else if (!ed.isChosen(e)) { ed.choose(e, false); }
        if (m.sign != Sign.Code) { ed.reveal(m.kinds[0]); return; }
        let go = (kind: string) => { if (let k = ed.guide.kinds[kind]) { ed.edit(ed.folder + k.file, k.line); } };
        if (m.kinds.length == 1) { go(m.kinds[0]); return; }
        ed.ui.menu(spot.x, spot.bottom() + 4, 170, m.kinds, -1, i => go(m.kinds[i]));
    }

    // Donne les objets choisis à porter à un autre, sans qu'ils bougent.
    private static method move(ed: Editor, d: Drop) {
        let world = ed.world;
        let all = ed.tops().filter(e => !e.isPiece());
        if (all.length < ed.tops().length) { ed.note("Ce qui vient d'un modèle se range dans ce modèle : ouvre-le, ou détache l'exemplaire", true); }
        if (all.length == 0) { return; }
        ed.change("Ranger", "", () => {
            var rank = if (d.parent?.head() != null) d.parent!.children().length else d.rank;       // après ce que donne le modèle
            for (let e in all) {
                let pose = e.pose();
                if (e.parent() == d.parent && world.rankOf(e) < rank) { rank--; }
                world.put(e, d.parent, rank);
                e.poseAs(pose);
                rank++;
            }
        });
    }
}

// Ce que dit le bouton qui ouvre ce modèle, ou cette scène.
method(string) openName(file: string) { return if (isScene(file)) "Ouvrir la scène" else "Ouvrir le modèle"; }

// Le signe d'un objet, et sa couleur, qui dit de quelle sorte il est.
struct Look { sign: Sign; ink: Ink; }
method(Look) lookOf(e: Entity) {
    if (e.lost != null) { return Look { sign: Sign.Warning, ink: Ink.Bad }; }
    if (e.isScene()) { return Look { sign: Sign.Scene, ink: Ink.Blue }; }
    if (e.get<CharacterController>() != null) { return Look { sign: Sign.Player, ink: Ink.Good }; }
    if (e.get<VehicleController>() != null) { return Look { sign: Sign.Steer, ink: Ink.Good }; }
    if (e.get<WheelCollider>() != null) { return Look { sign: Sign.Wheel, ink: Ink.Steel }; }
    if (let l = e.get<Light>()) { return Look { sign: if (l.spotAngle > 0) Sign.Spot else Sign.Lamp, ink: Ink.Yellow }; }
    if (e.get<Camera>() != null) { return Look { sign: Sign.Camera, ink: Ink.Violet }; }
    if (e.get<Model>() != null) { return Look { sign: Sign.Model, ink: Ink.Red }; }
    if (let s = e.get<Shape>()) {
        return Look { sign: match (s.form) { Box => Sign.Cube; Sphere => Sign.Ball; Cylinder => Sign.Tube; Cone => Sign.Cone; Plane => Sign.Plane; }, ink: Ink.Red };
    }
    if (let w = e.get<Widget>()) {
        return Look { sign: signOf(if (w is Menu) "Menu" else if (w is Panel) "Panel" else if (w is Button) "Button" else if (w is CheckBox) "CheckBox" else if (w is Slider) "Slider" else if (w is Dropdown) "Dropdown" else if (w is TextField) "TextField" else if (w is Timer) "Timer" else if (w is Counter) "Counter" else if (w is Label) "Label"
            else if (w is Picture) "Picture" else if (w is ProgressBar) "ProgressBar" else "Widget"), ink: Ink.Blue };
    }
    if (e.get<ParticleSystem>() != null) { return Look { sign: Sign.Flame, ink: Ink.Hot }; }
    if (e.get<AudioSource>() != null) { return Look { sign: Sign.Sound, ink: Ink.Violet }; }
    if (e.get<Trigger>() != null) { return Look { sign: Sign.Zone, ink: Ink.Sky }; }
    if (e.children().length > 0) { return Look { sign: Sign.Folder, ink: Ink.Steel }; }
    return if (e.all().length > 0) Look { sign: Sign.Code, ink: Ink.Sky } else Look { sign: Sign.Empty, ink: Ink.Steel };
}

// Ceux des composants du moteur.
method(Sign) signOf(kind: string) {
    return match (kind) {
        "Shape" => Sign.Shape; "Model" => Sign.Model; "Light" => Sign.Lamp; "Collider" => Sign.Solid; "Camera" => Sign.Camera; "CharacterController" => Sign.Player;
        "RigidBody" => Sign.Fall; "Trigger" => Sign.Zone; "AudioSource" => Sign.Sound; "ParticleSystem" => Sign.Flame; "WheelCollider" => Sign.Wheel; "VehicleController" => Sign.Steer;
        "Widget" => Sign.Screen; "Menu" => Sign.List; "Panel" => Sign.Board; "Button" => Sign.Tap; "Timer" => Sign.Clock; "Counter" => Sign.Hash; "Label" => Sign.Letters;
        "Picture" => Sign.Picture; "ProgressBar" => Sign.Gauge; "CheckBox" => Sign.Tick; "Slider" => Sign.Slide; "Dropdown" => Sign.Choice; "TextField" => Sign.Field;
        else => Sign.Code;
    };
}
method(Ink) inkOf(kind: string) {
    return match (kind) {
        "Shape" => Ink.Blue; "Model" => Ink.Red; "Light" => Ink.Yellow; "Collider" => Ink.Good; "Camera" => Ink.Violet; "CharacterController" => Ink.Good;
        "RigidBody" => Ink.Good; "Trigger" => Ink.Sky; "AudioSource" => Ink.Violet; "ParticleSystem" => Ink.Hot; "WheelCollider", "VehicleController" => Ink.Good;
        "Widget", "Menu", "Panel", "Button", "Timer", "Counter", "Label", "Picture", "ProgressBar", "CheckBox", "Slider", "Dropdown", "TextField" => Ink.Blue;
        else => Ink.Sky;
    };
}
