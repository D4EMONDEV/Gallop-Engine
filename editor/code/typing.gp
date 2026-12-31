// Écrire du code : le retrait des lignes, les paires de guillemets et de parenthèses, et ce qui se fait sur des lignes entières.
import editor.code.colors;
import editor.code.text;

private let STEP = 4;                       // un retrait
private let OPEN = "([{\"";
private let CLOSE = ")]}\"";

private method(string) blanks(count: int) { return "".alignLeft(count); }

// Ce que l'on vient de taper au clavier.
method Text.write(s: string) {
    if (s.length != 1) { put(s); return; }
    let c = s[0];
    let next = if (caret.column < line().length) line()[caret.column] else ' ';
    let before = if (caret.column > 0) line()[caret.column - 1] else ' ';
    let pair = OPEN.indexOf(s);
    // Taper une parenthèse autour de ce qui est choisi l'entoure.
    if (hasChosen() && pair != null) {
        let from = low();
        let inside = chosen();
        act("", () => {
            put(s + inside + "${CLOSE[pair]}");
            choose(placeAt(from.line, from.column + 1), placeAt(caret.line, caret.column - 1));
        });
        return;
    }
    let isQuoted = isQuoted(caret);
    // Celle qui ferme est déjà là : on passe par-dessus.
    if (!hasChosen() && next == c && CLOSE.contains(s) && (c != '"' || isQuoted && before != '\\')) { go(placeAt(caret.line, caret.column + 1), false); return; }
    // Un mot tapé d'un trait s'annule d'un coup ; le suivant, à part.
    let isNew = c != ' ' && before == ' ';
    let key = if (c == ' ' || isWordChar(c)) "write" else "write other";
    act(if (isNew) "" else key, () => {
        let from = low();
        change(from, high(), s);
        go(placeAt(from.line, from.column + 1), false);
        let isFree = isCode && !isQuoted && (next == ' ' || CLOSE.contains("${next}") || next == ';' || next == ',');
        if (pair != null && isFree && !(c == '"' && (isWordChar(before) || before == '"'))) {
            change(caret, caret, "${CLOSE[pair]}");
            go(placeAt(from.line, from.column + 1), false);
        }
        if (c == '}' && !isQuoted) { closeBlock(this); }
    });
    if (isNew) { keep("write"); }
}

// Une accolade qui ferme se range sous la ligne de celle qui ouvre.
private method closeBlock(t: Text) {
    let at = placeAt(t.caret.line, t.caret.column - 1);
    if (indentOf(t.line()) != at.column) { return; }
    let from = t.pairOf(at) ?? return;
    let indent = indentOf(t.lines[from.line]);
    t.change(placeAt(at.line, 0), at, blanks(indent));
}

// Entrée.
method Text.enter() {
    act("", () => {
        let isOpen = isCode && !isQuoted(low());
        change(low(), high(), "");
        let l = line();
        let at = caret.column;
        let indent = min(indentOf(l), at);
        let before = l.substring(0, at).trim();
        let after = l.substring(at).trim();
        // Une ligne sans rien ne garde pas ses blancs.
        let from = placeAt(caret.line, if (before == "") 0 else at);
        let to = placeAt(caret.line, at + indentOf(l.substring(at)));
        let i = if (before == "") null else "([{".indexOf("${before.last()}");
        if (isOpen && i != null) {
            let isPair = after != "" && after[0] == ")]}"[i];
            change(from, to, "\n" + blanks(indent + STEP) + (if (isPair) "\n" + blanks(indent) else ""));
            go(placeAt(from.line + 1, indent + STEP), false);
            return;
        }
        change(from, to, "\n" + blanks(indent));
        go(placeAt(from.line + 1, indent), false);
    });
}

// Efface ce qui est choisi, sinon le caractère d'avant, ou d'après ; ou tout un mot.
method Text.erase(isBack: bool, isWord: bool) {
    if (hasChosen()) { put(""); return; }
    var from = caret;
    var to = caret;
    let l = line();
    let at = caret.column;
    if (isWord) { if (isBack) { from = wordFrom(caret, true); } else { to = wordFrom(caret, false); } }
    else if (isBack) {
        if (at == 0) { if (caret.line == 0) { return; } from = placeAt(caret.line - 1, lines[caret.line - 1].length); }
        else if (at <= indentOf(l) && !l.contains("\t")) { from = placeAt(caret.line, (at - 1) / STEP * STEP); }
        else {
            from = placeAt(caret.line, at - 1);
            // Une paire vide s'efface ensemble.
            let i = OPEN.indexOf("${l[at - 1]}");
            if (isCode && i != null && at < l.length && l[at] == CLOSE[i]) { to = placeAt(caret.line, at + 1); }
        }
    } else if (at < l.length) { to = placeAt(caret.line, at + 1); }
    else if (caret.line + 1 < lines.length) { to = placeAt(caret.line + 1, 0); }
    act(if (isWord) "" else if (isBack) "erase back" else "erase", () => { change(from, to, ""); go(from, false); });
}

// Les lignes que touche ce qui est choisi : de la première à la dernière.
method(int[2]) Text.touched() {
    let last = high();
    return [low().line, if (last.column == 0 && last.line > low().line) last.line - 1 else last.line];
}

// Tab, et Maj + Tab : change le retrait des lignes choisies, ou avance jusqu'au suivant.
method Text.indent(isLess: bool) {
    let t = touched();
    if (!isLess && low().line == high().line) { put(blanks(STEP - low().column % STEP)); return; }
    act("", () => {
        for (let i in t[0]..t[1]) {
            let l = lines[i];
            let now = indentOf(l);
            if (isLess) { change(placeAt(i, 0), placeAt(i, if (l.startsWith("\t")) 1 else min(now, if (now % STEP == 0) STEP else now % STEP)), ""); }
            else if (l.trim() != "") {
                let isStart = anchor == placeAt(i, 0) || caret == placeAt(i, 0);
                change(placeAt(i, 0), placeAt(i, 0), blanks(STEP));
                // Ce qui est choisi commence toujours au début de la ligne.
                if (isStart) { if (anchor.isBefore(caret)) { anchor = low(); } }
            }
        }
    });
}

// Met ces lignes en commentaire, ou les en sort si elles y sont toutes.
method Text.comment() {
    let t = touched();
    let all = (t[0]..t[1]).toArray().filter(i => lines[i].trim() != "");
    if (all.length == 0) { return; }
    act("", () => {
        if (all.all(i => lines[i].trim().startsWith("//"))) {
            for (let i in all) {
                let from = indentOf(lines[i]);
                change(placeAt(i, from), placeAt(i, from + (if (lines[i].substring(from).startsWith("// ")) 3 else 2)), "");
            }
            return;
        }
        let column = all.map(i => indentOf(lines[i])).min()!;
        for (let i in all) { change(placeAt(i, column), placeAt(i, column), "// "); }
    });
}

// Recopie ces lignes juste dessous, et y va.
method Text.duplicate() {
    let t = touched();
    let count = t[1] - t[0] + 1;
    act("", () => {
        let from = anchor;
        let to = caret;
        let end = placeAt(t[1], lines[t[1]].length);
        change(end, end, "\n" + lines.slice(t[0], t[1] + 1).join("\n"));
        anchor = placeAt(from.line + count, from.column);
        caret = placeAt(to.line + count, to.column);
    });
}

// Échange ces lignes avec celle d'avant, ou celle d'après.
method Text.moveLines(isUp: bool) {
    let t = touched();
    if (isUp && t[0] == 0 || !isUp && t[1] == lines.length - 1) { return; }
    let way = if (isUp) -1 else 1;
    act(if (isUp) "up" else "down", () => {
        let from = anchor;
        let to = caret;
        let first = if (isUp) t[0] - 1 else t[0];
        let last = if (isUp) t[1] else t[1] + 1;
        let own = lines.slice(t[0], t[1] + 1);
        change(placeAt(first, 0), placeAt(last, lines[last].length), (if (isUp) own + [lines[first]] else [lines[last]] + own).join("\n"));
        anchor = placeAt(from.line + way, from.column);
        caret = placeAt(to.line + way, to.column);
        anchor = fit(anchor);
        caret = fit(caret);
    });
}

// Ce que copierait Ctrl C : ce qui est choisi, ou toute la ligne.
method(string) Text.copied() { return if (hasChosen()) chosen() else line() + "\n"; }
method Text.cutChosen() {
    if (!hasChosen()) {
        let i = caret.line;
        act("", () => {
            if (i + 1 < lines.length) { change(placeAt(i, 0), placeAt(i + 1, 0), ""); }
            else { change(if (i > 0) placeAt(i - 1, lines[i - 1].length) else placeAt(0, 0), placeAt(i, lines[i].length), ""); }
        });
        go(placeAt(min(i, lines.length - 1), 0), false);
        return;
    }
    put("");
}
// `isLine` : une ligne entière, copiée sans rien choisir, se pose au-dessus de celle-ci.
method Text.paste(text: string, isLine: bool) {
    let clean = text.replace("\r\n", "\n").replace("\r", "\n");
    if (!isLine || hasChosen()) { put(clean); return; }
    act("", () => {
        let to = placeAt(caret.line + clean.split("\n").length - 1, caret.column);
        change(placeAt(caret.line, 0), placeAt(caret.line, 0), clean);
        go(to, false);
    });
}

private method(Text) textOf(s: string) {
    // « | » y marque le curseur, et « [ » l'autre bout de ce qui est choisi, s'il y en a un.
    let t = Text(s.replace("|", "").replace("[[", ""), true);
    let place = (mark: string) => {
        let i = s.indexOf(mark) ?? return null;
        let before = s.substring(0, i).replace("|", "").replace("[[", "").split("\n");
        return placeAt(before.length - 1, before.last().length);
    };
    let caret = place("|")!;
    t.choose(place("[[") ?? caret, caret);
    return t;
}
private method(string) shown(t: Text) {
    var s = "";
    for (let i, l in t.lines) {
        if (i > 0) { s += "\n"; }
        for (let c in 0..l.length) {
            if (t.hasChosen() && t.anchor == placeAt(i, c)) { s += "[["; }
            if (t.caret == placeAt(i, c)) { s += "|"; }
            if (c < l.length) { s += l[c]; }
        }
    }
    return s;
}
private method(string) typed(s: string, keys: string) {
    let t = textOf(s);
    for (let c in keys) { if (c == '\n') { t.enter(); } else if (c == '<') { t.erase(true, false); } else { t.write("${c}"); } }
    return shown(t);
}

test "les paires se ferment, et s'effacent ensemble" {
    check(typed("say|;", "(") == "say(|);");
    check(typed("say|;", "()") == "say()|;");
    check(typed("say|;", "(\"a\")") == "say(\"a\")|;");
    check(typed("say|;", "(<") == "say|;");
    check(typed("|abc", "(") == "(|abc");
    check(typed("// l|", "'(") == "// l'(|");
    check(typed("a [[b| c", "(") == "a ([[b|) c");
    check(typed("say(\"a\\|\")", "\"") == "say(\"a\\\"|\")");
}

test "Entrée garde le retrait" {
    check(typed("    a;|", "\n") == "    a;\n    |");
    check(typed("if (x) {|", "\n") == "if (x) {\n    |");
    check(typed("if (x) {|}", "\na") == "if (x) {\n    a|\n}");
    check(typed("    |", "\n") == "\n    |");
    check(typed("// ici {|", "\n") == "// ici {\n|");
    check(typed("    a|   b", "\n") == "    a\n    |b");
}

test "une accolade se range sous celle qui ouvre" {
    check(typed("    if (x) {\n        a;\n        |", "}") == "    if (x) {\n        a;\n    }|");
    check(typed("    if (x) {|\n    }\n", "\n") == "    if (x) {\n        |\n    }\n");
}

test "un mot tapé s'annule d'un coup" {
    let t = textOf("|");
    for (let c in "let vie") { t.write("${c}"); }
    t.undoLast();
    check(shown(t) == "let |");
    t.undoLast();
    check(shown(t) == "|");
    t.redoLast();
    t.redoLast();
    check(shown(t) == "let vie|");
}

test "Tab et Maj + Tab" {
    check(typed("  |a", "") == "  |a");
    let t = textOf("  |a");
    t.indent(false);
    check(shown(t) == "    |a");
    let u = textOf("[[a\n\n  b\n|c");
    u.indent(false);
    check(u.whole() == "    a\n\n      b\nc" && u.chosen() == "    a\n\n      b\n");
    u.indent(true);
    check(u.whole() == "a\n\n    b\nc");
    u.indent(true);
    check(u.whole() == "a\n\nb\nc");
}

test "les commentaires vont et viennent" {
    let t = textOf("    [[a;\n\n        b|;");
    t.comment();
    check(t.whole() == "    // a;\n\n    //     b;");
    t.comment();
    check(shown(t) == "    [[a;\n\n        b|;");
}

test "recopier, déplacer, couper et coller des lignes" {
    let t = textOf("un\nde|ux\ntrois");
    t.duplicate();
    check(shown(t) == "un\ndeux\nde|ux\ntrois");
    t.moveLines(false);
    check(shown(t) == "un\ndeux\ntrois\nde|ux");
    t.moveLines(false);
    t.moveLines(true);
    t.moveLines(true);
    check(shown(t) == "un\nde|ux\ndeux\ntrois");
    let line = t.copied();
    t.cutChosen();
    check(shown(t) == "un\n|deux\ntrois");
    t.goDown(1, false);
    t.paste(line, true);
    check(shown(t) == "un\ndeux\ndeux\n|trois");
    for (let i in 1..6) { t.undoLast(); }
    check(shown(t) == "un\nde|ux\ntrois");
    let last = textOf("a\nb|");
    last.cutChosen();
    check(shown(last) == "|a");
}
