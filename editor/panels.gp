// Les panneaux de l'éditeur, par-dessus la 3D : boutons, champs, nombres que l'on fait glisser, listes, menus, couleurs.
//
// Tout se redessine à chaque image, et répond aussitôt. Un élément qui garde quelque chose d'une image à l'autre a un nom, `id`.
// Les longueurs sont en pixels ordinaires : sur un écran très fin, tout s'agrandit de lui-même.
import platform.input;
import platform.screen;
import render.front;

// --- Les couleurs : l'acier, et l'orange de la forge ---

enum Ink {
    Back, Panel, Raised, Hover, Line, Text, Pale, Faint, Hot, HotDark, Good, Bad, Field

    method(Color) color() {
        return match (this) {
            Back => rgb(17, 19, 23); Panel => rgb(28, 31, 37); Raised => rgb(42, 46, 54); Hover => rgb(56, 61, 71); Line => rgb(11, 12, 15);
            Text => rgb(224, 227, 232); Pale => rgb(150, 157, 169); Faint => rgb(96, 102, 114); Hot => rgb(238, 138, 58); HotDark => rgb(106, 66, 36);
            Good => rgb(126, 200, 130); Bad => rgb(240, 110, 98); Field => rgb(18, 20, 24);
        };
    }
}

let SMALL = 12.0;                           // les tailles du texte
let NORMAL = 13.0;
let ROW = 24.0;                             // la hauteur d'une ligne

struct Area {
    x: double; y: double; width: double; height: double;

    method(double) right() { return x + width; }
    method(double) bottom() { return y + height; }
    method(bool) has(px: double, py: double) { return px >= x && py >= y && px < x + width && py < y + height; }
    method(Area) inner(margin: double) { return area(x + margin, y + margin, width - margin * 2, height - margin * 2); }

    // Un morceau pris d'un côté, et ce qui reste une fois ce morceau retiré.
    method(Area) atTop(size: double) { return area(x, y, width, size); }
    method(Area) atBottom(size: double) { return area(x, y + height - size, width, size); }
    method(Area) atLeft(size: double) { return area(x, y, size, height); }
    method(Area) atRight(size: double) { return area(x + width - size, y, size, height); }
    method(Area) belowTop(size: double) { return area(x, y + size, width, max(0, height - size)); }
    method(Area) aboveBottom(size: double) { return area(x, y, width, max(0, height - size)); }
    method(Area) afterLeft(size: double) { return area(x + size, y, max(0, width - size), height); }
    method(Area) beforeRight(size: double) { return area(x, y, max(0, width - size), height); }

    // La part numéro `i` sur `count`, côte à côte.
    method(Area) share(i: int, count: int, gap: double) {
        let w = (width - gap * (count - 1)) / count;
        return area(x + (w + gap) * i, y, w, height);
    }
}

method(Area) area(x: double, y: double, width: double, height: double) { return Area { x: x, y: y, width: width, height: height }; }

// Un nombre, sans décimales inutiles.
method(string) short(x: double) {
    let r = round(x * 1000) / 1000.0;
    return if (r == round(r)) "${round(r)}" else "${r}";
}

// Ce qui s'ouvre par-dessus le reste.
private class Popup {
    let area: Area;
    let draw: (Area) => void;
    let isModal: bool;                      // il faut y répondre : un clic à côté ne le ferme pas
}

// Le champ où l'on écrit.
private class Writing {
    let id: string;
    let start: string;
    let done: (string) => void;
    var area: Area;
    var text: string;
    var caret: int;                         // des rangs de caractères
    var anchor: int;                        // l'autre bout de ce qui est choisi
    var shift: double = 0;                  // de combien le texte a glissé vers la gauche
    var isSeen: bool = true;

    method(int) low() { return min(caret, anchor); }
    method(int) high() { return max(caret, anchor); }

    // Remplace ce qui est choisi.
    method put(s: string) {
        let at = low();
        text = text.substring(0, at) + s + text.substring(high(), text.length);
        caret = at + s.length;
        anchor = caret;
    }
}

class Ui {
    let screen: Screen;
    let front: Front;
    let input: Input;
    var width: double = 0;                  // la fenêtre, en pixels ordinaires
    var height: double = 0;
    var x: double = 0;                      // la souris
    var y: double = 0;
    var movedX: double = 0;                 // de combien elle a bougé depuis l'image d'avant
    var movedY: double = 0;
    private var scale: double = 1;
    private var held: string? = null;       // l'élément que tient la souris
    private var heldX: double = 0;          // où elle l'a pris
    private var heldY: double = 0;
    private var hasDragged: bool = false;
    private let typewriter: string? = ["dejavu/DejaVuSansMono.ttf", "liberation/LiberationMono-Regular.ttf", "ubuntu/UbuntuMono-R.ttf", "noto/NotoSansMono-Regular.ttf"]
        .map(f => "/usr/share/fonts/truetype/" + f).find(f => fileExists(f));
    private var heldValue: double = 0;      // le nombre que l'on fait glisser, avant tout arrondi
    private var writing: Writing? = null;
    private var fields: string[] = [];      // ceux de l'image d'avant, dans l'ordre : Tab passe au suivant
    private var fieldsNow: string[] = [];
    private var wanted: string? = null;     // celui où Tab nous envoie
    private let popups: Popup[] = [];
    private var layer: int = 0;             // 0 : sous tous les popups
    private var isClosed: bool = false;     // ce clic a fermé un popup : il ne fait rien d'autre
    private let scrolls: double[string] = [];
    private var pointer: Pointer = Pointer.Arrow;
    private var tip: string = "";
    private var tipArea: Area = area(0, 0, 0, 0);
    private var tipSince: double = 0;
    private var isTipNow: bool = false;
    private var hue: double = 0;            // pour choisir une couleur : la teinte se perd dans un gris
    private let whiteFade: Canvas = Canvas(64, 1);
    private let blackFade: Canvas = Canvas(1, 64);
    private let rainbow: Canvas = Canvas(1, 97);

    constructor(screen: Screen) {
        this.screen = screen;
        front = Front(instance => screen.surface(instance));
        input = screen.input;
        whiteFade.setPixels((0..<64).toArray().map(i => (255 - i * 255 / 63) << 24 | 0xFFFFFF));
        blackFade.setPixels((0..<64).toArray().map(i => i * 255 / 63 << 24));
        rainbow.setPixels((0..<97).toArray().map(i => { let c = tinted(i * 360 / 96.0, 1, 1); return 0xFF000000 | c.red() << 16 | c.green() << 8 | c.blue(); }));
    }

    // --- Une image ---

    method begin() {
        scale = screen.scale();
        let size = screen.size();
        front.background = Ink.Back.color();
        front.begin(size[0], size[1]);
        width = size[0] / scale;
        height = size[1] / scale;
        let nowX = input.mouseX / scale;
        let nowY = input.mouseY / scale;
        movedX = nowX - x;
        movedY = nowY - y;
        x = nowX;
        y = nowY;
        pointer = Pointer.Arrow;
        isTipNow = false;
        isClosed = false;
        layer = 0;
        fields = fieldsNow;
        fieldsNow = [];
        let isPressed = input.wasClicked(MouseButton.Left) || input.wasClicked(MouseButton.Right);
        // Un clic à côté finit ce que l'on écrivait, avant qu'il ne fasse autre chose.
        if (let w = writing) { if (isPressed && !w.area.has(x, y) || !w.isSeen) { finish(true); } }
        if (let w = writing) { w.isSeen = false; }
        if (isPressed && popups.length > 0) {
            let last = popups.last();
            if (!last.isModal && !last.area.has(x, y)) { popups.pop(); isClosed = true; }
        }
        if (held != null && !input.isMouseDown(MouseButton.Left) && !input.wasReleased(MouseButton.Left)) { held = null; }
    }

    method end() {
        for (let i, p in popups.copy()) {
            layer = i + 1;
            if (p.isModal) { front.rect(0, 0, front.width, front.height, rgb(0, 0, 0, 130)); }
            shadow(p.area);
            box(p.area, Ink.Raised.color(), 6);
            frame(p.area, rgb(70, 76, 88), 6);
            p.draw(p.area);
        }
        layer = 0;
        if (input.wasReleased(MouseButton.Left)) { held = null; }
        if (isTipNow && clock() - tipSince > 0.5 && held == null) {
            let w = textWidth(tip, SMALL) + 16;
            let a = area(max(4, min(tipArea.x, width - w - 4)), if (tipArea.bottom() + 30 > height) tipArea.y - 28 else tipArea.bottom() + 5, w, 23);
            shadow(a);
            box(a, rgb(66, 72, 84), 4);
            text(a.x + 8, a.y + 4, tip, SMALL, Ink.Text.color());
        }
        if (!isTipNow) { tip = ""; }
        screen.point(pointer);
        screen.ask(writing != null);
        front.show();
    }

    // Quelque chose reçoit-il déjà le clavier, ou la souris ?
    method(bool) isWriting() { return writing != null || popups.length > 0; }
    method(bool) isBusy() { return held != null || popups.length > layer || isClosed; }

    // --- Dessiner, en pixels ordinaires ---

    method box(a: Area, color: Color, radius: double) { front.roundRect(a.x * scale, a.y * scale, a.width * scale, a.height * scale, radius * scale, color); }
    method rect(a: Area, color: Color) { front.rect(a.x * scale, a.y * scale, a.width * scale, a.height * scale, color); }
    method frame(a: Area, color: Color, radius: double) { front.roundRect(a.x * scale, a.y * scale, a.width * scale, a.height * scale, radius * scale, max(1, scale), color); }
    method shadow(a: Area) { front.shadow(a.x * scale, (a.y + 3) * scale, a.width * scale, a.height * scale, 12 * scale, rgb(0, 0, 0, 130)); }
    method line(x1: double, y1: double, x2: double, y2: double, thickness: double, color: Color) { front.line(x1 * scale, y1 * scale, x2 * scale, y2 * scale, thickness * scale, color); }
    method circle(x: double, y: double, radius: double, color: Color) { front.circle(x * scale, y * scale, radius * scale, color); }
    method triangle(x1: double, y1: double, x2: double, y2: double, x3: double, y3: double, color: Color) { front.triangle(x1 * scale, y1 * scale, x2 * scale, y2 * scale, x3 * scale, y3 * scale, color); }
    method text(x: double, y: double, text: string, size: double, color: Color) { front.text(x * scale, y * scale, text, size * scale, color); }
    // De même, avec des lettres toutes aussi larges : pour du code, ou un message de Gallop dans son cadre.
    method typed(x: double, y: double, text: string, size: double, color: Color) {
        front.font(typewriter);
        this.text(x, y, text, size, color);
        front.font(null);
    }
    method(double) textWidth(text: string, size: double) { return front.textWidth(text, size * scale) / scale; }
    method(double) textHeight(size: double) { return front.textHeight(size * scale) / scale; }
    method picture(image: Image, a: Area, color: Color) { front.image(image, a.x * scale, a.y * scale, a.width * scale, a.height * scale, color); }

    // Rien ne se voit hors de ce cadre pendant ce dessin.
    method within(a: Area, draw: () => void) {
        front.clip(a.x * scale, a.y * scale, a.width * scale, a.height * scale);
        draw();
        front.unclip();
    }

    // Un texte sur une ligne, au milieu de sa hauteur, et coupé par « … » s'il est trop long.
    method label(a: Area, text: string, size: double, color: Color) {
        this.text(a.x, a.y + (a.height - textHeight(size)) / 2, fitted(text, size, a.width), size, color);
    }
    method centered(a: Area, text: string, size: double, color: Color) {
        let t = fitted(text, size, a.width);
        this.text(a.x + (a.width - textWidth(t, size)) / 2, a.y + (a.height - textHeight(size)) / 2, t, size, color);
    }
    private method(string) fitted(text: string, size: double, width: double) {
        if (textWidth(text, size) <= width + 0.5) { return text; }
        var room = width - textWidth("…", size);
        var count = 0;
        for (let c in text) { room -= textWidth("${c}", size); if (room < 0) { break; } count++; }
        return text.substring(0, count) + "…";
    }

    // --- La souris ---

    method(bool) isOver(a: Area) { return a.has(x, y) && popups.length <= layer && front.shows(x * scale, y * scale) && !isClosed; }
    method(bool) wasClicked(a: Area) { return isOver(a) && input.wasClicked(MouseButton.Left); }
    method(bool) wasRightClicked(a: Area) { return isOver(a) && input.wasClicked(MouseButton.Right); }
    method(bool) wasDoubleClicked(a: Area) { return wasClicked(a) && input.clicks == 2; }

    // Prend cet élément quand on appuie dessus. Vrai tant que la souris le tient, même au-dehors.
    method(bool) hold(id: string, a: Area) {
        if (held == null && wasClicked(a)) { held = id; heldX = x; heldY = y; hasDragged = false; }
        if (held != id) { return false; }
        if (abs(x - heldX) + abs(y - heldY) > 3) { hasDragged = true; }
        return true;
    }
    method(bool) isHeld(id: string) { return held == id; }

    // La souris a-t-elle vraiment bougé depuis qu'elle tient quelque chose ?
    method(bool) isDragging() { return held != null && hasDragged; }
    method(bool) wasDropped() { return held != null && hasDragged && input.wasReleased(MouseButton.Left); }
    method(string) heldId() { return held ?? ""; }

    method show(p: Pointer) { pointer = p; }

    // Explique cet élément si la souris s'y attarde.
    method explain(a: Area, text: string) {
        if (!isOver(a)) { return; }
        if (tip != text) { tip = text; tipSince = clock(); }
        tipArea = a;
        isTipNow = true;
    }

    // --- Des éléments ---

    method(bool) button(a: Area, label: string) { return button(a, label, false, true); }

    // `isOn` : il est enfoncé, ou choisi. Sans `isActive`, il ne répond pas.
    method(bool) button(a: Area, label: string, isOn: bool, isActive: bool) {
        let isHot = isActive && isOver(a) && held == null;
        box(a, (if (isOn && isActive) Ink.Hot else if (isHot) Ink.Hover else Ink.Raised).color(), 5);
        centered(a, label, NORMAL, if (!isActive) Ink.Faint.color() else if (isOn) rgb(26, 18, 10) else Ink.Text.color());
        if (isHot) { pointer = Pointer.Hand; }
        return isActive && wasClicked(a);
    }

    // Un bouton sans fond, pour une petite marque : ✕, +...
    method(bool) mark(a: Area, label: string, color: Color) {
        let isHot = isOver(a) && held == null;
        if (isHot) { box(a, Ink.Hover.color(), 4); pointer = Pointer.Hand; }
        centered(a, label, NORMAL, if (isHot) Ink.Text.color() else color);
        return wasClicked(a);
    }

    method(bool) check(a: Area, isOn: bool) {
        let b = area(a.x, a.y + (a.height - 16) / 2, 16, 16);
        box(b, (if (isOn) Ink.Hot else Ink.Field).color(), 4);
        if (!isOn) { frame(b, (if (isOver(b)) Ink.Pale else Ink.Hover).color(), 4); }
        if (isOn) {
            line(b.x + 4, b.y + 8, b.x + 7, b.y + 11.5, 1.8, rgb(26, 18, 10));
            line(b.x + 7, b.y + 11.5, b.x + 12, b.y + 4.5, 1.8, rgb(26, 18, 10));
        }
        if (isOver(b)) { pointer = Pointer.Hand; }
        return if (wasClicked(b)) !isOn else isOn;
    }

    // Un champ. `done` reçoit le texte quand on a fini : Entrée, Tab, ou un clic ailleurs. Échap y renonce.
    method field(id: string, a: Area, value: string, hint: string, done: (string) => void) {
        fieldsNow.push(id);
        let w = writing;
        let isMine = w != null && w.id == id;
        box(a, Ink.Field.color(), 4);
        frame(a, (if (isMine) Ink.Hot else if (isOver(a)) Ink.Hover else Ink.Raised).color(), 4);
        if (isOver(a)) { pointer = Pointer.Text; }
        let inside = area(a.x + 7, a.y, a.width - 14, a.height);
        if (w == null || !isMine) {
            if (value == "") { label(inside, hint, NORMAL, Ink.Faint.color()); } else { label(inside, value, NORMAL, Ink.Text.color()); }
            if (wasClicked(a) || wanted == id) { startWriting(id, a, value, done); }
            return;
        }
        w.area = a;
        w.isSeen = true;
        typeIn(w, inside);
        if (writing != w) { label(inside, w.text, NORMAL, Ink.Text.color()); return; }
        // Le texte glisse pour que le curseur se voie toujours.
        let at = textWidth(w.text.substring(0, w.caret), NORMAL);
        w.shift = max(min(w.shift, at), at - inside.width + 2);
        w.shift = max(0, min(w.shift, textWidth(w.text, NORMAL) - inside.width + 2));
        within(inside, () => {
            let from = inside.x - w.shift;
            let top = inside.y + (inside.height - textHeight(NORMAL)) / 2;
            if (w.low() < w.high()) {
                let l = from + textWidth(w.text.substring(0, w.low()), NORMAL);
                rect(area(l, top, textWidth(w.text.substring(w.low(), w.high()), NORMAL), textHeight(NORMAL)), Ink.HotDark.color());
            }
            text(from, top, w.text, NORMAL, Ink.Text.color());
            if (turning(clock(), 1) < 0.6 || movedX != 0) { rect(area(from + at, top, 1.4, textHeight(NORMAL)), Ink.Hot.color()); }
        });
    }

    // Commence à écrire dans ce champ, tout son texte choisi. Il doit être dessiné à chaque image.
    method startWriting(id: string, a: Area, value: string, done: (string) => void) {
        finish(true);
        wanted = null;
        writing = Writing { id: id, start: value, done: done, area: a, text: value, caret: value.length, anchor: 0 };
    }

    // Ce que contient ce champ à l'instant, même si l'on n'a pas fini : pour un bouton qui en dépend.
    method(string) valueOf(id: string, value: string) {
        let w = writing ?? return value;
        return if (w.id == id) w.text else value;
    }

    // Le prochain dessin de ce champ y mettra le curseur.
    method focus(id: string) { wanted = id; }

    private method finish(isKept: bool) {
        let w = writing ?? return;
        writing = null;
        if (isKept && w.text != w.start) { w.done(w.text); }
    }

    private method typeIn(w: Writing, inside: Area) {
        let isControl = input.isDown(Key.Control);
        let isShift = input.isDown(Key.Shift);
        let go = (to: int) => {
            w.caret = max(0, min(to, w.text.length));
            if (!isShift) { w.anchor = w.caret; }
        };
        if (input.wasClicked(MouseButton.Left) && inside.inner(-7).has(x, y)) {
            if (input.clicks == 2) { w.anchor = 0; w.caret = w.text.length; } else { go(rankAt(w, inside)); }
        } else if (input.isMouseDown(MouseButton.Left) && (movedX != 0 || movedY != 0)) { w.caret = rankAt(w, inside); }
        if (isControl) {
            if (input.wasTyped(Key.A)) { w.anchor = 0; w.caret = w.text.length; }
            if ((input.wasTyped(Key.C) || input.wasTyped(Key.X)) && w.low() < w.high()) {
                screen.copy(w.text.substring(w.low(), w.high()));
                if (input.wasTyped(Key.X)) { w.put(""); }
            }
            if (input.wasTyped(Key.V)) { w.put(screen.copied().replace("\n", " ")); }
        } else if (input.typed != "") { w.put(input.typed); }
        if (input.wasTyped(Key.Left)) { go(if (w.low() < w.high() && !isShift) w.low() else if (isControl) 0 else w.caret - 1); }
        if (input.wasTyped(Key.Right)) { go(if (w.low() < w.high() && !isShift) w.high() else if (isControl) w.text.length else w.caret + 1); }
        if (input.wasTyped(Key.Home)) { go(0); }
        if (input.wasTyped(Key.End)) { go(w.text.length); }
        if (input.wasTyped(Key.Backspace)) { if (w.low() == w.high() && w.caret > 0) { w.anchor = w.caret - 1; } w.put(""); }
        if (input.wasTyped(Key.Delete)) { if (w.low() == w.high() && w.caret < w.text.length) { w.anchor = w.caret + 1; } w.put(""); }
        if (input.wasPressed(Key.Escape)) { finish(false); }
        else if (input.wasPressed(Key.Enter)) { finish(true); }
        else if (input.wasPressed(Key.Tab) && fields.length > 0) {
            let i = fields.indexOf(w.id) ?? 0;
            finish(true);
            wanted = fields[(i + (if (isShift) fields.length - 1 else 1)) % fields.length];
        }
    }

    private method(int) rankAt(w: Writing, inside: Area) {
        var room = x - inside.x + w.shift;
        for (let i, c in w.text) {
            let wide = textWidth("${c}", NORMAL);
            if (room < wide / 2) { return i; }
            room -= wide;
        }
        return w.text.length;
    }

    // Ce nombre, avec moins de décimales s'il n'a pas la place : un « 1... » ne dirait rien.
    private method(string) fitting(value: double, width: double) {
        var text = short(value);
        for (let whole in [100.0, 10.0, 1.0]) { if (textWidth(text, NORMAL) > width) { text = short(round(value * whole) / whole); } }
        return text;
    }

    // Un nombre : on le fait glisser vers la droite ou la gauche, ou l'on clique pour l'écrire. `step` est ce qu'ajoute un pixel.
    method number(id: string, a: Area, value: double, step: double, change: (double) => void) { number(id, a, "", Ink.Pale.color(), value, step, change); }

    // De même, avec une petite étiquette colorée : x, y, z.
    method number(id: string, a: Area, name: string, color: Color, value: double, step: double, change: (double) => void) {
        let read = (s: string) => { if (let v = s.trim().replace(",", ".").replace("−", "-").toDouble()) { change(v); } };
        if (let w = writing) { if (w.id == id) { field(id, a, "", "", read); return; } }
        if (wanted == id) { fieldsNow.push(id); startWriting(id, a, short(value), read); return; }
        fieldsNow.push(id);
        let isMine = hold(id, a);
        box(a, Ink.Field.color(), 4);
        frame(a, (if (isMine) Ink.Hot else if (isOver(a) && held == null) Ink.Hover else Ink.Raised).color(), 4);
        var inside = area(a.x + 7, a.y, a.width - 12, a.height);
        if (name != "") { label(inside, name, SMALL, color); inside = inside.afterLeft(max(14, textWidth(name, SMALL) + 6)); }
        label(inside, fitting(value, inside.width), NORMAL, Ink.Text.color());
        if (isMine || isOver(a) && held == null) { pointer = Pointer.Across; }
        if (!isMine) { return; }
        if (!hasDragged) { heldValue = value; }
        if (hasDragged && movedX != 0) {
            let pace = step * (if (input.isDown(Key.Shift)) 10 else if (input.isDown(Key.Alt)) 0.1 else 1);
            heldValue += movedX * pace;
            change(round(heldValue * 1000) / 1000.0);
        }
        if (input.wasReleased(MouseButton.Left) && !hasDragged) { startWriting(id, a, short(value), read); }
    }

    // Le fer à cheval de Gallop, de ce rayon.
    method shoe(x: double, y: double, radius: double) {
        let at = (i: int) => (-50 + i * 280 / 24.0) * PI / 180;
        for (let i in 0..<24) {
            line(x + radius * cos(at(i)), y + radius * sin(at(i)), x + radius * cos(at(i + 1)), y + radius * sin(at(i + 1)), radius / 2, rgb(150 + i * 4, 156 + i * 4, 168 + i * 3));
        }
    }

    // Un choix parmi des noms : un clic en montre la liste.
    method choice(a: Area, names: string[], current: int, change: (int) => void) {
        let isHot = isOver(a) && held == null;
        box(a, (if (isHot) Ink.Hover else Ink.Raised).color(), 4);
        label(area(a.x + 8, a.y, a.width - 26, a.height), if (current >= 0 && current < names.length) names[current] else "", NORMAL, Ink.Text.color());
        triangle(a.right() - 16, a.y + a.height / 2 - 2, a.right() - 8, a.y + a.height / 2 - 2, a.right() - 12, a.y + a.height / 2 + 3, Ink.Pale.color());
        if (isHot) { pointer = Pointer.Hand; }
        if (wasClicked(a)) { menu(a.x, a.bottom() + 2, a.width, names, current, change); }
    }

    // Ouvre une liste de noms à cet endroit. Un nom vide y fait un trait.
    method menu(x: double, y: double, width: double, names: string[], current: int, pick: (int) => void) {
        var wide = width;
        for (let n in names) { wide = max(wide, textWidth(n, NORMAL) + 32); }
        let tall = names.map(n => if (n == "") 9.0 else ROW).sum() + 8;
        let shown = min(tall, 420);
        let place = area(max(4, min(x, this.width - wide - 4)), max(4, min(y, this.height - shown - 4)), wide, shown);
        open(place, false, a => {
            scroll("menu", a.inner(4), tall - 8, (offset, inner) => {
                var top = inner.y - offset;
                for (let i, n in names) {
                    if (n == "") { rect(area(inner.x + 4, top + 4, inner.width - 8, 1), Ink.Hover.color()); top += 9; continue; }
                    let r = area(inner.x, top, inner.width, ROW);
                    if (isOver(r)) { box(r, Ink.Hover.color(), 4); pointer = Pointer.Hand; }
                    label(area(r.x + 10, r.y, r.width - 14, r.height), n, NORMAL, (if (i == current) Ink.Hot else Ink.Text).color());
                    if (wasClicked(r)) { close(); pick(i); return; }
                    top += ROW;
                }
            });
        });
    }

    // Ouvre un panneau par-dessus le reste, dessiné par `draw` à chaque image jusqu'à close().
    method open(a: Area, isModal: bool, draw: (Area) => void) {
        scrolls.remove("menu");
        popups.push(Popup { area: a, draw: draw, isModal: isModal });
    }
    method close() { if (popups.length > 0) { popups.pop(); } }
    method(bool) hasPopup() { return popups.length > 0; }

    // Une partie qui défile. `draw` reçoit de combien, et la place qu'il reste à gauche de la barre.
    method scroll(id: string, a: Area, tall: double, draw: (double, Area) => void) {
        var offset = scrolls[id] ?? 0;
        let most = max(0, tall - a.height);
        if (isOver(a) && input.wheel != 0) { offset -= input.wheel * 48; }
        var inside = a;
        if (most > 0) {
            inside = a.beforeRight(10);
            let bar = a.atRight(7);
            let size = max(24, a.height * a.height / tall);
            let isMine = hold("scroll " + id, bar);
            if (isMine && movedY != 0) { offset += movedY * most / max(1, a.height - size); }
            offset = max(0, min(offset, most));
            box(area(bar.x, a.y + (a.height - size) * offset / most, 6, size), (if (isMine || isOver(bar)) Ink.Faint else Ink.Hover).color(), 3);
        }
        offset = max(0, min(offset, most));
        scrolls[id] = offset;
        within(inside, () => draw(offset, inside));
    }
    // Fait défiler jusqu'à ce que cette ligne se voie.
    method reveal(id: string, top: double, size: double, height: double) {
        let offset = scrolls[id] ?? 0;
        scrolls[id] = max(0, max(min(offset, top), top + size - height));
    }

    // Une couleur : un clic ouvre de quoi en choisir une autre.
    method tint(a: Area, color: Color, change: (Color) => void) {
        box(a, color, 4);
        frame(a, (if (isOver(a)) Ink.Text else Ink.Hover).color(), 4);
        if (isOver(a)) { pointer = Pointer.Hand; }
        if (!wasClicked(a)) { return; }
        var now = color;
        hue = hueOf(color);
        let give = (c: Color) => { now = c; change(c); };
        let place = area(max(4, min(a.x, width - 244)), max(4, min(a.bottom() + 4, height - 262)), 240, 258);
        open(place, false, p => {
            let square = area(p.x + 10, p.y + 10, 190, 150);
            let bar = area(p.x + 210, p.y + 10, 20, 150);
            let high = highest(now) / 255.0;
            let low = lowest(now) / 255.0;
            var strong = if (high > 0) 1 - low / high else 0;
            var light = high;
            if (strong > 0.02 && light > 0.02 && !isHeld("hue")) { hue = hueOf(now); }
            if (hold("square", square)) {
                strong = max(0, min((x - square.x) / square.width, 1));
                light = max(0, min(1 - (y - square.y) / square.height, 1));
                give(tinted(hue, strong, light));
            }
            if (hold("hue", bar)) {
                hue = max(0, min((y - bar.y) / bar.height, 1)) * 360;
                give(tinted(hue, max(strong, 0.05), max(light, 0.05)));
            }
            rect(square, tinted(hue, 1, 1));
            picture(whiteFade, square, Color.White);
            picture(blackFade, square, Color.White);
            picture(rainbow, bar, Color.White);
            circle(square.x + strong * square.width, square.y + (1 - light) * square.height, 7, Color.Black);
            circle(square.x + strong * square.width, square.y + (1 - light) * square.height, 6, Color.White);
            circle(square.x + strong * square.width, square.y + (1 - light) * square.height, 4.5, now);
            frame(area(bar.x - 2, bar.y + hue / 360 * bar.height - 2, bar.width + 4, 5), Color.White, 2);
            let row = area(p.x + 10, p.y + 170, 220, ROW);
            number("red", row.share(0, 3, 6), "R", rgb(240, 110, 98), now.red(), 1, v => give(rgb(byte(v), now.green(), now.blue())));
            number("green", row.share(1, 3, 6), "V", rgb(126, 200, 130), now.green(), 1, v => give(rgb(now.red(), byte(v), now.blue())));
            number("blue", row.share(2, 3, 6), "B", rgb(120, 170, 250), now.blue(), 1, v => give(rgb(now.red(), now.green(), byte(v))));
            for (let i, c in SOME) {
                let s = area(p.x + 10 + i % 10 * 22.2, p.y + 204 + i / 10 * 23, 19, 19);
                box(s, c, 4);
                if (isOver(s)) { frame(s, Color.White, 4); pointer = Pointer.Hand; }
                if (wasClicked(s)) { give(rgb(c.red(), c.green(), c.blue())); }
            }
        });
    }
}

private let SOME = [Color.White, Color.LightGray, Color.Gray, Color.DarkGray, Color.Black, Color.Brown, Color.Beige, Color.Gold, Color.Yellow, Color.Orange,
    Color.Red, Color.DarkRed, Color.Pink, Color.Magenta, Color.Purple, Color.Blue, Color.LightBlue, Color.Cyan, Color.Green, Color.DarkGreen];

private method(int) byte(x: double) { return max(0, min(round(x), 255)); }

// Une couleur, par sa teinte de 0 à 360, sa force et sa lumière de 0 à 1.
method(Color) tinted(hue: double, strong: double, light: double) {
    let part = (n: double) => {
        let k = turning(n + hue / 60, 6);
        return byte(255 * light * (1 - strong * max(0, min(min(k, 4 - k), 1))));
    };
    return rgb(part(5), part(3), part(1));
}
method(double) hueOf(c: Color) {
    let r = double(c.red());
    let g = double(c.green());
    let b = double(c.blue());
    let high = highest(c);
    let d = high - lowest(c);
    if (d == 0) { return 0; }
    let h = if (high == r) (g - b) / d else if (high == g) 2 + (b - r) / d else 4 + (r - g) / d;
    return turning(h * 60, 360);
}
private method(double) highest(c: Color) { return max(c.red(), max(c.green(), c.blue())); }
private method(double) lowest(c: Color) { return min(c.red(), min(c.green(), c.blue())); }

// Ce qui reste d'un nombre qui tourne : 370 degrés en font 10, et -10 en font 350.
method(double) turning(x: double, whole: double) { return x - floor(x / whole) * whole; }

test "une couleur garde sa teinte" {
    for (let c in [rgb(255, 0, 0), rgb(30, 200, 90), rgb(12, 40, 250), rgb(200, 180, 10)]) {
        let high = max(c.red(), max(c.green(), c.blue())) / 255.0;
        let low = min(c.red(), min(c.green(), c.blue())) / 255.0;
        let d = tinted(hueOf(c), 1 - low / high, high);
        check(abs(c.red() - d.red()) <= 1 && abs(c.green() - d.green()) <= 1 && abs(c.blue() - d.blue()) <= 1);
    }
}

test "un nombre s'écrit sans décimales inutiles" {
    check(short(2) == "2");
    check(short(-0.25) == "-0.25");
    check(short(1.23456) == "1.235");
}

test "une fenêtre cachée se dessine, et répond à la souris" {
    let screen = Screen("Essai", 200, 100, true);
    let ui = Ui(screen);
    let path = createTempFolder()! + "/vue.png";
    var clicks = 0;
    var text = "un";
    let frame = (act: (Input) => void) => {
        screen.read();
        act(screen.input);
        ui.begin();
        ui.rect(area(0, 0, ui.width, ui.height), Color.White);
        if (ui.button(area(10, 10, 80, 30), "")) { clicks++; }
        ui.field("text", area(10, 60, 80, 24), text, "", s => { text = s; });
        ui.end();
    };
    let click = (x: double, y: double) => {
        frame(i => { i.mouseX = x; i.mouseY = y; });
        frame(i => i.setButton(1, true));
        frame(i => i.setButton(1, false));
    };
    click(50, 25);
    check(clicks == 1);
    click(150, 25);
    check(clicks == 1);
    click(50, 70);
    check(ui.isWriting());
    frame(i => { i.typed = "deux"; });
    check(ui.valueOf("text", text) == "deux" && text == "un");
    frame(i => i.setKey(13, 0, true, false));
    check(text == "deux" && !ui.isWriting());
    frame(i => { i.mouseX = 199; i.mouseY = 99; });
    ui.front.photo(path);
    frame(i => { });
    let image = loadImage(path);
    let c = Canvas(200, 100);
    c.image(image, 0, 0);
    let at = (x: int, y: int) => c.pixels()[y * 200 + x] & 0xFFFFFF;
    let raised = Ink.Raised.color();
    check(at(150, 50) == 0xFFFFFF);
    check(at(50, 25) == (raised.red() << 16 | raised.green() << 8 | raised.blue()));
}
