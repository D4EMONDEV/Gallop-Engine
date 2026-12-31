// Ce qui s'ouvre au-dessus du code : ce qui peut suivre, la méthode que l'on appelle, et ce qui est sous la souris, avec ses fautes et de quoi les corriger.
import editor.code.colors;
import editor.code.page;
import editor.code.server;
import editor.code.text;
import editor.code.tracker;
import editor.editor;
import editor.look;
import editor.panels;
import platform.input;

private let ROWS = 9;                       // combien de propositions se voient
private let TALL = 23.0;
private let REST = 0.35;                    // la souris doit s'arrêter, en secondes

// Ce que l'on dit de cet endroit.
private class About {
    let from: Place;
    let to: Place;
    let marks: Mark[];                      // les fautes qu'il y a là
    var value: string = "";                 // ce que vaut ce nom, quand le jeu est arrêté là
    var fixes: Fix[] = [];
    var code: string[] = [];                // sa déclaration,
    var words: string = "";                 // et ce qui l'explique
    var isPinned: bool = false;             // montré par une touche : la souris n'y est pour rien

    method(bool) isEmpty() { return value == "" && marks.length == 0 && code.length == 0 && words == ""; }
}

// Une faute, coupée en lignes.
private struct Block { isAdvice: bool; title: string[]; help: string[]; }

class Cards {
    private var offers: Offer[] = [];       // tout ce que propose Gallop,
    private var fitting: Offer[] = [];      // et ce qui va avec les lettres déjà tapées
    private var from: Place? = null;        // où commence ce mot ; null si rien ne se propose
    private var wordOf: string = "";        // celles qui ont servi à choisir
    private var at: int = 0;
    private var skip: int = 0;              // la première que l'on voit
    private var usage: Usage? = null;
    private var usageOf: int = -1;          // l'état du texte et du curseur quand on l'a demandée
    private var isAsking: bool = false;
    private var about: About? = null;
    private var restAt: double = 0;         // depuis quand la souris ne bouge plus
    private var askedFor: Place? = null;    // le mot dont on attend l'explication
    private var areas: Area[] = [];

    // La souris est-elle sur l'une d'elles ? Le texte dessous ne la voit alors pas.
    method(bool) has(x: double, y: double) { return areas.any(a => a.has(x, y)); }
    method close() { from = null; about = null; usage = null; askedFor = null; }
    method(bool) isOffering() { return from != null; }
    method(string[]) names() { return if (from == null) [] else fitting.map(o => o.name); }
    method(string) says() { return if (let a = about) (if (a.value != "") a.value else if (a.marks.length > 0) a.marks[0].text else if (a.code.length > 0) a.code[0] else a.words) else ""; }
    method(string) shows() { return usage?.text ?? ""; }

    // --- Compléter ---

    // On vient de taper cela.
    method typed(ed: Editor, p: Page, s: string) {
        about = null;
        let c = s[s.length - 1];
        if (c == '(' || c == ',' || c == ')') { askUsage(ed, p); }
        let word = p.text.wordAt(p.text.caret);
        let isFirst = isWordChar(c) && !isDigit(c) && word[0].column == p.text.caret.column - 1;
        if (from == null && (isFirst || c == '.')) { complete(ed, p); }
    }

    method complete(ed: Editor, p: Page) {
        let start = p.text.wordAt(p.text.caret)[0];
        ed.codes.server.complete(p, p.text.caret, all => {
            // La réponse vient un peu plus tard : on est peut-être déjà ailleurs.
            if (all.length == 0 || !isStill(p, start)) { return; }
            offers = all;
            from = start;
            wordOf = "?";
            follow(p);
        });
    }
    private static method(bool) isStill(p: Page, start: Place) { return p.text.wordAt(p.text.caret)[0] == start && !p.text.hasChosen(); }

    // La liste suit ce que l'on tape.
    private method follow(p: Page) {
        let start = from ?? return;
        if (!isStill(p, start)) { from = null; return; }
        let word = p.text.part(start, p.text.caret);
        if (word == wordOf) { return; }
        wordOf = word;
        at = 0;
        skip = 0;
        let low = word.toLower();
        let ranked: string[] = [];
        let byKey: Offer[string] = [];
        for (let i, o in offers) {
            let name = o.name.toLower();
            if (!name.contains(low)) { continue; }
            let rank = if (o.name.startsWith(word)) 0 else if (name.startsWith(low)) 1 else 2;
            let key = "${rank}${o.order} ${i}";
            ranked.push(key);
            byKey[key] = o;
        }
        ranked.sort();
        fitting = ranked.map(k => byKey[k]!);
        // Plus rien à proposer, ou le mot est déjà entier.
        if (fitting.length == 0 || fitting.length == 1 && fitting[0].name == word) { from = null; }
    }

    private method accept(ed: Editor, p: Page, o: Offer) {
        let t = p.text;
        let start = from ?? return;
        from = null;
        let hole = o.text.indexOf("$0");
        var s = o.text.replace("$0", "");
        // La parenthèse est déjà là.
        let hasCall = t.caret.column < t.line().length && t.line()[t.caret.column] == '(' && s.contains("(");
        if (hasCall) { s = s.substring(0, s.indexOf("(")!); }
        t.act("", () => {
            t.change(start, t.caret, s);
            t.go(placeAt(start.line, start.column + (if (hasCall) s.length else hole ?? s.length)), false);
            for (let e in o.more) { t.change(t.fit(e.from), t.fit(e.to), e.text); }
        });
        p.settle();
        if (hole != null && !hasCall) { askUsage(ed, p); }
    }

    // La méthode que l'on appelle, ses paramètres, et lequel on écrit.
    private method askUsage(ed: Editor, p: Page) {
        usageOf = stateOf(p);
        isAsking = true;
        ed.codes.server.usage(p, p.text.caret, u => { isAsking = false; usage = u; });
    }
    private static method(int) stateOf(p: Page) { return wrap(p.text.edits * 1000003 + p.text.caret.line * 10007 + p.text.caret.column); }

    // --- À chaque image ---

    // Prend les touches qui servent à une liste ouverte. Rend vrai si elles ne doivent rien faire d'autre.
    method(bool) take(ed: Editor, p: Page) {
        let input = ed.ui.input;
        if (from != null) {
            let step = (if (input.wasTyped(Key.Down)) 1 else 0) - (if (input.wasTyped(Key.Up)) 1 else 0) + ((if (input.wasTyped(Key.PageDown)) 1 else 0) - (if (input.wasTyped(Key.PageUp)) 1 else 0)) * ROWS;
            if (step != 0) {
                at = if (abs(step) == 1) (at + step + fitting.length) % fitting.length else max(0, min(at + step, fitting.length - 1));
                skip = max(min(skip, at), at - ROWS + 1);
                return true;
            }
            if (input.wasPressed(Key.Escape)) { from = null; return true; }
            if (input.wasPressed(Key.Enter) || input.wasPressed(Key.Tab)) {
                // Le mot est déjà écrit tel quel : Entrée va à la ligne.
                if (input.wasPressed(Key.Enter) && fitting[at].text == wordOf) { from = null; return false; }
                accept(ed, p, fitting[at]);
                return true;
            }
        }
        if (input.wasPressed(Key.Escape) && (about != null || usage != null)) { about = null; usage = null; return true; }
        return false;
    }

    method watch(ed: Editor, p: Page) {
        follow(p);
        if (!p.isFocused) { from = null; usage = null; }
        if (usage != null && !isAsking && stateOf(p) != usageOf) { askUsage(ed, p); }
        rest(ed, p);
    }

    // La souris s'attarde sur un mot : on l'explique.
    private method rest(ed: Editor, p: Page) {
        let ui = ed.ui;
        if (ui.movedX != 0 || ui.movedY != 0) { restAt = clock(); }
        if (let a = about) {
            // Il reste tant que la souris est sur le mot, sur sa carte, ou entre les deux.
            if (a.isPinned) { if (p.text.caret != a.from) { about = null; } return; }
            let w = p.seen(a.from);
            let wide = area(w.x - 6, w.y - 4, max(w.width, (a.to.column - a.from.column) * w.width) + 12, w.height + 8);
            if (!wide.has(ui.x, ui.y) && !has(ui.x, ui.y)) { about = null; askedFor = null; }
            return;
        }
        if (!p.isOnLetter(ui) || from != null || ui.isBusy() || ui.isDragging()) { askedFor = null; return; }
        let at = p.under(ui, true);
        let marks = p.marks.filter(m => !at.isBefore(m.from) && (at.isBefore(m.to) || at == m.from));
        let word = p.text.wordAt(at);
        let start = if (marks.length > 0) marks[0].from else word[0];
        if (askedFor != null && askedFor != start) { askedFor = null; }
        if (clock() - restAt < REST || askedFor == start) { return; }
        askedFor = start;
        show(ed, p, About { from: start, to: if (marks.length > 0) marks[0].to else word[1], marks: marks }, word);
    }

    // Montre cette faute, là où l'on vient d'aller.
    method point(ed: Editor, p: Page, m: Mark) { show(ed, p, About { from: m.from, to: m.to, marks: p.marks.filter(o => !o.isUnused && o.from == m.from), isPinned: true }, p.text.wordAt(m.from)); }

    private method show(ed: Editor, p: Page, a: About, word: Place[2]) {
        let server = ed.codes.server;
        let isStill = () => askedFor == a.from || a.isPinned;
        let tracker = ed.codes.tracker;
        let expression = if (tracker.isHalted()) expressionAt(p.text.lines[word[0].line], word[0].column) else "";
        if (expression != "" && !p.text.isQuoted(placeAt(word[0].line, word[0].column + 1))) {
            tracker.read(expression, v => { if (let found = v) { a.value = "${expression} = ${if (found.text.length > 62) found.text.substring(0, 61) + "…" else found.brief()}"; if (isStill()) { about = a; } } });
        }
        if (a.marks.length > 0) { about = a; server.fixes(p, a.marks[0], all => { a.fixes = all; }); }
        if (word[0] == word[1] || p.text.isQuoted(placeAt(word[0].line, word[0].column + 1))) { return; }
        server.explain(p, word[0], text => {
            let parts = text.split("```");
            if (parts.length > 2) { a.code = parts[1].split("\n").filter(l => l != "gallop" && l != ""); }
            a.words = parts.last().trim().replace("`", "");
            if (!a.isEmpty() && isStill()) { about = a; }
        });
    }

    // --- Dessiner ---

    method draw(ed: Editor, p: Page, view: Area) {
        areas = [];
        if (usage != null) { drawUsage(ed.ui, p, view); }
        if (about != null) { drawAbout(ed, p, view); }
        if (from != null) { drawOffers(ed, p, view); }
    }

    // Une carte de cette taille près de ce mot : dessous, ou dessus s'il n'y a pas la place, ou si l'on préfère.
    private method(Area) card(ui: Ui, p: Page, at: Place, view: Area, width: double, height: double, isAbove: bool) {
        let w = p.seen(at);
        let hasRoom = if (isAbove) w.y - height - 4 > view.y else w.bottom() + height + 4 < view.bottom();
        let y = if (isAbove == hasRoom) w.y - height - 3 else w.bottom() + 3;
        let a = area(max(view.x + 6, min(w.x - 8, view.right() - width - 16)), max(view.y + 4, y), width, height);
        ui.shadow(a);
        ui.box(a, Ink.Raised.color(), 7);
        ui.frame(a, Ink.Line.color(), 7);
        areas.push(a);
        return a;
    }

    private method drawOffers(ed: Editor, p: Page, view: Area) {
        let ui = ed.ui;
        let count = min(ROWS, fitting.length);
        let now = fitting[at];
        let words = if (now.help == "") [] else ui.wrap(firstWords(now.help), SMALL, Face.Plain, 440);
        let lines = words.slice(0, min(3, words.length));
        let wide = min(470, view.width - 24);
        let a = card(ui, p, from!, view, wide, count * TALL + 8 + (if (lines.length > 0) lines.length * 16 + 10 else 0), false);
        if (ui.isOver(a) && ui.input.wheel != 0) { skip = max(0, min(skip - round(ui.input.wheel) * 3, fitting.length - count)); }
        for (let i in 0..<count) {
            let o = fitting[skip + i];
            let r = area(a.x + 4, a.y + 4 + i * TALL, a.width - 8, TALL);
            ui.put("offer ${o.name}", r);
            if (skip + i == at) { ui.box(r, Ink.Chosen.color(), 5); } else if (ui.isOver(r)) { ui.box(r, Ink.Hover.color(), 5); }
            let look = lookOf(o.sort);
            let b = area(r.x + 4, r.y + 4, 15, 15);
            ui.box(b, Ink.Field.color(), 3);
            ui.centered(b, look.letter, 10.5, look.ink.color(), Face.Code);
            let nameWide = ui.textWidth(o.name, NORMAL, Face.Code);
            ui.label(area(r.x + 27, r.y, r.width - 30, TALL), o.name, NORMAL, Ink.Text.color(), Face.Code);
            let right = if (o.module != "") "import ${o.module}" else o.detail;
            let room = r.width - nameWide - 52;
            if (right != "" && room > 40) {
                let w = min(room, ui.textWidth(right, SMALL, Face.Code));
                ui.label(area(r.right() - w - 8, r.y, w + 1, TALL), right, SMALL, (if (o.module != "") Ink.Blue else Ink.Pale).color(), Face.Code);
            }
            if (ui.isOver(r)) { ui.show(Pointer.Hand); if (ui.wasClicked(r)) { accept(ed, p, o); return; } }
        }
        if (fitting.length > count) {
            let long = max(16, count * TALL * count / fitting.length);
            ui.box(area(a.right() - 5, a.y + 4 + (count * TALL - long) * skip / (fitting.length - count), 3, long), Ink.Faint.color(), 1);
        }
        if (lines.length == 0) { return; }
        let y = a.y + 8 + count * TALL;
        ui.rect(area(a.x + 8, y - 1, a.width - 16, 1), Ink.Line.color());
        for (let i, l in lines) { ui.label(area(a.x + 12, y + 4 + i * 16, a.width - 24, 16), l, SMALL, Ink.Pale.color()); }
    }

    private method drawUsage(ui: Ui, p: Page, view: Area) {
        let u = usage!;
        let w = ui.textWidth("0", SMALL + 1, Face.Code);
        let words = if (u.help == "") [] else ui.wrap(firstWords(u.help), SMALL, Face.Plain, 480);
        let lines = words.slice(0, min(3, words.length));
        let more = if (u.count > 1) "${u.rank + 1} sur ${u.count}" else "";
        let wide = min(max(u.text.length * w + 24 + (if (more == "") 0 else 70), (lines.map(l => ui.textWidth(l, SMALL)).max() ?? 0) + 24), view.width - 24);
        let a = card(ui, p, p.text.caret, view, wide, 28 + (if (lines.length > 0) lines.length * 16 + 6 else 0), true);
        ui.within(a.inner(4), () => {
            // Trop longue, elle glisse pour que son paramètre du moment se voie.
            let x = a.x + 12 - max(0, u.to * w - wide + 60);
            if (u.to > u.from) { ui.box(area(x + u.from * w - 3, a.y + 5, (u.to - u.from) * w + 6, 18), Ink.Chosen.color(), 4); }
            Page.line(ui, x, a.y + 6, u.text, SMALL + 1);
            if (more != "") { ui.label(area(a.right() - 62, a.y, 60, 28), more, SMALL, Ink.Faint.color()); }
            for (let i, l in lines) { ui.label(area(a.x + 12, a.y + 26 + i * 16, a.width - 20, 16), l, SMALL, Ink.Pale.color()); }
        });
    }

    private method drawAbout(ed: Editor, p: Page, view: Area) {
        let ui = ed.ui;
        let n = about!;
        let room = min(560, view.width - 60);
        // Au-delà de trois fautes au même endroit, les autres viennent sans doute de la première.
        let blocks = n.marks.slice(0, min(3, n.marks.length)).map(m => Block { isAdvice: m.isAdvice, title: ui.wrap(m.text, NORMAL, Face.Bold, room),
            help: (if (m.why == "") [] else ui.wrap("Pourquoi : ${m.why}", NORMAL, Face.Plain, room)) + (if (m.help == "") [] else ui.wrap("Solution : ${m.help}", NORMAL, Face.Plain, room)) });
        let title = blocks.map(b => b.title).flatten();
        let help = blocks.map(b => b.help).flatten();
        let code = (if (n.value == "") [] else [n.value]) + n.code.slice(0, min(14, n.code.length));
        let words = if (n.words == "") [] else ui.wrap(n.words, NORMAL, Face.Plain, room);
        let widths = title.map(l => ui.textWidth(l, NORMAL, Face.Bold)) + help.map(l => ui.textWidth(l, NORMAL)) + words.map(l => ui.textWidth(l, NORMAL))
            + code.map(l => ui.textWidth(l, NORMAL, Face.Code)) + [n.fixes.map(f => ui.textWidth(f.title, NORMAL) + 32).sum()];
        let hasBoth = n.marks.length > 0 && code.length + words.length > 0;
        let tall = title.length * 20 + help.length * 19 + max(0, blocks.length - 1) * 8 + (if (n.fixes.length > 0) 38 else 0) + (if (hasBoth) 13 else 0) + code.length * 20 + words.length * 19 + 16;
        let a = card(ui, p, n.from, view, min(room, widths.max() ?? 0) + 30, tall, false);
        var y = a.y + 8;
        let x = a.x + 15;
        ui.within(a.inner(2), () => {
            for (let i, b in blocks) {
                if (i > 0) { y += 8; }
                ui.box(area(a.x + 5, y + 1, 3, b.title.length * 20 + b.help.length * 19 - 2), (if (b.isAdvice) Ink.Yellow else Ink.Bad).color(), 1);
                for (let l in b.title) { ui.label(area(x, y, a.width, 20), l, NORMAL, Ink.Text.color(), Face.Bold); y += 20; }
                for (let l in b.help) { ui.label(area(x, y, a.width, 19), l, NORMAL, Ink.Pale.color()); y += 19; }
            }
            if (n.fixes.length > 0) {
                var left = x;
                for (let i, f in n.fixes) {
                    let b = area(left, y + 7, ui.textWidth(f.title, NORMAL) + 24, 25);
                    if (ui.button(b, f.title, i == 0, true)) { about = null; ed.codes.apply(ed, f.edits, false); return; }
                    left = b.right() + 8;
                }
                y += 38;
            }
            if (hasBoth) { ui.rect(area(x, y + 6, a.width - 30, 1), Ink.Line.color()); y += 13; }
            for (let l in code) { Page.line(ui, x, y + 2, l, NORMAL); y += 20; }
            for (let l in words) { ui.label(area(x, y, a.width, 19), l, NORMAL, Ink.Pale.color()); y += 19; }
        });
    }
}

// Ce qu'une explication dit d'abord, sans sa déclaration ni ses guillemets de code.
private method(string) firstWords(markdown: string) { return markdown.split("```").last().trim().split("\n\n")[0].replace("`", "").replace("\n", " "); }

private struct SortLook { letter: string; ink: Ink; }
private method(SortLook) lookOf(s: Sort) {
    return match (s) {
        Method => SortLook { letter: "m", ink: Ink.Violet }; Name => SortLook { letter: "x", ink: Ink.Blue }; Type => SortLook { letter: "T", ink: Ink.Yellow };
        Case => SortLook { letter: "c", ink: Ink.Good }; Constant => SortLook { letter: "C", ink: Ink.Sky }; Word => SortLook { letter: "#", ink: Ink.Pale };
        File => SortLook { letter: "f", ink: Ink.Steel };
    };
}
