// Un texte que l'on écrit : ses lignes, le curseur, ce qui est choisi, ses couleurs et ses annulations. Rien ici ne se dessine, ni ne lit le clavier.
import editor.code.colors;

private let MOST_UNDO = 2000;               // combien de changements s'annulent

// Un endroit du texte, à partir de 0 : le curseur est devant ce caractère.
struct Place {
    line: int;
    column: int;

    method(bool) isBefore(o: Place) { return line < o.line || line == o.line && column < o.column; }

    // Où il se retrouve après ce changement.
    method(Place) after(c: Change) {
        if (isBefore(c.from) || this == c.from) { return this; }
        let end = c.oldEnd();
        let new = c.end();
        if (isBefore(end)) { return new; }
        return Place { line: line + new.line - end.line, column: if (line == end.line) column + new.column - end.column else column };
    }
}
method(Place) placeAt(line: int, column: int) { return Place { line: line, column: column }; }

// Ce texte, posé là, finit ici.
private method(Place) endOf(from: Place, text: string) {
    let parts = text.split("\n");
    return if (parts.length == 1) placeAt(from.line, from.column + text.length) else placeAt(from.line + parts.length - 1, parts.last().length);
}

// Un morceau de texte remplacé par un autre.
struct Change {
    from: Place;
    old: string;
    new: string;

    method(Place) oldEnd() { return endOf(from, old); }
    method(Place) end() { return endOf(from, new); }
}

// Des changements qui s'annulent ensemble, et où était le curseur.
private class Step {
    var key: string;
    let changes: Change[] = [];
    let caret: Place;
    let anchor: Place;
    var caretAfter: Place;
    var anchorAfter: Place;
}

class Text {
    var lines: string[];
    var caret: Place = placeAt(0, 0);
    var anchor: Place = placeAt(0, 0);      // l'autre bout de ce qui est choisi
    var edits: int = 0;                     // combien de fois il a changé
    var news: Change[] = [];                // ses derniers changements : celui qui les regarde les efface
    let isCode: bool;                       // il a des couleurs
    private var wish: int = -1;             // la colonne où l'on voudrait rester en montant et en descendant
    private let undo: Step[] = [];
    private let redo: Step[] = [];
    private var step: Step? = null;         // celui qui se fait
    private var painted: Painted[] = [];    // les premières lignes, coloriées

    constructor(text: string, isCode: bool) { lines = text.split("\n"); this.isCode = isCode; }

    method(string) whole() { return lines.join("\n"); }
    method(Place) end() { return placeAt(lines.length - 1, lines.last().length); }
    method(string) line() { return lines[caret.line]; }

    // L'endroit permis le plus proche.
    method(Place) fit(p: Place) {
        let l = max(0, min(p.line, lines.length - 1));
        return placeAt(l, if (p.line > l) lines[l].length else if (p.line < l) 0 else max(0, min(p.column, lines[l].length)));
    }

    method(string) part(from: Place, to: Place) {
        if (from.line == to.line) { return lines[from.line].substring(from.column, to.column); }
        return ([lines[from.line].substring(from.column)] + lines.slice(from.line + 1, to.line) + [lines[to.line].substring(0, to.column)]).join("\n");
    }

    // --- Ce qui est choisi ---

    method(Place) low() { return if (anchor.isBefore(caret)) anchor else caret; }
    method(Place) high() { return if (anchor.isBefore(caret)) caret else anchor; }
    method(bool) hasChosen() { return caret != anchor; }
    method(string) chosen() { return part(low(), high()); }
    method choose(from: Place, to: Place) { anchor = fit(from); caret = fit(to); wish = -1; }
    method chooseAll() { choose(placeAt(0, 0), end()); }
    // La ligne entière, et ce qui la sépare de la suivante.
    method chooseLine(line: int) { choose(placeAt(line, 0), if (line + 1 < lines.length) placeAt(line + 1, 0) else end()); }

    // Le nom qui touche cet endroit, de son début à sa fin ; vide s'il n'y en a pas.
    method(Place[2]) wordAt(p: Place) {
        let l = lines[p.line];
        var from = min(p.column, l.length);
        var to = from;
        while (from > 0 && isWordChar(l[from - 1])) { from--; }
        while (to < l.length && isWordChar(l[to])) { to++; }
        return [placeAt(p.line, from), placeAt(p.line, to)];
    }

    // --- Le curseur ---

    // `isKept` : ce qui est choisi s'étend jusque-là.
    method go(to: Place, isKept: bool) {
        caret = fit(to);
        if (!isKept) { anchor = caret; }
        wish = -1;
    }
    method goDown(count: int, isKept: bool) {
        let w = if (wish < 0) caret.column else wish;
        let to = caret.line + count;
        go(if (to < 0) placeAt(0, 0) else if (to >= lines.length) end() else placeAt(to, w), isKept);
        wish = w;
    }
    method goAcross(isBack: bool, isWord: bool, isKept: bool) {
        // Sans Maj, une flèche quitte ce qui est choisi par le bout où elle va.
        if (hasChosen() && !isKept && !isWord) { go(if (isBack) low() else high(), false); return; }
        go(if (isWord) wordFrom(caret, isBack) else beside(caret, isBack), isKept);
    }
    // Au début de la ligne : devant son premier mot, puis à la colonne 0.
    method goHome(isKept: bool) {
        let first = indentOf(line());
        go(placeAt(caret.line, if (caret.column == first) 0 else first), isKept);
    }

    private method(Place) beside(p: Place, isBack: bool) {
        if (isBack) { return if (p.column > 0) placeAt(p.line, p.column - 1) else if (p.line > 0) placeAt(p.line - 1, lines[p.line - 1].length) else p; }
        return if (p.column < lines[p.line].length) placeAt(p.line, p.column + 1) else if (p.line + 1 < lines.length) placeAt(p.line + 1, 0) else p;
    }
    // Un mot plus loin.
    method(Place) wordFrom(p: Place, isBack: bool) {
        let l = lines[p.line];
        if (p.column == (if (isBack) 0 else l.length)) { return beside(p, isBack); }
        var i = p.column;
        let sort = (c: char) => if (c == ' ' || c == '\t') 0 else if (isWordChar(c)) 1 else 2;
        if (isBack) {
            while (i > 0 && sort(l[i - 1]) == 0) { i--; }
            if (i > 0) { let s = sort(l[i - 1]); while (i > 0 && sort(l[i - 1]) == s) { i--; } }
        } else {
            let s = sort(l[i]);
            while (i < l.length && sort(l[i]) == s) { i++; }
            while (i < l.length && sort(l[i]) == 0) { i++; }
        }
        return placeAt(p.line, i);
    }

    // --- Changer ---

    // Fait des changements qui s'annuleront ensemble. Avec la même clé, ils rejoignent ceux d'avant, si le curseur n'a pas bougé entre-temps.
    method act(key: string, work: () => void) {
        if (step != null) { work(); return; }
        let last = if (undo.length > 0) undo.last() else null;
        let isMore = key != "" && last != null && last.key == key && last.caretAfter == caret && last.anchorAfter == anchor;
        let s = if (isMore) last! else Step { key: key, caret: caret, anchor: anchor, caretAfter: caret, anchorAfter: anchor };
        let count = s.changes.length;
        step = s;
        work();
        step = null;
        wish = -1;
        s.caretAfter = caret;
        s.anchorAfter = anchor;
        if (s.changes.length == count) { return; }
        if (!isMore) { undo.push(s); }
        if (undo.length > MOST_UNDO) { undo.removeAt(0); }
        redo.clear();
    }

    // Ce qui vient d'être fait pourra être continué par act() avec cette clé.
    method keep(key: string) { if (undo.length > 0) { undo.last().key = key; } }

    // Remplace ce morceau, dans act(). Le curseur suit le texte.
    method change(from: Place, to: Place, new: string) {
        let old = part(from, to);
        if (old == new) { return; }
        let c = Change { from: from, old: old, new: new };
        apply(c);
        caret = caret.after(c);
        anchor = anchor.after(c);
        let s = step ?? return;
        // Des lettres tapées à la suite ne font qu'un changement.
        if (s.changes.length > 0) {
            let last = s.changes.last();
            if (old == "" && !new.contains("\n") && last.end() == from) { s.changes[s.changes.length - 1].new = last.new + new; return; }
        }
        s.changes.push(c);
    }

    // Remplace ce qui est choisi, et met le curseur derrière.
    method put(text: string) {
        act("", () => {
            let from = low();
            change(from, high(), text);
            go(endOf(from, text), false);
        });
    }

    private method apply(c: Change) {
        let to = c.oldEnd();
        let first = lines[c.from.line].substring(0, c.from.column);
        let last = lines[to.line].substring(to.column);
        let new = c.new.split("\n");
        new[0] = first + new[0];
        new[new.length - 1] = new.last() + last;
        if (new.length == 1 && to.line == c.from.line) { lines[to.line] = new[0]; } else { lines = lines.slice(0, c.from.line) + new + lines.slice(to.line + 1, lines.length); }
        if (painted.length > c.from.line) { painted = painted.slice(0, c.from.line); }
        edits++;
        news.push(c);
    }

    method(bool) canUndo() { return undo.length > 0; }
    method(bool) canRedo() { return redo.length > 0; }
    method undoLast() {
        if (undo.length == 0) { return; }
        let s = undo.pop();
        for (var i = s.changes.length - 1; i >= 0; i--) { let c = s.changes[i]; apply(Change { from: c.from, old: c.new, new: c.old }); }
        caret = s.caret;
        anchor = s.anchor;
        wish = -1;
        redo.push(s);
    }
    method redoLast() {
        if (redo.length == 0) { return; }
        let s = redo.pop();
        for (let c in s.changes) { apply(c); }
        caret = s.caretAfter;
        anchor = s.anchorAfter;
        wish = -1;
        undo.push(s);
    }

    // --- Les couleurs ---

    method(Painted) painting(line: int) {
        while (painted.length <= line) {
            let l = lines[painted.length];
            painted.push(if (isCode) paint(l, painted.length > 0 && painted.last().isBlock) else Painted { runs: [Run { from: 0, to: l.length, paint: Paint.Plain }], isOpen: false, isBlock: false });
        }
        return painted[line];
    }
    // Est-on dans un texte ou un commentaire ?
    method(bool) isQuoted(p: Place) {
        let l = painting(p.line);
        for (let i, r in l.runs) {
            if (!(r.paint is Text or Comment) || p.column <= r.from && !(p.line > 0 && r.from == 0 && painting(p.line - 1).isBlock)) { continue; }
            if (p.column < r.to || p.column == r.to && (r.paint == Paint.Comment || l.isOpen && i == l.runs.length - 1)) { return true; }
        }
        return false;
    }

    // --- Les paires ---

    // La parenthèse, le crochet ou l'accolade qui répond à celui de cet endroit ; null s'il n'y en a pas.
    method(Place?) pairOf(p: Place) {
        let l = lines[p.line];
        if (p.column >= l.length || isQuoted(placeAt(p.line, p.column + 1))) { return null; }
        let c = l[p.column];
        if (let i = "([{".indexOf("${c}")) { return partner(p, c, ")]}"[i], 1); }
        if (let i = ")]}".indexOf("${c}")) { return partner(p, c, "([{"[i], -1); }
        return null;
    }
    private method(Place?) partner(p: Place, own: char, other: char, way: int) {
        var depth = 0;
        var line = p.line;
        var i = p.column;
        while (abs(line - p.line) < 3000) {
            let l = lines[line];
            while (i >= 0 && i < l.length) {
                let c = l[i];
                if ((c == own || c == other) && !isQuoted(placeAt(line, i + 1))) {
                    depth += if (c == own) 1 else -1;
                    if (depth == 0) { return placeAt(line, i); }
                }
                i += way;
            }
            line += way;
            if (line < 0 || line >= lines.length) { break; }
            i = if (way > 0) 0 else lines[line].length - 1;
        }
        return null;
    }

    // --- Chercher ---

    // Où commence chaque « word », dans l'ordre. Sans `isExact`, une majuscule vaut une minuscule.
    method(Place[]) find(word: string, isExact: bool) {
        let all: Place[] = [];
        if (word == "" || word.contains("\n")) { return all; }
        let w = if (isExact) word else word.toLower();
        for (let i, l in lines) {
            var rest = if (isExact) l else l.toLower();
            var at = 0;
            while (let k = rest.indexOf(w)) {
                all.push(placeAt(i, at + k));
                at += k + w.length;
                rest = rest.substring(k + w.length);
            }
        }
        return all;
    }
}

// Combien de blancs commencent cette ligne.
method(int) indentOf(line: string) {
    var i = 0;
    while (i < line.length && (line[i] == ' ' || line[i] == '\t')) { i++; }
    return i;
}

test "changer, annuler et refaire" {
    let t = Text("un\ndeux\ntrois", true);
    t.choose(placeAt(0, 1), placeAt(2, 2));
    check(t.chosen() == "n\ndeux\ntr");
    t.put("X\nY");
    check(t.whole() == "uX\nYois" && t.caret == placeAt(1, 1) && !t.hasChosen());
    t.undoLast();
    check(t.whole() == "un\ndeux\ntrois" && t.caret == placeAt(2, 2) && t.anchor == placeAt(0, 1));
    t.redoLast();
    check(t.whole() == "uX\nYois" && t.caret == placeAt(1, 1));
    check(!t.canRedo() && t.canUndo());
}

test "le curseur suit le texte qui change ailleurs" {
    let t = Text("aaa bbb\nccc", false);
    t.go(placeAt(0, 6), false);
    t.act("", () => { t.change(placeAt(0, 0), placeAt(0, 3), "a\nb"); });
    check(t.whole() == "a\nb bbb\nccc" && t.caret == placeAt(1, 4));
    t.go(placeAt(2, 1), false);
    t.act("", () => { t.change(placeAt(0, 0), placeAt(1, 1), ""); });
    check(t.whole() == " bbb\nccc" && t.caret == placeAt(1, 1));
}

test "d'un mot à l'autre" {
    let t = Text("let x = joueur.vie;", true);
    t.go(placeAt(0, 0), false);
    let stops: int[] = [];
    while (t.caret != t.end()) { t.goAcross(false, true, false); stops.push(t.caret.column); }
    check(stops == [4, 6, 8, 14, 15, 18, 19]);
    stops.clear();
    while (t.caret.column > 0) { t.goAcross(true, true, false); stops.push(t.caret.column); }
    check(stops == [18, 15, 14, 8, 6, 4, 0]);
}

test "monter et descendre garde la colonne" {
    let t = Text("une longue ligne\nx\nune autre ligne", false);
    t.go(placeAt(0, 10), false);
    t.goDown(1, false);
    check(t.caret == placeAt(1, 1));
    t.goDown(1, false);
    check(t.caret == placeAt(2, 10));
    t.goDown(5, true);
    check(t.caret == t.end() && t.anchor == placeAt(2, 10));
}

test "les paires passent par-dessus les textes" {
    let t = Text("a(\")\", '(', [1]) // )\n{\n}", true);
    check(t.pairOf(placeAt(0, 1)) == placeAt(0, 15));
    check(t.pairOf(placeAt(0, 15)) == placeAt(0, 1));
    check(t.pairOf(placeAt(1, 0)) == placeAt(2, 0));
    check(t.pairOf(placeAt(0, 3)) == null);
    check(t.isQuoted(placeAt(0, 3)) && !t.isQuoted(placeAt(0, 5)) && t.isQuoted(placeAt(0, 21)) && !t.isQuoted(placeAt(0, 2)));
}

test "chercher" {
    let t = Text("Vie vie\nlavie", false);
    check(t.find("vie", false) == [placeAt(0, 0), placeAt(0, 4), placeAt(1, 2)]);
    check(t.find("vie", true) == [placeAt(0, 4), placeAt(1, 2)]);
    check(t.find("", false).length == 0);
}
