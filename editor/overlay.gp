// L'écran du joueur, quand on choisit un texte, un bouton ou un menu : ils se voient là où ils seront, et la souris les déplace et les agrandit.
import editor.editor;
import editor.look;
import editor.panels;
import platform.input;
import runtime.play;
import runtime.view;
import scene;
import ui;
import widgets;
import widgets.desk;
import widgets.options;

private let PACE = 10.0;                    // un pas, quand on avance par pas
private let LEAST = 4.0;                    // la plus petite taille que l'on donne à la souris
private let SIDES = [[-1, -1], [0, -1], [1, -1], [-1, 0], [1, 0], [-1, 1], [0, 1], [1, 1]];         // les poignées, autour de l'élément

// Un élément que l'on déplace ou que l'on agrandit, tel qu'il était au début.
private struct Start { entity: Entity; anchor: Anchor; x: double; y: double; rect: Rect; room: Rect; }

// L'élément d'écran de cet objet ; null s'il n'en a pas.
method(Widget?) widgetOf(e: Entity) { return e.get<Widget>(); }

// Ce que le monde de l'éditeur sait de ses écrans.
method(Desk?) deskOf(w: World) { return if (w.screens is Desk(d)) d else null; }

class Overlay {
    private var screen: Area = area(0, 0, 1, 1);        // celui du joueur, dans la fenêtre
    private var started: Start[] = [];
    private var hasMoved: bool = false;
    private let usual: World = World(Input { });            // ne sert qu'à porter les réglages du projet

    // Se montre-t-il ? Dès que ce que l'on a choisi est à l'écran, ou dans ce qui y est.
    static method(bool) isWanted(ed: Editor) {
        if (ed.isRunning() || ed.chosen().length == 0) { return false; }
        var e: Entity? = ed.chosen().last();
        while (e != null) { if (widgetOf(e) != null) { return true; } e = e.parent(); }
        return false;
    }

    // Un menu fermé ou un élément caché se montre quand on l'a choisi, ou ce qu'il porte.
    private static method(bool) isNear(ed: Editor, w: Widget) { let e = w.entity(); return ed.chosen().any(c => c == e || c.isIn(e)); }

    private method(double) scale() { return screen.width / HUD_WIDTH; }
    private method(Area) areaOf(r: Rect) { let s = scale(); return area(screen.x + r.x * s, screen.y + r.y * s, r.width * s, r.height * s); }

    method draw(ed: Editor, view: View, a: Area) {
        let ui = ed.ui;
        let desk = deskOf(ed.world) ?? return;
        let k = ed.screen.scale();
        desk.peek = w => isNear(ed, w);
        let s = max(0.05, min((a.width - 28) / HUD_WIDTH, (a.height - 76) / HUD_HEIGHT));
        screen = area(a.x + (a.width - HUD_WIDTH * s) / 2, a.y + 32 + (a.height - 76 - HUD_HEIGHT * s) / 2, HUD_WIDTH * s, HUD_HEIGHT * s);
        ui.put("screen", screen);
        let eyes = ed.world.every<Camera>();
        view.isEditing = false;
        if (eyes.length > 0) { view.draw(ed.world, eyes[0].view(), screen.x * k, screen.y * k, screen.width * k, screen.height * k); } else { ui.rect(screen, Color.Black); }
        ui.within(a, () => {
            ui.frame(screen.inner(-1), Ink.Line.color(), 0);
            ui.label(area(screen.x, screen.y - 26, screen.width, 22), "L'écran du joueur", SMALL, Ink.Pale.color());
            // Un écran d'options montre ce que dit le projet : c'est par là que le jeu commencera.
            usual.use(ed.options);
            let backs = ed.world.group<OptionWidget>().map(o => o.preview(usual));
            desk.paint(ed.world, hudOf(ui.front, view.files, screen.x * k, screen.y * k, screen.width * k, screen.height * k));
            for (let back in backs) { back(); }
            // Ce que le jeu dessine lui-même ne se voit pas ici : sa place, oui.
            for (let w in desk.shown()) { if (!isDrawn(ed, w)) { ui.frame(areaOf(w.rect()), Ink.Faint.color(), 2); } }
            touch(ed, desk, a);
            for (let e in ed.chosen()) { if (let w = widgetOf(e)) { outline(ed, w, ed.chosen().length == 1); } }
        });
        desk.peek = null;
        if (ed.chosen().length > 0) { Overlay.hint(ed, desk, a); }
    }

    private static method hint(ed: Editor, desk: Desk, a: Area) {
        let w = widgetOf(ed.chosen().last());
        let text = if (w != null && desk.isPlacedByHolder(w)) "« ${desk.holderOf(w)!.entity().name} » range ce qu'il porte : change l'ordre dans la liste des objets." else "Un clic à côté, ou Échap, revient à la scène.";
        ed.stage.say(ed.ui, a, text);
    }

    // Un groupe, ou l'élément d'un jeu dont l'éditeur n'a pas le code, ne montre rien.
    private static method(bool) isDrawn(ed: Editor, w: Widget) { return w is TextWidget || w is Picture || w is ProgressBar || w is Panel || w is Selectable; }

    private method outline(ed: Editor, w: Widget, isAlone: bool) {
        let b = areaOf(w.rect());
        ed.ui.put("widget ${w.entity().name}", b);
        ed.ui.frame(b.inner(-3), Ink.Blue.color(), 0);
        if (!isAlone) { return; }
        for (let d in SIDES) { if (hasGrip(b, d)) { ed.ui.box(gripOf(b, d), Color.White, 2); ed.ui.frame(gripOf(b, d), Ink.Blue.color(), 2); } }
    }
    // Un petit élément n'a que celles de ses coins, un peu au-dehors : il reste de quoi le lire et l'attraper.
    private static method(bool) hasGrip(b: Area, d: int[2]) { return d[0] != 0 && d[1] != 0 || (if (d[0] == 0) b.width else b.height) > 28; }
    private static method(Area) gripOf(b: Area, d: int[2]) { return area(b.x - 3 + (b.width + 6) * (d[0] + 1) / 2 - 4, b.y - 3 + (b.height + 6) * (d[1] + 1) / 2 - 4, 8, 8); }

    // --- À la souris ---

    private method touch(ed: Editor, desk: Desk, a: Area) {
        let ui = ed.ui;
        let only = if (ed.chosen().length == 1) widgetOf(ed.chosen()[0]) else null;
        if (only != null) {
            let b = areaOf(only.rect());
            for (let i, d in SIDES) {
                if (!hasGrip(b, d) && !ui.isHeld("widget side ${i}")) { continue; }
                let g = gripOf(b, d).inner(-2);
                let isMine = ui.hold("widget side ${i}", g);
                ui.put("widget side ${d[0]} ${d[1]}", g);
                if (isMine || ui.isOver(g) && !ui.isBusy()) { ui.show(if (d[1] == 0) Pointer.Across else if (d[0] == 0) Pointer.Down else Pointer.Move); }
                if (isMine) { drag(ed, desk, "Agrandir", (s, x, y) => stretched(ed, s, d, x, y)); return; }
            }
        }
        if (ui.wasClicked(a) && !ui.isBusy()) {
            let isMore = ui.input.isDown(Key.Control) || ui.input.isDown(Key.Shift);
            let found = under(ed, desk);
            if (found == null) { ed.choose(null, isMore); if (!isMore) { return; } }
            else if (isMore || !ed.isChosen(found)) { ed.choose(found, isMore); }
            hasMoved = false;
            started = [];
        }
        if (ui.hold("widget", a)) { drag(ed, desk, "Déplacer", (s, x, y) => moved(ed, s, x, y)); }
    }

    // L'élément qui est devant, sous la souris. Un groupe se choisit dans la liste des objets : il cacherait ce qu'il porte.
    private method(Entity?) under(ed: Editor, desk: Desk) {
        var found: Entity? = null;
        for (let w in desk.shown()) { if (!isGroup(ed, w) && areaOf(w.rect()).has(ed.ui.x, ed.ui.y)) { found = w.entity(); } }
        return found;
    }
    private static method(bool) isGroup(ed: Editor, w: Widget) { return w.entity().all().any(p => shown(p) == w && ed.world.kindOf(p) == "Widget"); }

    // Suit la souris : `act` dit ce qui change à un élément, quand elle est allée de tant.
    private method drag(ed: Editor, desk: Desk, what: string, act: (Start, double, double) => double[string]) {
        let ui = ed.ui;
        if (!ui.isDragging()) { started = []; hasMoved = false; return; }
        if (!hasMoved) {
            hasMoved = true;
            for (let e in ed.tops()) {
                let w = widgetOf(e) ?? continue;
                let holder = desk.holderOf(w);
                started.push(Start { entity: e, anchor: w.anchor, x: w.x, y: w.y, rect: w.rect(), room: if (holder == null) Rect { x: 0, y: 0, width: HUD_WIDTH, height: HUD_HEIGHT } else holder.rect() });
            }
            ed.touch(what);
            fromX = ui.x - ui.movedX;
            fromY = ui.y - ui.movedY;
        }
        let x = (ui.x - fromX) / scale();
        let y = (ui.y - fromY) / scale();
        ed.nudge(() => { for (let s in started) { set(ed, s.entity, act(s, x, y)); } });
    }
    private var fromX: double = 0;
    private var fromY: double = 0;

    // Un nombre rond ; ou un pas entier.
    private static method(double) neat(ed: Editor, x: double) {
        let step = if (ed.ui.input.isDown(Key.Control) != ed.isStepped) PACE else 1;
        return round(x / step) * step;
    }

    private static method(double[string]) moved(ed: Editor, s: Start, x: double, y: double) {
        let now: double[string] = [];
        let w = widgetOf(s.entity) ?? return now;
        if (deskOf(ed.world)!.isPlacedByHolder(w)) { return now; }
        // Ce qui prend toute la place d'un côté n'y bouge pas.
        if (w.width > 0 || s.rect.width < s.room.width - 2 * abs(s.x) - 0.01) { now["x"] = neat(ed, s.x + x); }
        if (w.height > 0 || s.rect.height < s.room.height - 2 * abs(s.y) - 0.01) { now["y"] = neat(ed, s.y + y); }
        return now;
    }

    // Le côté opposé ne bouge pas.
    private static method(double[string]) stretched(ed: Editor, s: Start, side: int[2], x: double, y: double) {
        let now: double[string] = [];
        let w = widgetOf(s.entity) ?? return now;
        let isFree = !deskOf(ed.world)!.isPlacedByHolder(w);
        if (side[0] != 0) {
            let size = max(LEAST, neat(ed, s.rect.width + x * side[0]));
            let left = if (side[0] > 0) s.rect.x else s.rect.x + s.rect.width - size;
            now["width"] = size;
            if (isFree) { now["x"] = tidy(left - s.room.x - (s.room.width - size) * acrossOf(s.anchor)); }
        }
        if (side[1] != 0) {
            let size = max(LEAST, neat(ed, s.rect.height + y * side[1]));
            let top = if (side[1] > 0) s.rect.y else s.rect.y + s.rect.height - size;
            now["height"] = size;
            if (isFree) { now["y"] = tidy(top - s.room.y - (s.room.height - size) * downOf(s.anchor)); }
        }
        return now;
    }
    private static method(double) tidy(x: double) { return round(x * 100) / 100.0; }

    // Écrit ces champs dans l'élément de cet objet, même si sa classe est du jeu.
    private static method set(ed: Editor, e: Entity, fields: double[string]) {
        if (fields.length == 0) { return; }
        for (let rank, p in e.all().copy()) {
            if (!(shown(p) is Widget)) { continue; }
            let data = ed.world.dataOf(p);
            for (let name, x in fields) { data.fields()[name] = Json.Double(x); }
            e.replace(rank, ed.world.read(ed.world.kindOf(p), data));
            return;
        }
    }
}

// Où va un élément que l'on accroche ailleurs : contre ce bord, avec la marge qu'il avait, ou au milieu.
method(double) offsetFor(old: double, from: double, to: double) {
    if (from == to) { return old; }
    if (to == 0.5) { return 0; }
    let margin = if (from == 0.5) 20 else abs(old);
    return if (to == 0) margin else -margin;
}

test "accrocher ailleurs garde la marge" {
    check(offsetFor(30, 0, 1) == -30 && offsetFor(-30, 1, 0) == 30 && offsetFor(30, 0, 0.5) == 0 && offsetFor(-300, 0.5, 0) == 20 && offsetFor(7, 0.5, 0.5) == 7);
}
