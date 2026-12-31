// Le panneau « Scène » : ses objets, rangés les uns dans les autres.
import editor.editor;
import editor.look;
import editor.panels;
import physics;
import scene;

// Une ligne de la liste, et où poser les objets que l'on déplace.
private struct Row { entity: Entity; depth: int; }
private struct Drop { parent: Entity?; rank: int; }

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
        ui.scroll("objects", area(a.x + 6, a.y + 34, a.width - 10, a.height - 40), (rows.length + 1) * ROW + 30, (offset, b) => {
            let first = area(b.x, b.y - offset, b.width, ROW);
            sky(ed, first);
            for (let i, r in rows) {
                let place = area(b.x, first.y + (i + 1) * ROW, b.width, ROW);
                if (place.bottom() < b.y || place.y > b.bottom()) { continue; }
                row(ed, r, place);
            }
            let end = first.y + (rows.length + 1) * ROW;
            let rest = area(b.x, end, b.width, max(30, b.bottom() - end));
            if (ui.wasClicked(rest)) { ed.choose(null, false); }
            if (ui.wasRightClicked(rest)) { ed.askObject(ui.x, ui.y, null); }
            if (isMoving(ed) && rest.has(ui.x, ui.y)) { dropAt = Drop { parent: null, rank: ed.world.tops().length }; ui.rect(rest.atTop(2), Ink.Blue.color()); }
        });
        if (!isMoving(ed)) { return; }
        if (let d = dropAt) { if (ui.wasDropped()) { move(ed, d); } }
    }

    // L'objet que l'on déplace suit la souris, par-dessus les panneaux.
    method drag(ed: Editor) {
        if (!isMoving(ed)) { return; }
        let ui = ed.ui;
        let all = ed.chosen();
        let text = if (all.length == 1) all[0].name else "${all.length} objets";
        let b = area(ui.x + 12, ui.y + 6, ui.textWidth(text, SMALL) + 20, 24);
        ui.box(b, Ink.Hover.color(), 6);
        ui.centered(b, text, SMALL, Ink.Text.color());
    }

    private static method(bool) isMoving(ed: Editor) { return ed.ui.isDragging() && ed.ui.heldId().startsWith("object ") && !ed.isRunning() && ed.chosen().length > 0; }

    private method gather(e: Entity, depth: int, rows: Row[]) {
        if (e.isGone) { return; }
        rows.push(Row { entity: e, depth: depth });
        if (folded[e.id] ?? false) { return; }
        for (let c in e.children()) { gather(c, depth + 1, rows); }
    }

    // Ce qui est derrière une ligne : du bleu si elle est choisie.
    private static method ground(ui: Ui, a: Area, isOn: bool) {
        let b = area(a.x, a.y, a.width, a.height - 1);
        if (isOn) { ui.box(b, Ink.Chosen.color(), 6); ui.box(area(b.x, b.y + 5, 3, b.height - 10), Ink.Blue.color(), 1); }
        else if (ui.isOver(a) && !ui.isBusy()) { ui.box(b, Ink.Raised.color(), 6); }
    }

    // Le ciel se règle quand rien d'autre n'est choisi.
    private method sky(ed: Editor, a: Area) {
        let ui = ed.ui;
        ui.put("sky", a);
        ground(ui, a, ed.chosen().length == 0);
        ui.sign(Sign.Sky, a.x + 21, a.y + 4, 17, Ink.Sky.color());
        ui.label(area(a.x + 45, a.y, a.width - 50, a.height), "Ciel", NORMAL, Ink.Text.color());
        if (ui.wasClicked(a)) { ed.choose(null, false); }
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
            if (ui.mark(arrow, if (folded[e.id] ?? false) Sign.Right else Sign.Down, 12, Ink.Pale.color())) { folded[e.id] = !(folded[e.id] ?? false); return; }
        }
        let look = lookOf(e);
        ui.sign(look.sign, at + 15, a.y + 4, 17, look.ink.color());
        // À droite, ce dont il est fait en plus.
        var end = a.right() - 24;
        for (let s in extras(ed, e, look.sign)) { ui.sign(s, end, a.y + 6, 13, (if (isMine) Ink.Pale else Ink.Faint).color()); end -= 19; }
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
            if (ui.input.isDown(Key.Shift) && ed.chosen().length > 0) { ed.chooseTo(e); } else if (isMore || !isMine) { ed.choose(e, isMore); }
        }
        ui.hold("object ${e.id}", a);
        if (!isMoving(ed) || !a.has(ui.x, ui.y) || ed.chosen().any(c => c == e || e.isIn(c))) { return; }
        // Dans l'objet, ou entre deux.
        let part = (ui.y - a.y) / a.height;
        let line = (y: double) => ui.rect(area(at + 12, y - 1, a.right() - at - 12, 2), Ink.Blue.color());
        if (part < 0.28) { dropAt = Drop { parent: e.parent(), rank: ed.world.rankOf(e) }; line(a.y); }
        else if (part > 0.72 && e.children().length == 0) { dropAt = Drop { parent: e.parent(), rank: ed.world.rankOf(e) + 1 }; line(a.bottom()); }
        else { dropAt = Drop { parent: e, rank: e.children().length }; ui.frame(a, Ink.Blue.color(), 6); }
    }

    // Les autres composants d'un objet, par leur signe : ce que ne dit pas déjà celui qui est devant son nom.
    private static method(Sign[]) extras(ed: Editor, e: Entity, main: Sign) {
        let all: Sign[] = [];
        for (let p in e.all()) {
            let k = ed.guide.kinds[ed.world.kindOf(p)];
            let s = if (k == null || !k.isOurs) Sign.Code else signOf(k.name);
            if (s != main && !(s == Sign.Shape && e.get<Shape>() != null) && !all.contains(s)) { all.push(s); }
        }
        return all;
    }

    // Donne les objets choisis à porter à un autre, sans qu'ils bougent.
    private static method move(ed: Editor, d: Drop) {
        let all = ed.tops();
        let world = ed.world;
        ed.change("Ranger", "", () => {
            var rank = d.rank;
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

// Le signe d'un objet, et sa couleur, qui dit de quelle sorte il est.
struct Look { sign: Sign; ink: Ink; }
method(Look) lookOf(e: Entity) {
    if (e.get<Walker>() != null) { return Look { sign: Sign.Player, ink: Ink.Good }; }
    if (let l = e.get<Lamp>()) { return Look { sign: if (l.beam > 0) Sign.Spot else Sign.Lamp, ink: Ink.Yellow }; }
    if (e.get<Eye>() != null) { return Look { sign: Sign.Camera, ink: Ink.Violet }; }
    if (e.get<Figure>() != null) { return Look { sign: Sign.Model, ink: Ink.Red }; }
    if (let s = e.get<Shape>()) {
        return Look { sign: match (s.form) { Box => Sign.Cube; Ball => Sign.Ball; Tube => Sign.Tube; Cone => Sign.Cone; Plane => Sign.Plane; }, ink: Ink.Red };
    }
    if (e.children().length > 0) { return Look { sign: Sign.Folder, ink: Ink.Steel }; }
    return if (e.all().length > 0) Look { sign: Sign.Code, ink: Ink.Sky } else Look { sign: Sign.Empty, ink: Ink.Steel };
}

// Ceux des composants du moteur.
method(Sign) signOf(kind: string) {
    return match (kind) {
        "Shape" => Sign.Shape; "Figure" => Sign.Model; "Lamp" => Sign.Lamp; "Solid" => Sign.Solid; "Eye" => Sign.Camera; "Walker" => Sign.Player;
        else => Sign.Code;
    };
}
method(Ink) inkOf(kind: string) {
    return match (kind) {
        "Shape" => Ink.Blue; "Figure" => Ink.Red; "Lamp" => Ink.Yellow; "Solid" => Ink.Good; "Eye" => Ink.Violet; "Walker" => Ink.Good;
        else => Ink.Sky;
    };
}
