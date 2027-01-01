// Où sont les éléments d'écran, lequel est devant, et ce que leur font la souris, le clavier et la manette.
//
// Ils se placent au moment où ils se dessinent ; un clic, au pas de jeu suivant, tombe donc sur ce que le joueur a vu.
import platform.controls;
import platform.input;
import scene;
import ui;
import widgets;
import widgets.options;

private let WAIT = 0.4;                     // une direction que l'on tient avance d'un cran, attend,
private let AGAIN = 0.12;                   // puis recommence

// Un élément, celui qui le porte, et le menu dont il fait partie.
private class Node {
    let part: Widget;
    weak var holder: Node?;
    let children: Node[] = [];
    let menu: Menu?;                        // le plus proche ; lui-même, si c'en est un
    var isSeen: bool = false;
}

class Desk implements Screens {
    var peek: ((Widget) => bool)? = null;   // ce que l'éditeur montre quand même : un menu fermé, un élément éteint
    private var nodes: Node[] = [];         // chacun après celui qui le porte
    private var known: int = -1;
    private var open: Menu[] = [];          // les menus ouverts, le dernier devant
    private var scale: double = 1;          // ceux du dernier Hud
    private var fromX: double = 0;
    private var fromY: double = 0;
    private var mouseX: double = -1;
    private var mouseY: double = -1;
    private var isByMouse: bool = true;     // sinon, au clavier ou à la manette
    private var focus: Selectable? = null;  // celui que l'on choisirait,
    private var held: Selectable? = null;   // celui que la souris enfonce,
    private var taken: Selectable? = null;  // et celui qui garde tout pour lui : une liste ouverte, un champ où l'on écrit
    private let late: OptionWidget[] = [];  // ceux dont le nouveau choix n'est pas encore gardé
    private var left: double = 0;           // avant de répéter une direction

    // --- Qui porte qui ---

    private method refresh(world: World) {
        if (world.changes == known) { return; }
        known = world.changes;
        nodes = [];
        let of: Node[int] = [];
        for (let w in world.group<Widget>()) {
            let e = w.entity();
            var holder: Node? = null;
            if (let first = of[e.id]) { holder = first.holder; } else {
                var p = e.parent();
                while (p != null && holder == null) { holder = of[p.id]; p = p.parent(); }
            }
            let n = Node { part: w, holder: holder, menu: if (w is Menu(m)) m else holder?.menu };
            holder?.children.push(n);
            if (of[e.id] == null) { of[e.id] = n; }
            nodes.push(n);
        }
    }

    private method(bool) isPeeked(w: Widget) { return if (let p = peek) p(w) else false; }
    // Se montre-t-il, si celui qui le porte se montre ?
    private method(bool) isOn(w: Widget) { return w.isPlaying() && (if (w is Menu(m)) m.isOpen else true) || isPeeked(w); }
    private method(bool) isShown(n: Node) {
        var at: Node? = n;
        while (at != null) { if (!isOn(at.part)) { return false; } at = at.holder; }
        return true;
    }

    // Les menus ouverts, dans l'ordre où ils se sont ouverts.
    private method track() {
        let now: Menu[] = [];
        for (let n in nodes) { if (n.part is Menu(m)) { if (isShown(n)) { now.push(m); } } }
        open = open.filter(m => now.contains(m));
        for (let m in now) { if (!open.contains(m)) { open.push(m); } }
    }
    private method(Menu?) front() { return if (open.length > 0) open.last() else null; }

    // --- Se placer et se dessiner ---

    private method lay(world: World, hud: Hud) {
        refresh(world);
        let whole = Rect { x: 0, y: 0, width: hud.width, height: hud.height };
        for (let n in nodes) {
            let h = n.holder;
            n.isSeen = isOn(n.part) && (h == null || h.isSeen);
            if (!n.isSeen) { continue; }
            if (!isArranged(n)) { n.part.settle(hud, if (h == null) whole else h.part.rect()); }
            if (n.part is Panel(p)) { if (p.layout != Layout.None) { arrange(n, p, hud); } }
        }
    }

    // Est-ce son panneau qui le place ? Un menu, lui, ne se range jamais.
    private method(bool) isArranged(n: Node) { return !(n.part is Menu) && (if (n.holder?.part is Panel(p)) p.layout != Layout.None else false); }

    // Range ce que porte ce panneau. Ce qui n'a pas de taille se partage la place qui reste.
    private method arrange(n: Node, p: Panel, hud: Hud) {
        let all = n.children.filter(c => isOn(c.part) && !(c.part is Menu));
        if (all.length == 0) { return; }
        let r = p.rect();
        let box = Rect { x: r.x + p.padding, y: r.y + p.padding, width: max(0, r.width - 2 * p.padding), height: max(0, r.height - 2 * p.padding) };
        let isColumn = p.layout == Layout.Column;
        let long = if (isColumn) 1 else 0;                          // le sens où ils se suivent,
        let wide = 1 - long;                                        // et l'autre
        let room = [box.width, box.height];
        let sizes = all.map(c => c.part.measured(hud));
        let fillers = sizes.filter(s => s[long] <= 0).length;
        let free = max(0, room[long] - sizes.map(s => s[long]).sum() - p.gap * (all.length - 1));
        var at = if (fillers == 0 && p.isCentered) free / 2 else 0;
        for (let i, c in all) {
            let size = if (sizes[i][long] > 0) sizes[i][long] else free / fillers;
            let other = if (sizes[i][wide] > 0) sizes[i][wide] else room[wide];
            let side = (room[wide] - other) * (if (isColumn) acrossOf(c.part.anchor) else downOf(c.part.anchor));
            c.part.settle(if (isColumn) Rect { x: box.x + side, y: box.y + at, width: other, height: size } else Rect { x: box.x + at, y: box.y + side, width: size, height: other });
            at += size + p.gap;
        }
    }

    method paint(world: World, hud: Hud) {
        scale = hud.scale;
        fromX = hud.fromX;
        fromY = hud.fromY;
        lay(world, hud);
        track();
        for (let n in nodes) { if (n.isSeen && n.menu == null) { n.part.paint(hud); } }
        for (let m in open) { for (let n in nodes) { if (n.isSeen && n.menu == m) { n.part.paint(hud); } } }
        if (taken is Dropdown(d)) { d.paintList(hud); }
    }

    // Ce qui se voit, chacun devant ceux d'avant : pour l'éditeur.
    method(Widget[]) shown() {
        let all = nodes.filter(n => n.isSeen && n.menu == null).map(n => n.part);
        for (let m in open) { all.pushAll(nodes.filter(n => n.isSeen && n.menu == m).map(n => n.part)); }
        return all;
    }
    // Celui qui porte cet élément, et si c'est lui qui le place.
    method(Widget?) holderOf(w: Widget) { return nodes.find(n => n.part == w)?.holder?.part; }
    method(bool) isPlacedByHolder(w: Widget) { return if (let n = nodes.find(n => n.part == w)) isArranged(n) else false; }

    // --- Choisir ---

    // Ce qui marche, parmi ce que l'on choisit : ce qui est dans le menu de devant, s'il y en a un.
    private method(Selectable[]) choices() {
        let m = front();
        let all: Selectable[] = [];
        for (let n in nodes) { if (n.part is Selectable(s)) { if (s.isEnabled && (m == null || n.menu == m) && isShown(n)) { all.push(s); } } }
        return all;
    }

    method(bool) stopsGame() { return nodes.any(n => (if (n.part is Menu(m)) m.pausesGame else false) && isShown(n)); }
    method(bool) hasButtons() { return nodes.any(n => n.part is Selectable && isShown(n)); }
    method(Pointer) pointer() { return if (isByMouse) (taken ?? focus)?.pointer() ?? Pointer.Arrow else Pointer.Arrow; }
    method(bool) isTyping() { return taken?.isWriting() ?? false; }
    method(bool) keepsEscape() {
        for (let n in nodes) {
            if (n.part is Selectable) { if (isShown(n)) { return true; } continue; }
            if (n.part is Menu(m)) { if (m.isPlaying() && m.control != "" && m.world().input.bound(m.control).contains("Escape")) { return true; } }
        }
        return false;
    }

    method step(world: World, seconds: double) {
        refresh(world);
        let wasTyping = isTyping();
        for (let n in nodes) { if (n.part is OptionWidget(o)) { o.live(world, seconds); } }
        if (nodes.length > 0) { listen(world, seconds); } else { focus = null; held = null; taken = null; }
        for (let n in nodes) { if (n.part is OptionWidget(o)) { if (o.isLate() && !late.contains(o)) { late.push(o); } } }
        for (let o in late.copy()) { if (o.keepLater(world, seconds)) { late.removeAt(late.indexOf(o)!); } }
        // La touche qui finit un champ est encore une lettre : Échap ne ferme pas aussi le menu.
        world.input.isTyping = wasTyping || isTyping();
    }

    private method listen(world: World, seconds: double) {
        track();
        let input = world.input;
        if (taken == null && leaf(input)) { track(); }
        let all = choices();
        if (let f = focus) { if (!all.contains(f)) { focus = null; } }
        if (let h = held) { if (!all.contains(h)) { held = null; } }
        if (let t = taken) { if (!all.contains(t)) { t.abandon(); taken = null; } }
        let x = (input.mouseX - fromX) / scale;
        let y = (input.mouseY - fromY) / scale;
        let hasClicked = input.wasClicked(MouseButton.Left);
        if (x != mouseX || y != mouseY || hasClicked) { isByMouse = true; }
        mouseX = x;
        mouseY = y;
        if (input.pressed()?.startsWith("Pad ") ?? false) { isByMouse = false; }
        let way = if (all.length > 0) direction(input, seconds) else null;
        if (way != null) { isByMouse = false; }
        if (let t = taken) {
            let isUsed = t.capture(input, x, y, way, isByMouse);
            focus = t;
            if (!t.isCapturing()) {
                taken = null;
                // Tab passe au suivant, et y écrit si c'est un champ.
                if (t.isField() && input.wasPressed(Key.Tab)) {
                    isByMouse = false;
                    focus = all[((all.indexOf(t) ?? 0) + (if (input.isDown(Key.Shift)) all.length - 1 else 1)) % all.length];
                    if (focus!.isField()) { focus!.pick(); taken = focus; }
                }
            }
            if (isUsed) { lightUp(); return; }
        } else if (way != null) {
            if (focus == null) { focus = all[0]; } else if (way[0] == 0 || !focus!.nudge(int(way[0]))) { focus = next(all, focus!, way); }
        }
        var chosen: Selectable? = null;
        if (isByMouse) {
            focus = null;
            for (let b in all) { if (b.rect().has(x, y)) { focus = b; } }
            if (hasClicked) { held = focus; }
            if (let h = held) {
                if (h.keepsMouse()) { focus = h; }
                h.grab(x, y, hasClicked);
                if (h.isCapturing()) { taken = h; held = null; }
            }
            if (input.wasReleased(MouseButton.Left)) { if (held != null && held == focus) { chosen = held; } held = null; }
        } else {
            held = null;
            if (focus == null && all.length > 0) { focus = all[0]; }
            if (focus != null && input.wasPressed("Valider")) { chosen = focus; }
        }
        lightUp();
        if (let c = chosen) {
            if (c is Button(b)) { press(world, b); return; }
            c.pick();
            if (c.isCapturing()) { taken = c; }
        }
    }
    private method lightUp() { for (let n in nodes) { if (n.part is Selectable(s)) { s.light(s == focus, s == held && s == focus, s == focus && !isByMouse && s != taken); } } }

    // Ouvre ou ferme un menu, si sa commande vient d'être donnée. Vrai s'il l'a fait.
    private method(bool) leaf(input: Input) {
        if (let m = front()) {
            if (m.canLeave() && (input.wasPressed("Retour") || m.control != "" && input.wasPressed(m.control))) { m.close(); return true; }
            // Un menu dans un autre s'ouvre par un bouton ; et devant un menu ouvert, sa commande n'en ouvre pas un second.
            return false;
        }
        for (let n in nodes) {
            if (!(n.part is Menu)) { continue; }
            if (n.part is Menu(m)) {
                if (m.control == "" || m.isOpen || !m.isPlaying() || !input.wasPressed(m.control)) { continue; }
                if (let h = n.holder) { if (!isShown(h)) { continue; } }
                m.open();
                return true;
            }
        }
        return false;
    }

    private method press(world: World, b: Button) {
        let menu = nodes.find(n => n.part == b)?.menu;
        b.clicked.send();
        match (b.action) {
            None => { }
            LoadScene => { if (b.scene == "") { world.say("Le bouton « ${b.text} » n'a pas de scène à ouvrir"); } else { world.loadScene(b.scene); } }
            Restart => world.restart();
            CloseMenu => { if (menu == null) { world.say("Le bouton « ${b.text} » n'est dans aucun menu à fermer"); } else { menu.close(); } }
            Quit => world.quit();
        }
    }

    // La direction que l'on donne : [1, 0] vers la droite, [0, 1] vers le bas ; null si aucune.
    private method(double[]?) direction(input: Input, seconds: double) {
        let names = [BACK, AHEAD, RIGHT, LEFT];
        let ways = [[0.0, 1.0], [0.0, -1.0], [1.0, 0.0], [-1.0, 0.0]];
        for (let i, name in names) { if (input.wasPressed(name)) { left = WAIT; return ways[i]; } }
        for (let i, name in names) {
            if (!input.isDown(name)) { continue; }
            left -= seconds;
            if (left > 0) { return null; }
            left = AGAIN;
            return ways[i];
        }
        return null;
    }

    // Le plus proche dans cette direction ; au bout, on revient de l'autre côté.
    private static method(Selectable) next(all: Selectable[], from: Selectable, way: double[]) {
        var best = from;
        var least = 1e300;
        var back = from;
        var farthest = 1e300;
        let here = middle(from);
        for (let b in all) {
            if (b == from) { continue; }
            let to = middle(b);
            let along = (to[0] - here[0]) * way[0] + (to[1] - here[1]) * way[1];
            let aside = abs((to[0] - here[0]) * way[1]) + abs((to[1] - here[1]) * way[0]);
            if (along > 1 && along + 3 * aside < least) { least = along + 3 * aside; best = b; }
            if (along < -1 && aside < 1 && along < farthest) { farthest = along; back = b; }
        }
        return if (best == from) back else best;
    }
    private static method(double[]) middle(b: Selectable) { let r = b.rect(); return [r.x + r.width / 2, r.y + r.height / 2]; }
}
