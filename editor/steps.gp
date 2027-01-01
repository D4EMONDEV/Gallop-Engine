// Le panneau « Pas à pas » : quand le jeu s'est arrêté dans son code, par où il est passé, et ce que valent les noms. Sinon, les points où il s'arrêtera.
import editor.code.page;
import editor.code.tracker;
import editor.editor;
import editor.look;
import editor.panels;
import platform.input;

private let TALL = 23.0;                    // une ligne

class Steps {
    private var isAdding: bool = false;     // on écrit une expression à surveiller

    method draw(ed: Editor, a: Area) {
        let t = ed.codes.tracker;
        let b = area(a.x + 8, a.y, a.width - 14, a.height - 8);
        if (t.isShown()) { halted(ed, t, b); } else { waiting(ed, t, b); }
    }

    // --- Le jeu est arrêté ---

    private method halted(ed: Editor, t: Tracker, a: Area) {
        let ui = ed.ui;
        let wide = min(138, (a.width - 24) / 4);
        let button = (i: int, s: Sign, name: string, help: string) => {
            let b = area(a.x + i * (wide + 8), a.y, wide, 26);
            ui.explain(b, help);
            return ui.button(b, s, name);
        };
        if (button(0, Sign.Play, "Continuer", "Jusqu'au prochain point d'arrêt (F5)")) { ed.resumeGame(); }
        if (button(1, Sign.Next, "Ligne suivante", "Sans entrer dans ce qu'appelle cette ligne (F10)")) { t.over(); }
        if (button(2, Sign.Into, "Entrer", "Dans la méthode du jeu qu'appelle cette ligne (F11)")) { t.into(); }
        if (button(3, Sign.Out, "Sortir", "Finir cette méthode, et revenir à qui l'appelle (Maj F11)")) { t.out(); }
        let right = area(a.x + 4 * (wide + 8) + 6, a.y, a.width - 4 * (wide + 8) - 6, 26);
        if (t.fault != "") {
            ui.sign(Sign.Wrong, right.x, right.y + 5, 16, Ink.Bad.color());
            ui.label(right.afterLeft(24), t.fault, NORMAL, Ink.Bad.color());
            ui.explain(right, t.fault);
        }
        let rest = a.belowTop(34);
        let left = rest.atLeft(min(380, a.width * 0.4));
        ui.label(left.atTop(18).afterLeft(4), "Appels", SMALL, Ink.Faint.color());
        ui.scroll("calls", left.belowTop(20), t.calls.length * TALL, (offset, b) => calls(ed, t, offset, b));
        ui.rect(area(left.right() + 6, rest.y, 1, rest.height), Ink.Line.color());
        let v = rest.afterLeft(left.width + 14);
        ui.label(v.atTop(18).afterLeft(4), "Valeurs", SMALL, Ink.Faint.color());
        values(ed, t, v.belowTop(20));
    }

    private method calls(ed: Editor, t: Tracker, offset: double, b: Area) {
        let ui = ed.ui;
        for (let i, c in t.calls) {
            let r = area(b.x, b.y + i * TALL - offset, b.width, TALL);
            if (r.bottom() < b.y || r.y > b.bottom()) { continue; }
            ui.put("call ${c.name}", r);
            if (i == t.call) { ui.box(r, Ink.Chosen.color(), 5); } else if (ui.isOver(r) && !ui.isBusy()) { ui.box(r, Ink.Raised.color(), 5); }
            if (ui.isOver(r)) { ui.show(Pointer.Hand); }
            // Ce qui n'est pas du jeu se lit en plus pâle.
            let where = if (c.isOurs) "${c.path}:${c.line + 1}" else if (c.path.startsWith("packages/")) c.path.split("/")[1] else "moteur";
            let w = ui.textWidth(where, SMALL, Face.Code);
            ui.label(area(r.x + 10, r.y, r.width - w - 26, TALL), c.name, SMALL + 0.5, (if (c.isOurs) Ink.Text else Ink.Faint).color(), Face.Code);
            ui.label(area(r.right() - w - 8, r.y, w + 1, TALL), where, SMALL, (if (c.isOurs) Ink.Pale else Ink.Faint).color(), Face.Code);
            if (ui.wasClicked(r) && t.isHalted()) { t.pick(i); ed.see(c); return; }
        }
    }

    // Une ligne de la liste : une valeur, la suite d'un long tableau, ou une expression que l'on surveille.
    private static method gather(all: Value[], depth: int, rows: Row[]) {
        for (let v in all) {
            rows.push(Row { value: v, depth: depth });
            if (!v.isOpen) { continue; }
            gather(v.parts, depth + 1, rows);
            if (v.parts.length > 0 && v.count > v.parts.length) { rows.push(Row { value: v, depth: depth + 1, isMore: true }); }
        }
    }

    private method values(ed: Editor, t: Tracker, a: Area) {
        let ui = ed.ui;
        let rows: Row[] = [];
        gather(t.values, 0, rows);
        for (let i, e in t.extras) {
            let from = rows.length;
            if (let v = e) { gather([v], 0, rows); } else { rows.push(Row { value: Value(t.watched[i], "", "", "", 0, 0), depth: 0, isLost: true }); }
            rows[from].watch = i;
        }
        let names = min(220, a.width * 0.36);
        let types = min(130, a.width * 0.2);
        ui.scroll("values", a, (rows.length + 1) * TALL + 4, (offset, b) => {
            for (let i, r in rows) {
                let place = area(b.x, b.y + i * TALL - offset, b.width, TALL);
                if (place.bottom() < b.y || place.y > b.bottom()) { continue; }
                row(ed, t, r, place, names, types);
            }
            let last = area(b.x, b.y + rows.length * TALL - offset, b.width, TALL);
            if (isAdding) {
                ui.field("watch", area(last.x + 4, last.y + 1, min(300, last.width - 8), TALL), "", "entity().position.y", s => { isAdding = false; if (s.trim() != "") { t.watchFor(s.trim()); } });
                if (ui.input.wasPressed(Key.Escape)) { isAdding = false; }
                return;
            }
            let add = area(last.x + 4, last.y, 170, TALL);
            ui.put("Surveiller", add);
            let isHot = ui.isOver(add) && !ui.isBusy();
            ui.sign(Sign.Plus, add.x + 1, add.y + 5, 13, (if (isHot) Ink.Text else Ink.Faint).color());
            ui.label(add.afterLeft(20), "Surveiller autre chose", SMALL, (if (isHot) Ink.Text else Ink.Faint).color());
            if (isHot) { ui.show(Pointer.Hand); }
            if (ui.wasClicked(add)) { isAdding = true; ui.focus("watch"); }
        });
    }

    private method row(ed: Editor, t: Tracker, r: Row, a: Area, names: double, types: double) {
        let ui = ed.ui;
        let v = r.value;
        let x = a.x + 6 + r.depth * 16;
        let isHot = ui.isOver(a) && !ui.isBusy();
        if (isHot) { ui.box(a, Ink.Raised.color(), 5); }
        if (r.isMore) {
            ui.label(a.afterLeft(x - a.x + 18), "encore ${v.count - v.parts.length}, sur ${v.count}", SMALL, Ink.Blue.color());
            if (isHot) { ui.show(Pointer.Hand); }
            if (ui.wasClicked(a)) { t.more(v); }
            return;
        }
        ui.put("value ${v.name}", a);
        if (v.code != 0) { ui.sign(if (v.isOpen) Sign.Down else Sign.Right, x, a.y + 5, 13, Ink.Pale.color()); }
        ui.label(area(x + 18, a.y, max(20, names - (x - a.x) - 22), TALL), v.name, SMALL + 0.5, (if (r.isLost) Ink.Faint else if (r.watch >= 0) Ink.Blue else Ink.Text).color(), Face.Code);
        ui.label(area(a.x + names, a.y, types - 8, TALL), v.type, SMALL + 0.5, Ink.Steel.color(), Face.Code);
        let room = area(a.x + names + types, a.y, a.width - names - types - (if (r.watch >= 0) 24 else 6), TALL);
        // Ce qui a changé depuis l'arrêt d'avant ressort.
        if (v.isNew && !v.isOpen) { ui.box(area(room.x - 7, a.y + 2, min(room.width + 7, ui.textWidth(v.brief(), SMALL + 0.5, Face.Code) + 14), TALL - 4), Ink.Chosen.color(), 8); }
        let isPlain = v.code == 0 && !v.type.startsWith("string") && v.type != "char";
        ui.label(room, if (r.isLost) "ne se lit pas ici" else if (v.isOpen && !v.type.endsWith("]")) "" else v.brief(), SMALL + 0.5, (if (r.isLost) Ink.Faint else if (v.isNew) Ink.Blue else if (isPlain) Ink.Yellow else Ink.Pale).color(), Face.Code);
        if (r.watch >= 0 && ui.mark(area(a.right() - 21, a.y + 3, 17, 17), Sign.Close, 10, Ink.Faint.color())) { t.unwatch(r.watch); return; }
        if (isHot && v.code != 0) { ui.show(Pointer.Hand); }
        if (v.code != 0 && ui.wasClicked(a)) { t.fold(v); }
        if (v.text.length > 30 || v.brief() != v.text) { ui.explain(room, if (v.text.length > 160) v.text.substring(0, 160) + "…" else v.text); }
    }

    // --- Le jeu tourne, ou n'est pas lancé ---

    private method waiting(ed: Editor, t: Tracker, a: Area) {
        let ui = ed.ui;
        let isOn = ed.isRunning();
        let silence = ed.play?.silence();
        let words = if (!isOn) "Le jeu s'arrêtera à ces points." else if (!t.isOn()) "Ce jeu a été lancé sans pas à pas." else if (silence != null) "Le jeu ne répond plus." else "Le jeu tourne, jusqu'au prochain point.";
        let b = area(a.x, a.y, 190, 26);
        if (isOn && t.isOn()) {
            // Un jeu qui répond attend l'image suivante : il n'y a rien à y voir. Un jeu pris dans une boucle, si.
            if (ui.button(b, "Voir où il en est", silence != null, silence != null)) { t.halt(); }
        } else if (ui.button(b, if (isOn) "Relancer pas à pas" else "Jouer pas à pas", false, !ed.isWaitingToPlay())) { ed.launchSteps(); }
        if (t.stops.length == 0) {
            let c = a.belowTop(34);
            ui.centered(area(c.x, c.y + c.height / 2 - 24, c.width, 22), "Clique devant le numéro d'une ligne de code : un point rouge s'y pose, et le jeu s'y arrête.", NORMAL, Ink.Pale.color());
            ui.centered(area(c.x, c.y + c.height / 2, c.width, 22), "Tu vois alors ce que vaut chaque nom, et tu avances ligne par ligne.", NORMAL, Ink.Faint.color());
            return;
        }
        ui.label(area(b.right() + 14, a.y, a.width - 204, 26), words, NORMAL, Ink.Pale.color());
        ui.scroll("stops", a.belowTop(34), t.stops.length * 27, (offset, c) => {
            for (let i, s in t.stops.copy()) { if (point(ed, t, s, area(c.x, c.y + i * 27 - offset, c.width, 26))) { return; } }
        });
    }

    // Un point de la liste ; vrai s'il vient de partir.
    private method(bool) point(ed: Editor, t: Tracker, s: Stop, a: Area) {
        let ui = ed.ui;
        let place = "${s.path}:${s.line + 1}";
        ui.put("stop ${place}", a);
        let isHot = ui.isOver(a) && !ui.isBusy();
        ui.box(a, (if (isHot) Ink.Raised else Ink.Field).color(), 6);
        let check = area(a.x + 8, a.y + 5, 16, 16);
        if (ui.check(check, s.isOn)) { s.isOn = !s.isOn; t.place(s.path); return false; }
        Page.dot(ui, a.x + 38, a.y + 13, s);
        ui.label(area(a.x + 52, a.y, 180, a.height), place, SMALL, Ink.Blue.color(), Face.Code);
        let more = if (s.problem != "") s.problem else if (s.words != "") "écrit « ${s.words} »" else if (s.condition != "") "si ${s.condition}" else "";
        let w = min(a.width * 0.45, ui.textWidth(more, SMALL));
        let code = area(a.x + 240, a.y, a.width - 240 - w - 44, a.height);
        ui.within(code, () => Page.line(ui, code.x, a.y + 6, s.text, SMALL));
        ui.label(area(a.right() - w - 32, a.y, w + 1, a.height), more, SMALL, (if (s.problem != "") Ink.Yellow else Ink.Pale).color());
        if (ui.mark(area(a.right() - 23, a.y + 5, 17, 17), Sign.Close, 10, Ink.Faint.color())) { t.remove(s); return true; }
        if (isHot && !ui.isOver(check)) { ui.show(Pointer.Hand); if (ui.wasClicked(a)) { ed.edit(s.path, s.line + 1); } }
        if (ui.wasRightClicked(a)) { ed.askStop(s, ui.x, ui.y); }
        return false;
    }
}

private struct Row { value: Value; depth: int; isMore: bool = false; isLost: bool = false; watch: int = -1; }
