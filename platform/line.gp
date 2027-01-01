// Une ligne que l'on est en train d'écrire : son texte, le curseur, et ce qui est choisi. Elle ne sait rien de l'endroit où elle se dessine : l'éditeur et les
// champs d'un jeu s'en servent tous les deux.
import platform.input;

class TextLine {
    var text: string;
    var caret: int;                         // des rangs de caractères
    var anchor: int;                        // l'autre bout de ce qui est choisi
    let most: int = 0;                      // combien de lettres au plus ; 0, autant que l'on veut

    method(int) low() { return min(caret, anchor); }
    method(int) high() { return max(caret, anchor); }
    method(string) chosen() { return text.substring(low(), high()); }

    // Remplace ce qui est choisi. Ce qui dépasse se perd.
    method put(s: string) {
        let at = low();
        let room = if (most > 0) max(0, most - (text.length - (high() - at))) else s.length;
        let new = if (s.length > room) s.substring(0, room) else s;
        text = text.substring(0, at) + new + text.substring(high(), text.length);
        caret = at + new.length;
        anchor = caret;
    }

    // Met le curseur là. `isLonger` : ce qui est choisi s'étend jusqu'à lui.
    method go(to: int, isLonger: bool) {
        caret = max(0, min(to, text.length));
        if (!isLonger) { anchor = caret; }
    }
    method chooseAll() { anchor = 0; caret = text.length; }

    // Ce que viennent de faire les touches. Entrée, Échap et Tab sont pour qui tient le champ.
    method type(input: Input) {
        let isControl = input.isDown(Key.Control) && !input.isDown(Key.Alt);       // Windows dit les deux pour AltGr
        let isShift = input.isDown(Key.Shift);
        let hasChosen = low() < high();
        if (isControl) {
            if (input.wasTyped(Key.A)) { chooseAll(); }
            if ((input.wasTyped(Key.C) || input.wasTyped(Key.X)) && hasChosen) {
                input.clipboard.write(chosen());
                if (input.wasTyped(Key.X)) { put(""); }
            }
            if (input.wasTyped(Key.V)) { put(input.clipboard.read().replace("\r", "").replace("\n", " ")); }
        } else if (input.typed != "") { put(input.typed); }
        if (input.wasTyped(Key.Left)) { go(if (hasChosen && !isShift) low() else if (isControl) 0 else caret - 1, isShift); }
        if (input.wasTyped(Key.Right)) { go(if (hasChosen && !isShift) high() else if (isControl) text.length else caret + 1, isShift); }
        if (input.wasTyped(Key.Home)) { go(0, isShift); }
        if (input.wasTyped(Key.End)) { go(text.length, isShift); }
        if (input.wasTyped(Key.Backspace)) { if (low() == high() && caret > 0) { anchor = caret - 1; } put(""); }
        if (input.wasTyped(Key.Delete)) { if (low() == high() && caret < text.length) { anchor = caret + 1; } put(""); }
    }

    // Entre quelles lettres on est, à cette distance du début du texte.
    method(int) rankAt(across: double, widthOf: (string) => double) {
        var room = across;
        for (let i, c in text) {
            let wide = widthOf("${c}");
            if (room < wide / 2) { return i; }
            room -= wide;
        }
        return text.length;
    }
}

private method(TextLine) lineOf(text: string, most: int) { return TextLine { text: text, caret: text.length, anchor: text.length, most: most }; }

test "une ligne s'écrit, se corrige et se remplace" {
    let l = lineOf("Bob", 0);
    l.put("by");
    l.go(0, false);
    l.go(3, true);
    check(l.text == "Bobby" && l.chosen() == "Bob");
    l.put("Ga");
    check(l.text == "Gaby" && l.caret == 2 && l.low() == l.high());
    l.chooseAll();
    l.put("");
    check(l.text == "" && l.caret == 0);
    check(lineOf("abcd", 0).rankAt(14, s => 10) == 1 && lineOf("abcd", 0).rankAt(16, s => 10) == 2 && lineOf("abcd", 0).rankAt(99, s => 10) == 4);
}

test "une ligne trop courte garde ce qui y tient" {
    let l = lineOf("abc", 5);
    l.put("defg");
    check(l.text == "abcde");
    l.go(0, false);
    l.go(2, true);
    l.put("XYZ");
    check(l.text == "XYcde" && l.caret == 2);
}

test "on copie et on colle d'une ligne à l'autre" {
    let i = Input { };
    let from = lineOf("turbo", 0);
    from.chooseAll();
    i.clipboard.write(from.chosen());
    let to = lineOf("super ", 0);
    to.put(i.clipboard.read());
    check(to.text == "super turbo" && i.clipboard.hasNew);
}
