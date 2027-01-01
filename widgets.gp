// Les écrans d'un jeu : ce qui se pose par-dessus la 3D, dans l'éditeur. Un texte, un bouton, un menu, un compteur.
//
//     Menu de pause       Menu                    Échap l'ouvre, et met le jeu en pause
//         Titre           Label
//         Reprendre       Button { action = CloseMenu }
//         Quitter         Button { action = Quit }
//
// Un jeu peut écrire le sien :
//
//     class Crosshair extends Widget {
//         override method paint(hud: Hud) { let r = rect(); hud.box(r.x, r.y, r.width, r.height, r.width / 2, Color.White); }
//     }
import platform.input;
import scene;
import signals;
import ui;
import widgets.desk;
import widgets.drawing;
import widgets.options;

// Les composants de ce fichier, pour un monde qui doit savoir les lire.
method knowWidgets(w: World) {
    w.know<Widget>("Widget");
    seen<Widget>(w);
    w.know<Panel>("Panel");
    seen<Panel>(w);
    w.know<Label>("Label");
    seen<Label>(w);
    w.act<Label, string>("write", (l, text) => l.write(text));
    w.know<Counter>("Counter");
    seen<Counter>(w);
    w.act<Counter>("add", c => c.add());
    w.act<Counter, int>("add", (c, points) => c.add(points));
    w.act<Counter, double>("set", (c, value) => c.set(value));
    w.act<Counter>("reset", c => c.reset());
    w.know<Timer>("Timer");
    seen<Timer>(w);
    w.signal<Timer>("finished", t => t.finished);
    w.act<Timer>("run", t => t.run());
    w.act<Timer>("stop", t => t.stop());
    w.act<Timer>("reset", t => t.reset());
    w.know<Picture>("Picture");
    seen<Picture>(w);
    w.know<ProgressBar>("ProgressBar");
    seen<ProgressBar>(w);
    w.act<ProgressBar, double>("set", (b, value) => b.set(value));
    w.know<Button>("Button");
    seen<Button>(w);
    w.signal<Button>("clicked", b => b.clicked);
    w.know<CheckBox>("CheckBox");
    seen<CheckBox>(w);
    w.signal<CheckBox>("changed", b => b.changed);
    w.act<CheckBox, bool>("set", (b, value) => b.set(value));
    w.know<Slider>("Slider");
    seen<Slider>(w);
    w.signal<Slider>("changed", s => s.changed);
    w.act<Slider, double>("set", (s, value) => s.set(value));
    w.know<Dropdown>("Dropdown");
    seen<Dropdown>(w);
    w.signal<Dropdown>("changed", d => d.changed);
    w.act<Dropdown, int>("set", (d, value) => d.set(value));
    w.know<TextField>("TextField");
    seen<TextField>(w);
    w.signal<TextField>("changed", f => f.changed);
    w.signal<TextField>("submitted", f => f.submitted);
    w.act<TextField, string>("write", (f, text) => f.write(text));
    w.know<Menu>("Menu");
    seen<Menu>(w);
    w.act<Menu>("open", m => m.open());
    w.act<Menu>("close", m => m.close());
    w.screens = Desk { };
}
// Ce que tous savent faire.
private method seen<T>(w: World) {
    w.act<T>("show", p => widgetOf(p)?.show());
    w.act<T>("hide", p => widgetOf(p)?.hide());
    w.act<T>("toggle", p => widgetOf(p)?.toggle());
}
private method(Widget?) widgetOf(p: Component) { return if (p is Widget(w)) w else null; }

// Une place à l'écran. (0, 0) est en haut à gauche ; l'écran a au moins 1280 de large et 720 de haut, quelle que soit la fenêtre.
struct Rect {
    x: double = 0;
    y: double = 0;
    width: double = 0;
    height: double = 0;

    method(bool) has(px: double, py: double) { return px >= x && py >= y && px < x + width && py < y + height; }
}

// Le coin, le bord ou le milieu auquel tient un élément.
enum Anchor { TopLeft, Top, TopRight, Left, Center, Right, BottomLeft, Bottom, BottomRight }
enum Align { Left, Center, Right }
// Comment un panneau range ce qu'il porte : pas du tout, les uns sous les autres, ou côte à côte.
enum Layout { None, Column, Row }
// Ce que fait un bouton, en plus d'envoyer son signal.
enum ButtonAction { None, LoadScene, Restart, CloseMenu, Quit }

// --- Ce que tous ont ---

// Un élément d'écran. Il se place dans celui qui le porte, ou dans tout l'écran. Seul, il ne montre rien : il tient les autres ensemble.
class Widget extends Component {
    var anchor: Anchor = Anchor.Center;     // le coin, le bord ou le milieu auquel il tient
    var x: double = 0;                      // de combien il en est décalé, vers la droite
    var y: double = 0;                      // et vers le bas
    var width: double = 0;                  // 0 : celle de ce qu'il montre, ou toute la place
    var height: double = 0;                 // 0 : celle de ce qu'il montre, ou toute la place
    private var myRect: Rect = Rect { };

    method show() { isActive = true; }
    method hide() { isActive = false; }
    method toggle() { isActive = !isActive; }

    // Où il est à l'écran : à lire dans paint(hud).
    method(Rect) rect() { return myRect; }

    // Il n'est nulle part dans le monde : ce qu'il fait entendre s'entend partout pareil.
    override method playSound(file: string, volume: double, range: double) { world().playSound(file, volume); }

    // La taille de ce qu'il montre, si on ne lui en donne pas ; 0 : toute la place.
    method(double[]) natural(hud: Hud) { return [0, 0]; }

    // --- Pour Desk ---

    // Sa taille ; 0 : toute la place.
    method(double[]) measured(hud: Hud) {
        if (width > 0 && height > 0) { return [width, height]; }
        let own = natural(hud);
        return [if (width > 0) width else own[0], if (height > 0) height else own[1]];
    }
    method settle(r: Rect) { myRect = r; }
    method settle(hud: Hud, room: Rect) {
        let s = measured(hud);
        let across = span(room.x, room.width, s[0], x, acrossOf(anchor));
        let down = span(room.y, room.height, s[1], y, downOf(anchor));
        myRect = Rect { x: across[0], y: down[0], width: across[1], height: down[1] };
    }
    // Où il commence et ce qu'il prend, dans un sens. Ce qui prend toute la place laisse la même marge des deux côtés.
    private static method(double[]) span(from: double, room: double, size: double, offset: double, part: double) {
        if (size <= 0) { return [from + abs(offset), max(0, room - 2 * abs(offset))]; }
        return [from + (room - size) * part + offset, size];
    }
}

// Où est ce coin : de 0, à gauche, à 1, à droite ; et de 0, en haut, à 1, en bas.
method(double) acrossOf(a: Anchor) { return match (a) { TopLeft, Left, BottomLeft => 0; Top, Center, Bottom => 0.5; else => 1; }; }
method(double) downOf(a: Anchor) { return match (a) { TopLeft, Top, TopRight => 0; Left, Center, Right => 0.5; else => 1; }; }

// --- Des textes ---

// Ce qui s'écrit : un texte, un compteur, un chronomètre.
abstract class TextWidget extends Widget {
    var size: double = 28;                  // la hauteur des lettres
    var color: Color = Color.White;
    var align: Align = Align.Center;        // de quel côté, s'il a plus de place qu'il n'en faut
    var font: string = "";                  // un fichier .ttf ; vide : la police habituelle
    var hasShadow: bool = true;             // une ombre, pour se lire sur un fond clair

    abstract method(string) words();

    // Ses lignes : il passe à la suivante quand sa largeur ne suffit pas.
    private method(string[]) linesOf(hud: Hud) {
        let all = words().split("\n");
        if (width <= 0) { return all; }
        let lines: string[] = [];
        for (let text in all) {
            var line = "";
            for (let word in text.split(" ")) {
                let longer = if (line == "") word else line + " " + word;
                if (line != "" && hud.textWidth(longer, size, font) > width) { lines.push(line); line = word; } else { line = longer; }
            }
            lines.push(line);
        }
        return lines;
    }

    override method(double[]) natural(hud: Hud) {
        let lines = linesOf(hud);
        return [lines.map(l => hud.textWidth(l, size, font)).max() ?? 0, lines.length * hud.lineHeight(size, font)];
    }

    override method paint(hud: Hud) {
        let r = rect();
        let lines = linesOf(hud);
        let high = hud.lineHeight(size, font);
        let part = match (align) { Left => 0.0; Center => 0.5; Right => 1.0; };
        for (let i, l in lines) {
            let x = r.x + (r.width - hud.textWidth(l, size, font)) * part;
            let y = r.y + (r.height - lines.length * high) / 2 + i * high;
            if (hasShadow) { let d = max(1, size / 20); hud.text(x + d, y + d, l, size, rgb(0, 0, 0, color.alpha() * 150 / 255), font); }
            hud.text(x, y, l, size, color, font);
        }
    }
}

// Un texte.
class Label extends TextWidget {
    var text: string = "Texte";             // ce qui s'écrit

    method write(text: string) { this.text = text; }
    override method(string) words() { return text; }
}

// Un nombre : un score, des pièces, des vies. Un signal peut l'augmenter, sans une ligne de code.
class Counter extends TextWidget {
    var value: double = 0;                  // le nombre
    var prefix: string = "";                // ce qui s'écrit avant, comme « Score : »
    var suffix: string = "";                // et après, comme « / 10 »
    var decimals: int = 0;                  // combien de chiffres après la virgule
    private var myFirst: double = 0;        // celui du début

    override method start() { myFirst = value; }
    method add() { value += 1; }
    method add(points: int) { value += points; }
    method set(value: double) { this.value = value; }
    method reset() { value = myFirst; }
    override method(string) words() { return prefix + decimal(value, decimals) + suffix; }
}

// Un chronomètre : il descend jusqu'à zéro, ou il monte. Il s'arrête avec le jeu quand un menu le met en pause.
class Timer extends TextWidget {
    var seconds: double = 120;              // combien de temps il dure, en secondes ; 0 : sans fin
    var isCountdown: bool = true;           // il descend jusqu'à zéro ; sinon, il monte
    var isRunning: bool = true;             // il avance ; sinon, il attend run()
    var hasTenths: bool = false;            // montre aussi les dixièmes de seconde
    let finished: Signal = Signal { };      // le temps est écoulé
    private var mySpent: double = 0;

    method run() { isRunning = true; }
    method stop() { isRunning = false; }
    method reset() { mySpent = 0; }
    // Le temps qu'il montre, en secondes.
    method(double) time() { return if (isCountdown) max(0, seconds - mySpent) else mySpent; }

    override method update(seconds: double) {
        if (!isRunning) { return; }
        let hasEnd = this.seconds > 0 || isCountdown;
        if (hasEnd && mySpent >= this.seconds) { return; }
        mySpent += seconds;
        if (!hasEnd || mySpent < this.seconds - 1e-9) { return; }
        mySpent = this.seconds;
        isRunning = false;
        finished.send();
    }

    override method(string) words() {
        // En descendant, 0:00 ne se montre qu'à la fin.
        let all = if (hasTenths) floor(time() * 10 + 1e-6) else if (isCountdown) ceil(time() - 1e-6) * 10 else floor(time() + 1e-6) * 10;
        let whole = all / 10;
        let two = (n: int) => if (n < 10) "0${n}" else "${n}";
        let text = if (whole >= 3600) "${whole / 3600}:${two(whole / 60 % 60)}:${two(whole % 60)}" else "${whole / 60}:${two(whole % 60)}";
        return if (hasTenths) "${text},${all % 10}" else text;
    }
}

// --- Des images et des barres ---

// Une image.
class Picture extends Widget {
    var file: string = "";                  // images/coeur.png
    var color: Color = Color.White;         // ce qui la teinte ; blanc : telle quelle

    // Sa vraie taille ; si l'on n'en choisit qu'un côté, l'autre suit.
    override method(double[]) natural(hud: Hud) {
        let own = (if (file == "") null else hud.imageSize(file)) ?? [100.0, 100.0];
        if (width > 0) { return [width, width * own[1] / own[0]]; }
        return if (height > 0) [height * own[0] / own[1], height] else own;
    }
    override method paint(hud: Hud) { let r = rect(); if (file != "") { hud.image(file, r.x, r.y, r.width, r.height, color); } }
}

// Une barre qui se remplit : de la vie, un turbo, un chargement.
class ProgressBar extends Widget {
    var value: double = 1;                  // de 0 à 1 : vide, ou pleine
    var color: Color = rgb(92, 200, 130);
    var background: Color = rgb(0, 0, 0, 150);      // ce qui se voit derrière
    var radius: double = 8;                 // l'arrondi de ses coins

    method set(value: double) { this.value = max(0, min(1, value)); }
    override method(double[]) natural(hud: Hud) { return [240, 22]; }
    override method paint(hud: Hud) {
        let r = rect();
        hud.box(r.x, r.y, r.width, r.height, radius, background);
        let wide = (r.width - 4) * max(0, min(1, value));
        if (wide > 0) { hud.box(r.x + 2, r.y + 2, wide, max(0, r.height - 4), min(max(0, radius - 2), wide / 2), color); }
    }
}

// --- Des panneaux et des menus ---

// Un fond, sur lequel on en pose d'autres. Il peut les ranger lui-même.
class Panel extends Widget {
    var color: Color = rgb(18, 22, 30, 215);
    var radius: double = 14;                // l'arrondi de ses coins
    var layout: Layout = Layout.None;       // comment il range ce qu'il porte
    var gap: double = 12;                   // l'espace entre deux éléments qu'il range,
    var padding: double = 20;               // et autour
    var isCentered: bool = true;            // ce qu'il range se met au milieu ; sinon, en haut ou à gauche

    override method paint(hud: Hud) { let r = rect(); hud.box(r.x, r.y, r.width, r.height, radius, color); }
}

// Un menu : un panneau qui s'ouvre et se ferme, par-dessus tout le reste. Seuls ses boutons marchent tant qu'il est ouvert.
class Menu extends Panel {
    var isOpen: bool = false;               // il est ouvert dès le début, comme le menu d'un écran d'accueil
    var control: string = "Pause";          // la commande qui l'ouvre et le ferme ; vide : aucune
    var pausesGame: bool = true;            // le jeu s'arrête tant qu'il est ouvert
    private var wasOpen: bool = false;

    override method start() { wasOpen = isOpen; }
    method open() { isActive = true; isOpen = true; }
    method close() { isOpen = false; }
    override method show() { open(); }
    override method hide() { close(); }
    override method toggle() { if (isOpen) { close(); } else { open(); } }

    // --- Pour Desk ---
    // « Retour » ne ferme pas un menu ouvert dès le début : il n'y aurait plus rien à faire.
    method(bool) canLeave() { return !wasOpen; }
}

// --- Ce que l'on choisit ---

// Ce que le joueur choisit, à la souris, au clavier ou à la manette : un bouton, ou ce qui se règle dans un écran d'options (widgets/options.gp).
abstract class Selectable extends Widget {
    var isEnabled: bool = true;             // sinon, il est gris, et ne fait rien
    private var amLit: bool = false;        // la souris est dessus, ou c'est lui que l'on choisirait,
    private var amDown: bool = false;       // et on l'enfonce
    private var amMarked: bool = false;     // on le choisit au clavier ou à la manette

    // Cette couleur de fond, puis celle d'un texte, telles qu'elles sont en ce moment.
    method(Color) shaded(c: Color) { return if (!isEnabled) rgb(90, 96, 106, c.alpha()) else if (amDown) toward(c, Color.Black, 0.2) else if (amLit) toward(c, Color.White, 0.16) else c; }
    method(Color) inked(c: Color) { return if (isEnabled) c else faded(c, 110); }
    // Le trait qui l'entoure quand on le choisit sans la souris.
    method surround(hud: Hud, r: Rect, radius: double) { if (amMarked) { hud.frame(r.x - 4, r.y - 4, r.width + 8, r.height + 8, radius + 4, 2.5, Color.White); } }

    // --- Pour Desk ---

    method light(isLit: bool, isDown: bool, isMarked: bool) { amLit = isLit; amDown = isDown; amMarked = isMarked; }
    // Ce que montre la souris quand elle est dessus.
    method(Pointer) pointer() { return Pointer.Hand; }
    // On l'a choisi.
    method pick() { }
    // La souris l'enfonce ici, ou l'y tient encore ; le garde-t-elle si elle en sort ?
    method grab(x: double, y: double, isFirst: bool) { }
    method(bool) keepsMouse() { return false; }
    // Vers la gauche, -1, ou la droite, 1 : vrai s'il s'en sert. Sinon, on passe à son voisin.
    method(bool) nudge(way: int) { return false; }
    // Garde-t-il pour lui tout ce que fait le joueur, comme une liste ouverte ? `capture` le lui donne alors, et rend vrai s'il s'en est servi.
    method(bool) isCapturing() { return false; }
    method(bool) isWriting() { return false; }
    method(bool) isField() { return false; }
    method(bool) capture(input: Input, x: double, y: double, way: double[]?, isByMouse: bool) { return false; }
    method abandon() { }
}

// Un bouton. On clique dessus, ou on le choisit au clavier ou à la manette.
class Button extends Selectable {
    var text: string = "Bouton";            // ce qui s'écrit dessus
    var size: double = 24;                  // la hauteur des lettres
    var color: Color = rgb(52, 104, 214);
    var textColor: Color = Color.White;
    var font: string = "";                  // un fichier .ttf ; vide : la police habituelle
    var radius: double = 10;                // l'arrondi de ses coins
    var action: ButtonAction = ButtonAction.None;           // ce qu'il fait, en plus de son signal
    var scene: string = "";                 // la scène qu'il ouvre
    let clicked: Signal = Signal { };       // on vient de le choisir

    override method(double[]) natural(hud: Hud) { return [hud.textWidth(text, size, font) + 2 * size, hud.lineHeight(size, font) + 0.8 * size]; }

    override method paint(hud: Hud) {
        let r = rect();
        hud.box(r.x, r.y, r.width, r.height, radius, shaded(color));
        surround(hud, r, radius);
        hud.text(r.x + (r.width - hud.textWidth(text, size, font)) / 2, r.y + (r.height - hud.lineHeight(size, font)) / 2, text, size, inked(textColor), font);
    }
}
