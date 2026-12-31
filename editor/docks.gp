// Les panneaux, rangés autour de la scène : à gauche, à droite et en bas. Chacun a son onglet, que l'on tire pour l'envoyer ailleurs ; et l'éditeur retient
// leur place.
import editor.look;
import editor.panels;
import platform.input;

enum Panel {
    Things, Settings, Files, Journal, Faults, Meter, Steps

    method(string) title() { return match (this) { Things => "Scène"; Settings => "Réglages"; Files => "Fichiers"; Journal => "Journal"; Faults => "Erreurs"; Meter => "Mesures"; Steps => "Pas à pas"; }; }
}
// Dans l'ordre où l'éditeur les a appris : un nouveau s'ajoute au bout.
let PANELS = [Panel.Things, Panel.Settings, Panel.Files, Panel.Journal, Panel.Faults, Panel.Meter, Panel.Steps];

enum Side { Left, Right, Bottom }

// Un côté : ses panneaux, celui que l'on voit, et sa largeur, ou sa hauteur.
struct Dock { side: Side; panels: Panel[]; shown: int; size: double; }

private method(Dock[]) usual() {
    return [Dock { side: Side.Left, panels: [Panel.Things], shown: 0, size: 268 }, Dock { side: Side.Right, panels: [Panel.Settings], shown: 0, size: 330 },
        Dock { side: Side.Bottom, panels: [Panel.Files, Panel.Journal, Panel.Faults, Panel.Steps, Panel.Meter], shown: 0, size: 222 }];
}

private let GAP = 6.0;                      // entre deux panneaux
let HEAD = 36.0;                            // la hauteur des onglets

// Où irait l'onglet que l'on tire : dans ce côté, à ce rang.
private struct Landing { side: int; rank: int; area: Area; }

class Docks {
    var centre: Area = area(0, 0, 0, 0);    // ce qui reste pour la scène
    var faults: int = 0;                    // combien d'erreurs montre l'onglet qui en parle
    private var docks: Dock[] = usual();
    private let areas: Area[] = [area(0, 0, 0, 0), area(0, 0, 0, 0), area(0, 0, 0, 0)];

    // --- Ce que l'on peut leur demander ---

    method(Dock[]) state() { return docks.copy(); }

    // Remet les panneaux comme ils étaient. Une liste à laquelle il manque un côté ne compte pas.
    // `known` : combien il y avait de panneaux ; les nouveaux prennent leur place habituelle.
    method restore(all: Dock[], known: int) {
        if (all.length != 3) { return; }
        docks = all.map(d => d with { panels: d.panels.copy() });
        for (let i, p in PANELS) { if (i >= known) { for (let k, d in usual()) { if (d.panels.contains(p)) { docks[k].panels.push(p); } } } }
    }
    method reset() { docks = usual(); }

    method(bool) isOpen(p: Panel) { return docks.any(d => d.panels.contains(p)); }
    // Est-il ouvert, et son onglet devant les autres ?
    method(bool) isSeen(p: Panel) { return docks.any(d => d.panels.length > 0 && d.panels[d.shown] == p); }

    // Le met devant ; s'il était fermé, il revient à sa place habituelle.
    method show(p: Panel) {
        if (!isOpen(p)) { for (let i, d in usual()) { if (d.panels.contains(p)) { docks[i].panels.push(p); } } }
        for (let i, d in docks) { if (let k = d.panels.indexOf(p)) { docks[i].shown = k; } }
    }

    method close(p: Panel) {
        for (let i, d in docks) {
            let k = d.panels.indexOf(p) ?? continue;
            d.panels.removeAt(k);
            docks[i].shown = max(0, min(if (d.shown > k) d.shown - 1 else d.shown, d.panels.length - 1));
        }
    }

    // `rank` compte les onglets de ce côté tels qu'on les voit, celui que l'on déplace compris.
    method move(p: Panel, side: Side, rank: int) {
        var at = rank;
        for (let d in docks) { if (d.side == side) { if (let k = d.panels.indexOf(p)) { if (k < at) { at--; } } } }
        close(p);
        for (let i, d in docks) { if (d.side == side) { d.panels.insert(max(0, min(at, d.panels.length)), p); } }
        show(p);
    }

    // --- Une image ---

    // Partage cette place : la droite va de haut en bas, et le bas passe sous la gauche et la scène.
    method arrange(a: Area) {
        docks[0].size = max(190, min(docks[0].size, a.width / 3));
        docks[1].size = max(250, min(docks[1].size, a.width / 2.5));
        docks[2].size = max(110, min(docks[2].size, a.height * 0.6));
        var rest = a;
        if (docks[1].panels.length > 0) { areas[1] = rest.atRight(docks[1].size); rest = rest.beforeRight(docks[1].size + GAP); }
        if (docks[2].panels.length > 0) { areas[2] = rest.atBottom(docks[2].size); rest = rest.aboveBottom(docks[2].size + GAP); }
        if (docks[0].panels.length > 0) { areas[0] = rest.atLeft(docks[0].size); rest = rest.afterLeft(docks[0].size + GAP); }
        centre = rest;
    }

    // Dessine les panneaux ouverts. `draw` reçoit chacun d'eux, sa place, et celle qui reste à droite de ses onglets.
    method draw(ui: Ui, draw: (Panel, Area, Area) => void) {
        borders(ui);
        for (let i, d in docks.copy()) {
            if (d.panels.length == 0) { continue; }
            let a = areas[i];
            ui.box(a, Ink.Panel.color(), 9);
            var x = a.x + 6;
            for (let k, p in d.panels.copy()) {
                let t = tab(ui, x, a.y + 5, if (p == Panel.Faults && faults > 0) "${p.title()} ${faults}" else p.title(), null, k == d.shown);
                ui.put("tab ${p.title()}", t);
                x = t.right() + 4;
                if (ui.hold("tab ${p.title()}", t)) { docks[i].shown = k; }
                if (ui.wasRightClicked(t)) { menu(ui, p); }
                if (ui.isOver(t) && k == d.shown && !ui.isBusy() && ui.mark(area(t.right() - 15, t.y + 6, 14, 14), Sign.Close, 9, Ink.Pale.color())) { close(p); return; }
            }
            let p = d.panels[docks[i].shown];
            ui.within(a, () => draw(p, a.belowTop(HEAD), area(x + 6, a.y + 5, a.right() - x - 14, 26)));
        }
    }

    // Un onglet, et sa place. Celui de devant a un fond.
    method(Area) tab(ui: Ui, x: double, y: double, name: string, sign: Sign?, isOn: bool) { return tab(ui, x, y, name, sign, isOn, 1000, false); }
    // `room` : sa plus grande largeur. `hasCross` garde la place d'une croix.
    method(Area) tab(ui: Ui, x: double, y: double, name: string, sign: Sign?, isOn: bool, room: double, hasCross: bool) {
        let face = if (isOn) Face.Bold else Face.Plain;
        let before = if (sign == null) 12.0 else 32.0;
        let a = area(x, y, min(room, before + ui.textWidth(name, NORMAL, face) + (if (hasCross) 26 else 14)), 26);
        ui.put("tab ${name}", a);
        let isHot = ui.isOver(a) && !ui.isBusy();
        if (isOn) { ui.box(a, Ink.Raised.color(), 6); } else if (isHot) { ui.box(a, Ink.Field.color(), 6); }
        if (isHot) { ui.show(Pointer.Hand); }
        if (let s = sign) { ui.sign(s, a.x + 9, a.y + 5, 16, (if (isOn) Ink.Blue else Ink.Faint).color()); }
        ui.label(a.afterLeft(before).beforeRight(if (hasCross) 20 else 0), name, NORMAL, (if (isOn) Ink.Text else Ink.Pale).color(), face);
        return a;
    }

    private method menu(ui: Ui, p: Panel) {
        let names = ["Mettre à gauche", "Mettre à droite", "Mettre en bas", "", "Fermer"];
        ui.menu(ui.x, ui.y, 170, names, -1, i => { if (i < 3) { move(p, docks[i].side, 99); } else { close(p); } });
    }

    // Entre deux panneaux, on tire pour agrandir l'un ou l'autre.
    private method borders(ui: Ui) {
        for (let i, d in docks.copy()) {
            if (d.panels.length == 0) { continue; }
            let a = areas[i];
            let edge = if (i == 0) area(a.right(), a.y, GAP, a.height) else if (i == 1) area(a.x - GAP, a.y, GAP, a.height) else area(a.x, a.y - GAP, a.width, GAP);
            ui.put("edge ${i}", edge);
            let isMine = ui.hold("edge ${i}", edge);
            if (!isMine && (!ui.isOver(edge) || ui.isBusy())) { continue; }
            ui.show(if (i == 2) Pointer.Down else Pointer.Across);
            ui.box(if (i == 2) area(edge.x + 9, edge.y + 2, edge.width - 18, 2) else area(edge.x + 2, edge.y + 9, 2, edge.height - 18), Ink.Blue.color(), 1);
            if (isMine) { docks[i].size += if (i == 0) ui.movedX else if (i == 1) -ui.movedX else -ui.movedY; }
        }
    }

    // --- Tirer un onglet ---

    // L'onglet que tient la souris, par-dessus tout le reste, et la place où il irait.
    method drag(ui: Ui) {
        if (!ui.isDragging()) { return; }
        let p = PANELS.copy().find(p => ui.heldId() == "tab ${p.title()}") ?? return;
        let to = target(ui, p);
        if (let s = to) {
            ui.box(s.area, rgb(92, 160, 255, 45), 9);
            ui.frame(s.area, Ink.Blue.color(), 9);
        }
        let w = ui.textWidth(p.title(), NORMAL, Face.Bold) + 24;
        let b = area(ui.x + 10, ui.y + 8, w, 26);
        ui.shadow(b);
        ui.box(b, Ink.Hover.color(), 6);
        ui.centered(b, p.title(), NORMAL, Ink.Text.color(), Face.Bold);
        if (!ui.wasDropped()) { return; }
        if (let s = to) { move(p, docks[s.side].side, s.rank); }
    }

    private method(Landing?) target(ui: Ui, p: Panel) {
        for (let i, d in docks) {
            let a = areas[i];
            if (d.panels.length == 0 || !a.has(ui.x, ui.y)) { continue; }
            if (ui.y > a.y + HEAD) { return if (d.panels.contains(p)) null else Landing { side: i, rank: d.panels.length, area: a }; }
            // Parmi les onglets : avant celui dont la souris n'a pas passé le milieu.
            var x = a.x + 6;
            for (let k, o in d.panels) {
                let w = ui.textWidth(o.title(), NORMAL, if (k == d.shown) Face.Bold else Face.Plain) + 26;
                if (ui.x < x + w / 2) { return Landing { side: i, rank: k, area: area(x - 3, a.y + 5, 2, 26) }; }
                x += w + 4;
            }
            return Landing { side: i, rank: d.panels.length, area: area(x - 3, a.y + 5, 2, 26) };
        }
        // Un côté vide se rouvre quand on approche du bord de la scène.
        let c = centre;
        if (!c.has(ui.x, ui.y)) { return null; }
        if (docks[2].panels.length == 0 && ui.y > c.bottom() - c.height / 4) { return Landing { side: 2, rank: 0, area: c.atBottom(min(docks[2].size, c.height / 2)) }; }
        if (docks[0].panels.length == 0 && ui.x < c.x + c.width / 4) { return Landing { side: 0, rank: 0, area: c.atLeft(min(docks[0].size, c.width / 2)) }; }
        if (docks[1].panels.length == 0 && ui.x > c.right() - c.width / 4) { return Landing { side: 1, rank: 0, area: c.atRight(min(docks[1].size, c.width / 2)) }; }
        return null;
    }
}

test "les panneaux se partagent la fenêtre, changent de côté, se ferment et reviennent" {
    let d = Docks { };
    d.arrange(area(6, 44, 1428, 790));
    check(d.centre == area(280, 44, 818, 562));
    d.move(Panel.Journal, Side.Right, 0);
    check(d.isSeen(Panel.Journal) && !d.isSeen(Panel.Settings) && d.isSeen(Panel.Files));
    // Tirer un onglet derrière son voisin, dans le même côté.
    d.move(Panel.Journal, Side.Right, 2);
    check(d.state()[1].panels == [Panel.Settings, Panel.Journal]);
    // Un côté vide laisse sa place à la scène.
    d.close(Panel.Things);
    for (let p in [Panel.Files, Panel.Faults, Panel.Steps, Panel.Meter]) { d.close(p); }
    d.arrange(area(6, 44, 1428, 790));
    check(d.centre == area(6, 44, 1092, 790) && !d.isOpen(Panel.Things));
    d.show(Panel.Things);
    check(d.isSeen(Panel.Things) && d.state()[0].panels == [Panel.Things]);
    let again = Docks { };
    again.restore(d.state(), PANELS.length);
    check(again.state() == d.state());
    d.reset();
    check(d.isSeen(Panel.Files) && !d.isSeen(Panel.Journal));
    // Un éditeur plus récent a des panneaux que l'on n'avait pas : ils arrivent à leur place.
    d.close(Panel.Faults);
    d.close(Panel.Meter);
    again.restore(d.state(), 4);
    check(again.isOpen(Panel.Faults) && again.isOpen(Panel.Meter));
    again.restore(d.state(), PANELS.length);
    check(!again.isOpen(Panel.Faults));
}
