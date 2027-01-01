// Un onglet de code : ce que l'on voit de son texte, et ce que l'on y fait à la souris et au clavier.
import editor.code.cards;
import editor.code.colors;
import editor.code.finder;
import editor.code.server;
import editor.code.text;
import editor.code.tracker;
import editor.code.typing;
import editor.editor;
import editor.look;
import editor.panels;
import platform.input;

private let PAD = 8.0;                      // au-dessus de la première ligne
private let MAP = 88.0;                     // la largeur du plan, à droite,
private let MAP_LINE = 2.5;                 // et la hauteur de ses lignes
private let MOST_CHAINS = 8;                // combien de champs d'autres objets se montrent d'eux-mêmes quand le jeu est arrêté
private let POINTS = 24.0;                  // à gauche des numéros, les points d'arrêt
private let NEAR = 2;                       // combien de lignes restent visibles autour du curseur

// Ce que la souris choisit en glissant : des caractères, des mots ou des lignes.
private enum Grain { Letter, Word, Line }

class Page {
    var path: string;                       // « spin.gp » ; complet si ce fichier n'est pas du jeu
    let text: Text;
    let isLocked: bool;                     // un fichier du moteur, d'un paquet, ou écrit par l'éditeur : il se lit seulement
    var isFocused: bool = true;             // c'est lui qui reçoit le clavier
    var isChanged: bool = false;            // depuis qu'il a été enregistré
    var date: string = "";                  // celle du fichier, quand on l'a lu ou enregistré ; vide s'il n'existe pas
    var isStale: bool = false;              // un autre programme l'a changé, et ce que l'on a tapé ici n'est pas enregistré
    private var saved: string[];            // ce que contient le fichier
    private let hasReturns: bool;           // ses lignes finissent comme celles de Windows
    private let tracker: Tracker;
    private let pills: string[][int] = [];              // ce que valent les noms d'une ligne, quand le jeu est arrêté là,
    private var pillsOf: int[2] = [-1, -1];             // et de quel arrêt, dans quel texte
    let finder: Finder = Finder { };
    let cards: Cards = Cards { };

    // Ce qu'en sait « gallop lsp » : voir server.gp.
    var marks: Mark[] = [];
    var sent: int = -1;                     // text.edits du dernier texte envoyé,
    var awaited: int = 0;                   // combien de textes attendent encore leurs fautes,
    let since: Change[] = [];               // et ce qui a changé depuis le dernier

    // Ce que l'on en voit.
    private var view: Area = area(0, 0, 0, 0);          // tout, sauf les bandeaux du haut ;
    private var code: Area = area(0, 0, 0, 0);          // le texte seul
    private var size: double = 13;
    private var cell: double = 8;                       // la largeur d'une lettre : toutes ont la même
    private var tall: double = 21;                      // la hauteur d'une ligne
    private var top: double = 0;                        // de combien il a défilé,
    private var left: double = 0;                       // et vers la droite
    private var caretSeen: Place = placeAt(0, 0);
    private var movedAt: double = 0;                    // quand le curseur a bougé : il ne clignote pas aussitôt
    private var isCentred: bool = false;                // la prochaine image le met au milieu
    private var grain: Grain = Grain.Letter;
    private var origin: Place[2] = [placeAt(0, 0), placeAt(0, 0)];
    private var widest: int = 0;                        // la plus longue ligne,
    private var widestOf: int = -1;                     // de quel text.edits
    private var lineCopied: string = "";                // une ligne entière, copiée sans rien choisir

    constructor(path: string, content: string, isLocked: bool, tracker: Tracker) {
        this.path = path;
        this.tracker = tracker;
        this.isLocked = isLocked;
        let r = content.contains("\r\n");
        hasReturns = r;
        let t = Text(if (r) content.replace("\r\n", "\n") else content, path.endsWith(".gp"));
        text = t;
        saved = t.lines.copy();
    }

    method(string) name() { return path.substring((path.lastIndexOf("/") ?? -1) + 1); }

    // Ce qui va dans le fichier.
    method(string) content() { return if (hasReturns) text.lines.join("\r\n") else text.whole(); }
    method keep(date: string) { saved = text.lines.copy(); isChanged = false; isStale = false; this.date = date; }

    // Prend ce texte à la place du sien : un autre programme l'a écrit. Cela s'annule.
    method take(content: string) {
        let new = content.replace("\r\n", "\n");
        if (new == text.whole()) { return; }
        let caret = text.caret;
        // Seulement les lignes qui diffèrent : les points d'arrêt restent où ils sont.
        let now = new.split("\n");
        let old = text.lines;
        let most = min(old.length, now.length) - 1;
        var first = 0;
        while (first < most && old[first] == now[first]) { first++; }
        var last = 0;
        while (last < most - first && old[old.length - 1 - last] == now[now.length - 1 - last]) { last++; }
        let end = old.length - 1 - last;
        text.act("", () => { text.change(placeAt(first, 0), placeAt(end, old[end].length), now.slice(first, now.length - last).join("\n")); });
        text.go(caret, false);
        settle();
    }

    // Après chaque changement : les fautes suivent le texte, en attendant celles du nouveau.
    method settle() {
        if (text.news.length == 0) { return; }
        for (let c in text.news) {
            for (let i, m in marks) { marks[i].from = m.from.after(c); marks[i].to = m.to.after(c); }
            since.push(c);
            tracker.follow(path, c);
        }
        text.news = [];
        isChanged = text.lines != saved;
    }

    // --- Où est quoi ---

    // Une tabulation prend la place de quatre lettres.
    private static method(int) cells(line: string, column: int) { return if (line.contains("\t")) column + 3 * line.substring(0, column).filter(c => c == '\t').length else column; }
    private method(double) xOf(p: Place) { return code.x - left + cells(text.lines[p.line], p.column) * cell; }
    private method(double) yOf(line: int) { return view.y + PAD + line * tall - top; }

    // Où l'on voit cette lettre.
    method(Area) seen(p: Place) { return area(xOf(p), yOf(p.line), cell, tall); }

    // L'endroit qui est sous la souris : le plus proche entre deux lettres, ou, avec `isOn`, devant la lettre qu'elle montre.
    method(Place) under(ui: Ui, isOn: bool) {
        let line = max(0, min(int((ui.y - view.y - PAD + top) / tall), text.lines.length - 1));
        let l = text.lines[line];
        let at = floor((ui.x - code.x + left) / cell + (if (isOn) 0 else 0.5));
        var i = 0;
        var c = 0;
        while (i < l.length && c < at) { c += if (l[i] == '\t') 4 else 1; i++; }
        return placeAt(line, i);
    }
    method(bool) isOnCode(ui: Ui) { return ui.isOver(code) && !cards.has(ui.x, ui.y); }
    // La souris est-elle vraiment sur une lettre de cette ligne ?
    method(bool) isOnLetter(ui: Ui) {
        let p = under(ui, true);
        return isOnCode(ui) && ui.y < yOf(text.lines.length) && p.column < text.lines[p.line].length;
    }
    method(double) lineHeight() { return tall; }
    method(double) letterWidth() { return cell; }
    method(double) letterSize() { return size; }

    // Va au début de cette ligne ; le texte ne défile que si on ne la voyait pas.
    method see(line: int) {
        let at = text.fit(placeAt(line, 0));
        let to = placeAt(at.line, indentOf(text.lines[at.line]));
        let y = yOf(at.line);
        if (y < view.y + tall || y > view.bottom() - tall * 3) { goTo(to, to); } else { text.go(to, false); isFocused = true; }
    }

    // Montre cet endroit au milieu, et le choisit.
    method goTo(from: Place, to: Place) { text.choose(from, to); isCentred = true; isFocused = true; }
    method(double) offset() { return top; }
    method slideTo(offset: double) { top = offset; caretSeen = text.caret; }

    // --- Une image ---

    method draw(ed: Editor, a: Area) {
        let ui = ed.ui;
        size = ed.codes.size;
        cell = ui.textWidth("0000000000", size, Face.Code) / 10;
        tall = floor(size * 1.65);
        ui.box(a, Ink.Field.color(), 7);
        let hasKeys = isFocused && !ui.isWriting();       // avant que la barre du haut ne prenne Entrée ou Échap
        view = banners(ed, a);
        view = finder.draw(ed, this, view);
        let digits = max(3, "${text.lines.length}".length);
        let hasMap = view.width > 640 && text.lines.length > 20;
        code = view.afterLeft(digits * cell + 26 + (if (text.isCode) POINTS else 8)).beforeRight(if (hasMap) MAP + 14 else 14);
        ui.put("code", code);
        if (hasKeys) { ui.listen(); keys(ed); }
        cards.watch(ed, this);
        mouse(ed);
        settle();
        slide();
        ui.within(view, () => paintLines(ui, hasKeys));
        if (text.isCode && path != "components.gp") { points(ed); }
        bars(ui, hasMap);
        cards.draw(ed, this, view);
    }

    // En haut : ce fichier se lit seulement, ou un autre programme l'a changé.
    private method(Area) banners(ed: Editor, a: Area) {
        let ui = ed.ui;
        if (!isLocked && !isStale) { return a; }
        let b = area(a.x + 6, a.y + 6, a.width - 12, 30);
        ui.box(b, Ink.Raised.color(), 6);
        ui.box(area(b.x, b.y + 5, 3, 20), (if (isStale) Ink.Yellow else Ink.Steel).color(), 1);
        let words = if (isStale) "Un autre programme a changé ce fichier." else if (path == "components.gp") "L'éditeur écrit ce fichier lui-même : il se lit seulement."
            else "Ce fichier n'est pas dans ton jeu : il se lit seulement.";
        ui.label(b.afterLeft(14).beforeRight(if (isStale) 330 else 8), words, NORMAL, Ink.Pale.color());
        if (isStale) {
            let row = area(b.right() - 322, b.y + 3, 318, 24);
            if (ui.button(row.share(0, 2, 6), "Relire le fichier")) { ed.codes.reload(ed, this); }
            if (ui.button(row.share(1, 2, 6), "Garder ce qui est ici")) { isStale = false; date = ed.codes.dateOf(this); }
        }
        return a.belowTop(40);
    }

    // --- La souris ---

    private method mouse(ed: Editor) {
        let ui = ed.ui;
        let input = ui.input;
        let isControl = input.isDown(Key.Control);
        if (ui.isOver(view) && !cards.has(ui.x, ui.y)) {
            if (isControl) { if (input.wheel != 0) { ed.codes.zoom(input.wheel); } }
            else if (input.isDown(Key.Shift)) { left -= input.wheel * cell * 6; }
            else { top -= input.wheel * tall * 3; left += input.across * cell * 6; }
        }
        if (isOnCode(ui)) { ui.show(if (isControl && isOnLetter(ui)) Pointer.Hand else Pointer.Text); }
        let isPressed = !cards.has(ui.x, ui.y);
        let before = if (text.isCode) POINTS else 0;
        let numbers = area(view.x + before, view.y, code.x - view.x - before, view.height);
        if (isPressed && ui.wasClicked(view)) { isFocused = true; }
        // Une ligne entière, par son numéro.
        if (isPressed && ui.hold("lines", numbers) || ui.isHeld("lines")) {
            let line = under(ui, false).line;
            if (ui.wasClicked(numbers)) { origin = [placeAt(line, 0), placeAt(line, 0)]; }
            text.choose(if (line < origin[0].line) placeAt(origin[0].line + 1, 0) else origin[0], placeAt(if (line < origin[0].line) line else line + 1, 0));
            calm();
            return;
        }
        if (isPressed && ui.wasRightClicked(code)) {
            isFocused = true;
            let p = under(ui, false);
            if (!text.hasChosen() || p.isBefore(text.low()) || text.high().isBefore(p)) { text.go(p, false); calm(); }
            ed.codes.ask(ed, this, ui.x, ui.y);
            return;
        }
        if (!(isPressed && ui.hold("code", code) || ui.isHeld("code"))) { return; }
        if (ui.wasClicked(code)) {
            cards.close();
            if (isControl) { if (isOnLetter(ui)) { ed.codes.goToDeclaration(ed, this, under(ui, true)); } return; }
            let p = under(ui, false);
            grain = if (input.clicks >= 3) Grain.Line else if (input.clicks == 2) Grain.Word else Grain.Letter;
            if (grain == Grain.Letter) { text.go(p, input.isDown(Key.Shift)); } else { origin = wide(if (grain == Grain.Word) under(ui, true) else p); text.choose(origin[0], origin[1]); }
            calm();
            return;
        }
        if (!ui.isDragging() || isControl) { return; }
        // Au-delà du bord, le texte défile.
        if (ui.y < view.y) { top -= (view.y - ui.y) * ed.elapsed * 12; } else if (ui.y > view.bottom()) { top += (ui.y - view.bottom()) * ed.elapsed * 12; }
        if (ui.x < code.x) { left -= (code.x - ui.x) * ed.elapsed * 12; } else if (ui.x > code.right()) { left += (ui.x - code.right()) * ed.elapsed * 12; }
        clamp();
        if (grain == Grain.Letter) { text.go(under(ui, false), true); }
        else {
            let w = wide(under(ui, false));
            if (w[0].isBefore(origin[0])) { text.choose(origin[1], w[0]); } else { text.choose(origin[0], w[1]); }
        }
        calm();
    }
    // Le mot, ou la ligne, de cet endroit.
    private method(Place[2]) wide(p: Place) {
        if (grain == Grain.Line) { return [placeAt(p.line, 0), text.fit(placeAt(p.line + 1, 0))]; }
        let w = text.wordAt(p);
        return if (w[0] != w[1]) w else [p, text.fit(placeAt(p.line, p.column + 1))];
    }
    // Le curseur est là où l'on vient de cliquer : le texte ne défile pas pour le montrer.
    private method calm() { caretSeen = text.caret; movedAt = clock(); }

    // --- Le clavier ---

    private method keys(ed: Editor) {
        let ui = ed.ui;
        let input = ui.input;
        let t = text;
        let isShift = input.isDown(Key.Shift);
        // Windows dit Ctrl et Alt ensemble pour AltGr, qui écrit « { » sur un clavier français.
        let isAlt = input.isDown(Key.Alt);
        let isControl = input.isDown(Key.Control) && !isAlt;
        if (cards.take(ed, this)) { return; }
        if (isControl) {
            if (input.wasTyped(Key.Left)) { t.goAcross(true, true, isShift); }
            if (input.wasTyped(Key.Right)) { t.goAcross(false, true, isShift); }
            if (input.wasPressed(Key.Home)) { t.go(placeAt(0, 0), isShift); }
            if (input.wasPressed(Key.End)) { t.go(t.end(), isShift); }
            if (input.wasTyped(Key.Up)) { top -= tall; }
            if (input.wasTyped(Key.Down)) { top += tall; }
            if (input.wasPressed(Key.A)) { t.chooseAll(); calm(); }
            if (input.wasPressed(Key.C)) { copy(ui); }
            if (input.wasPressed(Key.F)) { finder.open(ui, this, false); }
            if (input.wasPressed(Key.H)) { finder.open(ui, this, !isLocked); }
            if (input.wasPressed(Key.G)) { ed.codes.askLine(ed, this); }
            if (isLocked) { return; }
            if (input.wasTyped(Key.Y) || input.wasTyped(Key.Z) && isShift) { t.redoLast(); } else if (input.wasTyped(Key.Z)) { t.undoLast(); }
            if (input.wasPressed(Key.X)) { copy(ui); t.cutChosen(); }
            if (input.wasTyped(Key.V)) { paste(ui); }
            if (input.wasTyped(Key.D)) { t.duplicate(); }
            if (input.wasTyped(Key.Backspace)) { t.erase(true, true); }
            if (input.wasTyped(Key.Delete)) { t.erase(false, true); }
            // « / » est sur la touche « : » d'un clavier français.
            if (t.isCode && (input.wasTyped('/') || input.wasTyped(':'))) { t.comment(); }
            if (input.wasPressed(Key.Space)) { cards.complete(ed, this); }
            return;
        }
        if (input.wasTyped(Key.Left) && !isAlt) { t.goAcross(true, false, isShift); }
        if (input.wasTyped(Key.Right) && !isAlt) { t.goAcross(false, false, isShift); }
        if (input.wasTyped(Key.Up)) { if (isAlt) { if (!isLocked) { t.moveLines(true); } } else { t.goDown(-1, isShift); } }
        if (input.wasTyped(Key.Down)) { if (isAlt) { if (!isLocked) { t.moveLines(false); } } else { t.goDown(1, isShift); } }
        let page = max(1, int(view.height / tall) - 2);
        if (input.wasTyped(Key.PageUp)) { t.goDown(-page, isShift); top -= page * tall; }
        if (input.wasTyped(Key.PageDown)) { t.goDown(page, isShift); top += page * tall; }
        if (input.wasTyped(Key.Home)) { t.goHome(isShift); }
        if (input.wasTyped(Key.End)) { t.go(placeAt(t.caret.line, t.line().length), isShift); }
        if (input.wasPressed(Key.F3)) { finder.next(this, isShift); }
        if (input.wasPressed(Key.F8)) { nextMark(ed, isShift); }
        if (input.wasPressed(Key.F2)) { ed.codes.askRename(ed, this); }
        if (input.wasPressed(Key.F9)) { togglePoint(ed, t.caret.line); }
        if (input.wasPressed(Key.Escape)) { if (finder.isOpen) { finder.isOpen = false; } else if (t.hasChosen()) { t.go(t.caret, false); } }
        if (isLocked) { return; }
        if (input.typed != "") {
            t.write(input.typed);
            settle();
            cards.typed(ed, this, input.typed);
        }
        if (input.wasTyped(Key.Enter)) { t.enter(); }
        if (input.wasTyped(Key.Tab)) { t.indent(isShift); }
        if (input.wasTyped(Key.Backspace)) { t.erase(true, false); }
        if (input.wasTyped(Key.Delete)) { t.erase(false, false); }
    }

    method copy(ui: Ui) {
        let s = text.copied();
        lineCopied = if (text.hasChosen()) "" else s;
        ui.screen.copy(s);
    }
    method cut(ui: Ui) { copy(ui); text.cutChosen(); }
    method paste(ui: Ui) { let s = ui.screen.copied(); if (s != "") { text.paste(s, s == lineCopied); } }

    // La faute suivante, ou celle d'avant ; après la dernière, la première.
    method nextMark(ed: Editor, isBack: bool) {
        let all = marks.filter(m => !m.isUnused);
        if (all.length == 0) { return; }
        all.sortBy(m => m.from.line * 100000 + m.from.column);
        let at = text.caret;
        let m = if (isBack) all.filter(m => m.from.isBefore(at)) else all.filter(m => at.isBefore(m.from));
        let to = if (m.length == 0) (if (isBack) all.last() else all[0]) else if (isBack) m.last() else m[0];
        goTo(to.from, to.from);
        cards.point(ed, this, to);
    }

    // --- Défiler ---

    private method clamp() {
        let all = text.lines.length * tall + PAD * 2;
        // La dernière ligne peut monter jusqu'au milieu.
        top = max(0, min(top, if (all <= view.height) 0 else all - view.height * 0.5));
        if (widestOf != text.edits) { widestOf = text.edits; widest = text.lines.map(l => l.length).max() ?? 0; }
        left = max(0, min(left, (widest + 8) * cell - code.width));
    }

    private method slide() {
        let c = text.caret;
        if (isCentred && view.height > 0) {
            isCentred = false;
            top = c.line * tall - view.height / 2 + tall;
            left = 0;
            caretSeen = placeAt(-1, 0);
        }
        if (c != caretSeen) {
            caretSeen = c;
            movedAt = clock();
            let y = PAD + c.line * tall;
            top = max(min(top, y - NEAR * tall), y + (NEAR + 1) * tall - view.height);
            let x = cells(text.lines[c.line], c.column) * cell;
            left = max(min(left, x - 4 * cell), x + 6 * cell - code.width);
        }
        clamp();
    }

    // --- Le pas à pas ---

    method togglePoint(ed: Editor, line: int) {
        if (!text.isCode || path == "components.gp") { return; }
        tracker.toggle(path, line, text.lines[line]);
        if (ed.isRunning() && !tracker.isOn() && tracker.stopAt(path, line) != null) { ed.note("Relance le jeu pour qu'il s'arrête à ce point", false); }
    }

    // Un point d'arrêt : creux s'il ne sert pas en ce moment, avec un trait s'il a une condition, carré s'il ne fait qu'écrire.
    static method dot(ui: Ui, x: double, y: double, s: Stop) {
        let color = (if (s.problem != "") Ink.Faint else Ink.Bad).color();
        if (s.words != "") { ui.box(area(x - 4.5, y - 4.5, 9, 9), color, 2); } else { ui.circle(x, y, 5.5, color); }
        if (!s.isOn || s.problem != "") { if (s.words != "") { ui.box(area(x - 3, y - 3, 6, 6), Ink.Field.color(), 1); } else { ui.circle(x, y, 4, Ink.Field.color()); } }
        else if (s.condition != "") { ui.rect(area(x - 2.5, y - 1, 5, 2), Ink.Text.color()); }
    }

    // Les points d'arrêt, à gauche des numéros. Un clic en met un, ou l'enlève.
    private method points(ed: Editor) {
        let ui = ed.ui;
        let zone = view.atLeft(POINTS);
        ui.put("points", zone);
        ui.within(zone, () => { for (let s in tracker.stops) { if (s.path == path) {
            dot(ui, zone.x + 13, yOf(s.line) + tall / 2, s);
            if (s.problem != "") { ui.explain(area(zone.x, yOf(s.line), POINTS, tall), s.problem); }
        } } });
        if (!ui.isOver(zone) || ui.isBusy() || cards.has(ui.x, ui.y)) { return; }
        ui.show(Pointer.Hand);
        if (ui.y < yOf(0) || ui.y >= yOf(text.lines.length)) { return; }
        let line = under(ui, true).line;
        let s = tracker.stopAt(path, line);
        if (s == null) { ui.circle(zone.x + 13, yOf(line) + tall / 2, 5.5, rgb(244, 112, 108, 90)); }
        if (ui.wasClicked(zone)) { togglePoint(ed, line); }
        if (ui.wasRightClicked(zone)) {
            if (s == null) { togglePoint(ed, line); }
            if (let now = tracker.stopAt(path, line)) { ed.askStop(now, ui.x, ui.y); }
        }
    }

    // Le jeu est arrêté là : la ligne ressort, et ce que valent ses noms s'écrit derrière.
    private method paintHalt(ui: Ui, down: double) {
        let c = tracker.current() ?? return;
        if (c.path != path || c.line >= text.lines.length) { return; }
        let isLast = tracker.call == 0 || !tracker.calls.slice(0, tracker.call).any(o => o.isOurs);
        let isWrong = tracker.fault != "" && isLast;
        let band = area(view.x + 4, yOf(c.line), code.right() - view.x - 4, tall);
        ui.box(band, if (isWrong) rgb(98, 40, 46) else (if (isLast) Ink.Chosen else Ink.Raised).color(), 4);
        if (pillsOf[0] != tracker.version || pillsOf[1] != text.edits) { pillsOf = [tracker.version, text.edits]; findPills(c.line); }
        for (let line, all in pills) {
            var x = xOf(placeAt(line, text.lines[line].length)) + 16;
            for (let s in all) {
                let b = area(x, yOf(line) + 2, ui.textWidth(s, size - 1.5, Face.Code) + 14, tall - 4);
                ui.within(area(code.x, view.y, code.width, view.height), () => {
                    ui.box(b, (if (line == c.line) Ink.Field else Ink.Chosen).color(), 8);
                    ui.text(b.x + 7, yOf(line) + down + 1, s, size - 1.5, Ink.Blue.color(), Face.Code);
                });
                x = b.right() + 6;
            }
        }
        if (isWrong) {
            let x = xOf(placeAt(c.line, text.lines[c.line].length)) + 16 + (if (let all = pills[c.line]) all.map(s => ui.textWidth(s, size - 1.5, Face.Code) + 20).sum() else 0);
            ui.label(area(x, yOf(c.line), max(0, code.right() - x - 6), tall), tracker.fault, NORMAL, Ink.Text.color());
        }
    }

    // Chaque nom se montre une fois : à la dernière ligne qui s'en sert, entre le début de la méthode et celle où l'on est.
    private method findPills(line: int) {
        pills.clear();
        let known: string[string] = [];
        let learn = (v: Value) => { if (v.text != "" && v.text.length <= 28 && known[v.name] == null) { known[v.name] = v.brief(); } };
        for (let v in tracker.values) { if (v.path != "static") { learn(v); } }
        let own = tracker.values.find(v => v.path == "this");
        if (own != null) { for (let v in own.parts) { learn(v); } }
        var i = line;
        let chains: string[] = [];
        while (i >= 0) {
            let l = text.lines[i];
            var from = 0;
            while (from < l.length) {
                if (!isNamed(l[from])) { from++; continue; }
                var to = from;
                while (to < l.length && isNamed(l[to])) { to++; }
                let name = l.substring(from, to);
                // Le champ d'un autre objet : « entity().rotation.y ».
                let chain = if (to < l.length && l[to] == '.' || chains.length >= MOST_CHAINS) "" else expressionAt(l, from);
                if (chain.contains(".") && !chain.startsWith("this.") && !chains.contains(chain) && !text.isQuoted(placeAt(i, from + 1))) { chains.push(chain); glance(chain, i); }
                let isField = from > 0 && l[from - 1] == '.' && !l.substring(0, from).endsWith("this.");
                if (let v = known[name]) {
                    if (!isField && !text.isQuoted(placeAt(i, from + 1))) {
                        known.remove(name);
                        pill(i, "${name} = ${v}");
                    }
                }
                from = to;
            }
            if (l.contains("method") || l.contains("constructor") || l.contains("destructor") || l.startsWith("test ")) { return; }
            i--;
        }
    }

    private method pill(line: int, s: string) { if (let all = pills[line]) { all.push(s); } else { pills[line] = [s]; } }
    // Demande ce que vaut ce champ ; il se montrera à son tour, si l'on en est encore là.
    private method glance(chain: string, line: int) {
        let now = pillsOf;
        tracker.read(chain, v => { if (let found = v) { if (pillsOf == now && found.text.length <= 28) { pill(line, "${chain.replace("entity().", "")} = ${found.brief()}"); } } });
    }

    // --- Dessiner ---

    private static method(Ink) inkOf(p: Paint) { return match (p) { Plain => Ink.Text; Word => Ink.Blue; Type => Ink.Steel; Text => Ink.Good; Number => Ink.Yellow; Comment => Ink.Faint; }; }

    // Une ligne de code, en couleurs, hors de toute page.
    static method line(ui: Ui, x: double, y: double, text: string, size: double) {
        let w = ui.textWidth("0000000000", size, Face.Code) / 10;
        for (let r in paint(text, false).runs) { ui.text(x + r.from * w, y, text.substring(r.from, r.to), size, inkOf(r.paint).color(), Face.Code); }
    }

    private method paintLines(ui: Ui, hasKeys: bool) {
        let t = text;
        let first = max(0, int((top - PAD) / tall));
        let last = min(t.lines.length - 1, int((top + view.height) / tall));
        let down = (tall - ui.textHeight(size, Face.Code)) / 2;
        let low = t.low();
        let high = t.high();
        paintHalt(ui, down);
        for (let i in first..last) {
            let isNow = i == t.caret.line;
            let n = "${i + 1}";
            ui.text(code.x - 18 - n.length * cell, yOf(i) + down, n, size, (if (isNow) Ink.Pale else Ink.Faint).color(), Face.Code);
        }
        ui.within(area(code.x - 4, view.y, code.width + 4, view.height), () => {
            if (hasKeys && low == high) { ui.box(area(code.x - 4, yOf(t.caret.line), code.width + 4, tall), rgb(255, 255, 255, 9), 4); }
            // Ce qui est choisi ; une ligne prise jusqu'au bout déborde un peu.
            if (low != high) {
                for (let i in max(first, low.line)..min(last, high.line)) {
                    let l = xOf(placeAt(i, if (i == low.line) low.column else 0));
                    let r = xOf(placeAt(i, if (i == high.line) high.column else t.lines[i].length)) + (if (i < high.line) cell * 0.6 else 0);
                    ui.rect(area(l, yOf(i), r - l, tall), (if (hasKeys) Ink.Chosen else Ink.Raised).color());
                }
            }
            finder.paint(ui, this, first, last);
            if (hasKeys && low == high) { pair(ui); }
            let from = int(left / cell) - 4;
            let to = from + int(code.width / cell) + 12;
            for (let i in first..last) {
                let l = t.lines[i];
                let hasTabs = l.contains("\t");
                for (let r in t.painting(i).runs) {
                    if (r.to < from && !hasTabs) { continue; }
                    if (r.from > to) { break; }
                    let a = if (hasTabs) r.from else max(r.from, from);
                    let s = l.substring(a, min(r.to, to));
                    ui.text(xOf(placeAt(i, a)), yOf(i) + down, if (hasTabs) s.replace("\t", "    ") else s, size, inkOf(r.paint).color(), Face.Code);
                }
            }
            for (let m in marks) { if (m.from.line >= first && m.from.line <= last) { underline(ui, m); } }
            if (ui.input.isDown(Key.Control) && isOnLetter(ui)) {
                let w = t.wordAt(under(ui, true));
                if (w[0] != w[1]) { ui.rect(area(xOf(w[0]), yOf(w[0].line) + tall - 3, xOf(w[1]) - xOf(w[0]), 1), Ink.Blue.color()); }
            }
            if (hasKeys && turning(clock() - movedAt, 1.06) < 0.6) { ui.rect(area(xOf(t.caret) - 0.8, yOf(t.caret.line) + 1, 1.7, tall - 2), Ink.Blue.color()); }
        });
    }

    // La parenthèse près du curseur, et celle qui lui répond.
    private method pair(ui: Ui) {
        for (let back in 0..1) {
            let p = placeAt(text.caret.line, text.caret.column - back);
            if (p.column < 0) { return; }
            let o = text.pairOf(p) ?? continue;
            for (let e in [p, o]) { ui.frame(area(xOf(e) - 1, yOf(e.line) + 1, cell + 2, tall - 2), Ink.Faint.color(), 3); }
            return;
        }
    }

    // Une vague sous une faute ; ce qui ne sert à rien pâlit.
    private method underline(ui: Ui, m: Mark) {
        let x = xOf(m.from);
        let wide = max(cell, if (m.to.line == m.from.line) xOf(m.to) - x else xOf(placeAt(m.from.line, text.lines[m.from.line].length)) - x);
        let y = yOf(m.from.line);
        if (m.isUnused) { let g = Ink.Field.color(); ui.rect(area(x, y, wide, tall), rgb(g.red(), g.green(), g.blue(), 130)); return; }
        let color = (if (m.isAdvice) Ink.Yellow else Ink.Bad).color();
        var at = 0.0;
        while (at < min(wide, code.width * 2)) {
            let to = min(at + 3, wide);
            let isUp = int(at / 3) % 2 == 0;
            ui.line(x + at, y + tall - (if (isUp) 2 else 4), x + to, y + tall - (if (isUp) 4 else 2), 1.2, color);
            at += 3;
        }
    }

    // Les barres pour défiler, avec les fautes à leur hauteur, et le plan du fichier.
    private method bars(ui: Ui, hasMap: bool) {
        let all = text.lines.length * tall + PAD * 2;
        let most = max(0, if (all <= view.height) 0 else all - view.height * 0.5);
        let bar = area(view.right() - 11, view.y + 2, 9, view.height - 4);
        if (most > 0) {
            let long = max(28, bar.height * view.height / (most + view.height));
            let isMine = ui.hold("code bar", bar);
            if (isMine && ui.movedY != 0) { top += ui.movedY * most / max(1, bar.height - long); clamp(); }
            ui.box(area(bar.x + 1, bar.y + (bar.height - long) * top / most, 7, long), (if (isMine || ui.isOver(bar)) Ink.Faint else Ink.Raised).color(), 3);
        }
        for (let m in marks) {
            if (m.isUnused) { continue; }
            let y = bar.y + (PAD + m.from.line * tall) / max(all, bar.height) * bar.height;
            ui.rect(area(bar.x + 1, y, 7, 3), (if (m.isAdvice) Ink.Yellow else Ink.Bad).color());
        }
        let over = (widest + 8) * cell - code.width;
        if (over > 0) {
            let flat = area(code.x, view.bottom() - 10, code.width, 8);
            let long = max(28, flat.width * code.width / (over + code.width));
            let isMine = ui.hold("code flat bar", flat);
            if (isMine && ui.movedX != 0) { left += ui.movedX * over / max(1, flat.width - long); clamp(); }
            if (isMine || ui.isOver(code) || left > 0) { ui.box(area(flat.x + (flat.width - long) * left / over, flat.y, long, 6), (if (isMine || ui.isOver(flat)) Ink.Faint else Ink.Raised).color(), 3); }
        }
        if (hasMap) { map(ui, area(view.right() - MAP - 12, view.y + 6, MAP, view.height - 12)); }
    }

    private method map(ui: Ui, a: Area) {
        let count = text.lines.length;
        // Un long fichier y défile aussi, à son pas.
        let long = count * MAP_LINE;
        let most = max(1, count * tall + PAD * 2 - view.height * 0.5);
        let shift = if (long <= a.height) 0 else (long - a.height) * min(1, top / most);
        let isMine = ui.hold("code map", a);
        if (isMine) { top = (ui.y - a.y + shift) / MAP_LINE * tall - view.height / 2; clamp(); }
        let seen = area(a.x - 4, a.y - shift + (top - PAD) / tall * MAP_LINE, a.width + 4, view.height / tall * MAP_LINE);
        ui.within(area(a.x - 4, a.y - 2, a.width + 4, a.height + 4), () => {
            if (isMine || ui.isOver(a)) { ui.box(seen, rgb(255, 255, 255, 14), 3); }
            let first = int(shift / MAP_LINE);
            for (let i in first..min(count - 1, first + int(a.height / MAP_LINE))) {
                let l = text.lines[i];
                for (let r in text.painting(i).runs) {
                    let from = r.from + (if (r.paint == Paint.Plain) indentOf(l.substring(r.from, r.to)) else 0);
                    if (from >= r.to || from * 0.85 > a.width) { continue; }
                    let c = inkOf(r.paint).color();
                    ui.rect(area(a.x + from * 0.85, a.y - shift + i * MAP_LINE, (r.to - from) * 0.85, 1.5), rgb(c.red(), c.green(), c.blue(), 105));
                }
            }
        });
    }
}
