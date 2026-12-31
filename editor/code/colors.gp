// Les couleurs d'un code Gallop, ligne par ligne : ses mots, ses types, ses textes, ses nombres et ses commentaires.

enum Paint { Plain, Word, Type, Text, Number, Comment }

// Des caractères qui se suivent, d'une même couleur.
struct Run { from: int; to: int; paint: Paint; }

// Une ligne coloriée.
struct Painted {
    runs: Run[];
    isOpen: bool;                           // elle finit au milieu d'un texte,
    isBlock: bool;                          // et ce texte, entre trois guillemets, continue à la suivante
}

private let WORDS = ["method", "constructor", "destructor", "class", "struct", "enum", "match", "interface", "implements", "extends", "super", "abstract",
    "protected", "let", "var", "weak", "if", "else", "while", "for", "in", "return", "break", "continue", "exception", "try", "catch", "finally", "throw",
    "true", "false", "null", "this", "import", "private", "public", "static", "override"];
private let SOMETIMES = ["is", "or", "with", "by", "as", "give", "test", "extern"];        // des mots de Gallop, mais aussi des noms permis
private let TYPES = ["int", "float", "double", "bool", "char", "string", "void", "int8", "int16", "int32", "int64", "uint8", "uint16", "uint32"];

method(bool) isDigit(c: char) { return c >= '0' && c <= '9'; }
// Une lettre, un chiffre ou « _ » : ce qui peut être dans un nom. Dans un commentaire, une lettre accentuée est aussi une lettre.
method(bool) isWordChar(c: char) { return c >= 'a' && c <= 'z' || c >= 'A' && c <= 'Z' || isDigit(c) || c == '_' || c > '\u{7F}' && c.toUpper() != c.toLower(); }

// `isBlock` : cette ligne commence dans un texte entre trois guillemets.
method(Painted) paint(line: string, isBlock: bool) {
    let p = Painter { line: line };
    var i = 0;
    if (isBlock) { i = p.text(0, 0, true); }
    if (!p.isOpen) { p.code(i, false); }
    return Painted { runs: p.runs, isOpen: p.isOpen, isBlock: p.isOpen && p.isInBlock };
}

private class Painter {
    let line: string;
    let runs: Run[] = [];
    var isOpen: bool = false;
    var isInBlock: bool = false;

    private method add(from: int, to: int, paint: Paint) {
        if (from >= to) { return; }
        if (runs.length > 0 && runs.last().paint == paint) { runs[runs.length - 1].to = to; return; }
        runs.push(Run { from: from, to: to, paint: paint });
    }
    private method(char) at(i: int) { return if (i < line.length) line[i] else '\0'; }

    // Du code, jusqu'à la fin de la ligne, ou jusqu'à l'accolade qui ferme un ${ }. Rend où il finit.
    method(int) code(start: int, isInsert: bool) {
        var i = start;
        var depth = 0;
        while (i < line.length && !isOpen) {
            let c = line[i];
            if (c == '/' && at(i + 1) == '/') { add(i, line.length, Paint.Comment); return line.length; }
            if (c == '"') {
                let isBlock = at(i + 1) == '"' && at(i + 2) == '"';
                i = text(i, i + (if (isBlock) 3 else 1), isBlock);
            } else if (c == '\'') {
                var end = i + 1;
                while (end < line.length && line[end] != '\'') { end += if (line[end] == '\\') 2 else 1; }
                end = min(end + 1, line.length);
                add(i, end, Paint.Text);
                i = end;
            } else if (isDigit(c)) {
                let end = number(i);
                add(i, end, Paint.Number);
                i = end;
            } else if (isWordChar(c)) {
                var end = i;
                while (end < line.length && isWordChar(line[end])) { end++; }
                add(i, end, kindOf(i, end));
                i = end;
            } else {
                if (c == '{') { depth++; }
                if (c == '}') { if (isInsert && depth == 0) { return i; } depth--; }
                add(i, i + 1, Paint.Plain);
                i++;
            }
        }
        return i;
    }

    // Un texte, de `from`, ses guillemets compris, jusqu'à ceux qui le ferment. `start` est après les premiers.
    method(int) text(from: int, start: int, isBlock: bool) {
        var begin = from;
        var i = start;
        while (i < line.length) {
            let c = line[i];
            if (c == '\\') { i += 2; continue; }
            if (c == '$' && at(i + 1) == '{') {
                add(begin, i, Paint.Text);
                add(i, i + 2, Paint.Plain);
                i = code(i + 2, true);
                if (isOpen) { return line.length; }
                begin = i;
                if (i < line.length) { add(i, i + 1, Paint.Plain); i++; begin = i; }
                continue;
            }
            if (c == '"' && (!isBlock || at(i + 1) == '"' && at(i + 2) == '"')) {
                let end = i + (if (isBlock) 3 else 1);
                add(begin, end, Paint.Text);
                return end;
            }
            i++;
        }
        add(begin, line.length, Paint.Text);
        isOpen = true;
        isInBlock = isInBlock || isBlock;
        return line.length;
    }

    // 12, 1_000, 0xFF, 1.5e-3 ; mais 1..9 est une suite.
    private method(int) number(start: int) {
        var i = start;
        while (i < line.length) {
            let c = line[i];
            if ((c == '-' || c == '+') && (line[i - 1] == 'e' || line[i - 1] == 'E') && isDigit(at(i + 1)) && at(start + 1) != 'x') { i++; continue; }
            if (c == '.' && !isDigit(at(i + 1)) || c != '.' && !isWordChar(c)) { break; }
            i++;
        }
        return i;
    }

    private method(Paint) kindOf(from: int, to: int) {
        let word = line.substring(from, to);
        if (from > 0 && line[from - 1] == '.' && !(from > 1 && line[from - 2] == '.')) { return Paint.Plain; }       // joueur.test
        if (WORDS.contains(word)) { return Paint.Word; }
        if (TYPES.contains(word)) { return Paint.Type; }
        if (SOMETIMES.contains(word)) {
            var next = to;
            while (at(next) == ' ') { next++; }
            let c = at(next);
            return if (next > to && (isWordChar(c) || c is '"' or '\'' or '{' or '-' or '(' or '[')) Paint.Word else Paint.Plain;
        }
        let c = word[0];
        // Un type commence par une majuscule ; une constante n'a que cela.
        return if (c >= 'A' && c <= 'Z' && (word.length == 1 || word.any(l => l >= 'a' && l <= 'z'))) Paint.Type else Paint.Plain;
    }
}

// Pour les essais : « let|W| x = |P|1|N|;|P| », chaque morceau suivi de sa couleur.
private method(string) shown(line: string, isBlock: bool) {
    return paint(line, isBlock).runs.map(r => line.substring(r.from, r.to) + "|" + (match (r.paint) { Plain => "P"; Word => "W"; Type => "T"; Text => "S"; Number => "N"; Comment => "C"; }) + "|").join("");
}

test "chaque mot a sa couleur" {
    check(shown("let x: int = 12; // fin", false) == "let|W| x: |P|int|T| = |P|12|N|; |P|// fin|C|");
    check(shown("for (let i in 1..9) { MOST = 1.5e-3 + 0xFF; }", false) == "for|W| (|P|let|W| i |P|in|W| |P|1|N|..|P|9|N|) { MOST = |P|1.5e-3|N| + |P|0xFF|N|; }|P|");
    check(shown("class Coin extends Component {", false) == "class|W| |P|Coin|T| |P|extends|W| |P|Component|T| {|P|");
    check(shown("c is '\\'' or 'b'", false) == "c |P|is|W| |P|'\\''|S| |P|or|W| |P|'b'|S|");
    check(shown("test(or, a.with)", false) == "test(or, a.with)|P|");
    check(shown("test \"un\" {", false) == "test|W| |P|\"un\"|S| {|P|");
}

test "un texte contient du code, qui contient des textes" {
    check(shown("\"a \${b.c(\"}\")} d\" + e", false) == "\"a |S|\${b.c(|P|\"}\"|S|)}|P| d\"|S| + e|P|");
    check(shown("\"a \${if (x) { 1 }} b\"", false) == "\"a |S|\${|P|if|W| (x) { |P|1|N| }}|P| b\"|S|");
    check(shown("\"a\\\"b\"", false) == "\"a\\\"b\"|S|");
}

test "un texte entre trois guillemets continue d'une ligne à l'autre" {
    let a = paint("let t = \"\"\"", false);
    check(a.isOpen && a.isBlock);
    let b = paint("  il dit \"oui\" \${x}", true);
    check(b.isOpen && b.isBlock);
    check(shown("  \"\"\"; let", true) == "  \"\"\"|S|; |P|let|W|");
    check(!paint("  \"\"\";", true).isOpen);
    let c = paint("say(\"sans fin", false);
    check(c.isOpen && !c.isBlock);
}
