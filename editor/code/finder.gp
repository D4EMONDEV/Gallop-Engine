// Chercher dans un code, et remplacer : une barre en haut de sa page.
import editor.code.page;
import editor.code.text;
import editor.editor;
import editor.look;
import editor.panels;

class Finder {
    var isOpen: bool = false;
    private var hasOther: bool = false;     // on remplace aussi
    private var word: string = "";
    private var other: string = "";
    private var isExact: bool = false;      // les majuscules comptent
    private var found: Place[] = [];
    private var foundOf: string = "";       // ce qui a été cherché, et dans quel texte

    // Ce que l'on cherche est d'abord ce qui est choisi.
    method open(ui: Ui, p: Page, hasOther: bool) {
        isOpen = true;
        this.hasOther = hasOther;
        let s = p.text.chosen();
        if (s != "" && !s.contains("\n")) { word = s; }
        ui.focus("find in code");
    }

    private method look(p: Page) {
        let of = "${p.text.edits} ${isExact} ${word}";
        if (of == foundOf) { return; }
        foundOf = of;
        found = p.text.find(word, isExact);
    }

    private method choose(p: Page, i: int) { p.goTo(found[i], placeAt(found[i].line, found[i].column + word.length)); }

    // Va au suivant, ou à celui d'avant ; après le dernier, le premier.
    method next(p: Page, isBack: bool) {
        look(p);
        if (found.length == 0) { return; }
        let at = p.text.low();
        if (isBack) { choose(p, (rankOf(at) + found.length - 1) % found.length); return; }
        choose(p, rankOf(if (p.text.hasChosen()) placeAt(at.line, at.column + 1) else at) % found.length);
    }
    // Combien commencent avant cet endroit.
    private method(int) rankOf(at: Place) { return found.filter(f => f.isBefore(at)).length; }

    private method(int?) now(p: Page) {
        let i = found.indexOf(p.text.low()) ?? return null;
        return if (p.text.high() == placeAt(found[i].line, found[i].column + word.length)) i else null;
    }

    method replaceOne(p: Page) {
        look(p);
        if (now(p) != null) { p.text.put(other); p.settle(); }
        next(p, false);
    }
    method replaceAll(p: Page) {
        look(p);
        let all = found.copy();
        p.text.act("", () => { for (var i = all.length - 1; i >= 0; i--) { p.text.change(all[i], placeAt(all[i].line, all[i].column + word.length), other); } });
        p.settle();
    }

    // Rend la place qui reste dessous.
    method(Area) draw(ed: Editor, p: Page, a: Area) {
        if (!isOpen) { return a; }
        let ui = ed.ui;
        let b = area(a.x + 6, a.y + 6, a.width - 12, if (hasOther) 66 else 36);
        ui.box(b, Ink.Panel.color(), 7);
        let field = area(b.x + 6, b.y + 5, min(320, b.width - 230), ROW);
        let isMine = ui.isWriting();
        ui.search("find in code", field, word, "Chercher dans ce fichier", s => { word = s; });
        let live = ui.valueOf("find in code", word);
        if (live != word) {
            word = live;
            look(p);
            // On va aussitôt au premier qui suit.
            if (found.length > 0) { choose(p, rankOf(p.text.low()) % found.length); }
        }
        look(p);
        let input = ui.input;
        if (input.wasPressed(Key.Escape) && isMine) { isOpen = false; return a; }
        if (input.wasPressed(Key.Enter) && isMine) { next(p, input.isDown(Key.Shift)); ui.focus("find in code"); }
        var x = field.right() + 8;
        let tool = (s: Sign, help: string, isOn: bool, isActive: bool) => { let t = area(x, field.y, 28, ROW); x += 30; return ui.tool(t, s, help, isOn, isActive); };
        if (tool(Sign.Up, "Celui d'avant (Maj F3)", false, found.length > 0)) { next(p, true); }
        if (tool(Sign.Down, "Le suivant (F3)", false, found.length > 0)) { next(p, false); }
        if (tool(Sign.Letters, "Les majuscules comptent", isExact, true)) { isExact = !isExact; }
        let i = now(p);
        ui.label(area(x + 6, field.y, max(0, b.right() - x - 40), ROW), if (word == "") "" else if (found.length == 0) "Rien" else if (i == null) "${found.length}" else "${i + 1} sur ${found.length}", SMALL, Ink.Pale.color());
        if (ui.mark(area(b.right() - 26, b.y + 8, 20, 20), Sign.Close, 11, Ink.Pale.color())) { isOpen = false; }
        if (hasOther) {
            let f = area(field.x, field.bottom() + 5, field.width, ROW);
            ui.field("replace in code", f, other, "Remplacer par", s => { other = s; });
            other = ui.valueOf("replace in code", other);
            let row = area(f.right() + 8, f.y, min(250, b.right() - f.right() - 14), ROW);
            if (ui.button(row.share(0, 2, 6), "Remplacer", false, found.length > 0)) { replaceOne(p); }
            if (ui.button(row.share(1, 2, 6), "Tout remplacer", false, found.length > 0)) { replaceAll(p); }
        }
        return a.belowTop(b.height + 10);
    }

    // Marque ceux que l'on voit.
    method paint(ui: Ui, p: Page, first: int, last: int) {
        if (!isOpen) { return; }
        look(p);
        for (let f in found) {
            if (f.line < first) { continue; }
            if (f.line > last) { return; }
            let a = p.seen(f);
            ui.box(area(a.x - 1, a.y + 1, a.width * word.length + 2, a.height - 2), rgb(246, 200, 92, 55), 3);
        }
    }
}
