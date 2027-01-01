// Une scène ou un modèle en binaire : ce que reçoit un joueur. C'est plus court et plus vite lu que le texte du paquet blocks, avec le même contenu.
// L'éditeur, lui, ne garde que du texte.
import blocks;

private let MARK = [0, 71, 69, 49];         // ce qui commence un tel fichier : un 0, qu'un texte n'a jamais, puis « GE1 »
private let DEEPEST = 600;                  // de blocs les uns dans les autres : davantage, et le fichier est abîmé

private enum Sort { Null, False, True, Int, Double, Whole, Text, List, Object }     // ce qui suit ; Whole : un double sans virgule, plus court

// Ce que contient ce fichier, en texte ou en binaire ; null s'il manque.
method(Block?) readBlocks(path: string) {
    let start = readBytes(path, 0, MARK.length) ?? return null;
    if (start != MARK.copy()) { return parseBlocks(readFile(path) ?? return null); }
    return Unpacker { bytes: readBytes(path) ?? return null }.read();
}

method(int[]) packed(doc: Block) {
    let p = Packer { };
    p.block(doc);
    // Chaque nom n'est écrit qu'une fois, au début.
    let all = MARK.copy();
    push(all, p.names.length);
    for (let name in p.names.keys()) { let b = name.toBytes(); push(all, b.length); all.pushAll(b); }
    all.pushAll(p.out);
    return all;
}

// Un nombre positif, par groupes de sept bits : les petits, de loin les plus nombreux, ne prennent qu'un octet.
private method push(out: int[], n: int) {
    var left = n;
    while (left >= 128) { out.push(left & 127 | 128); left = left >> 7; }
    out.push(left);
}
// Un nombre et son signe : 0, -1, 1, -2, 2... deviennent 0, 1, 2, 3, 4.
private method(int) folded(n: int) { return if (n < 0) -(n + 1) * 2 + 1 else n * 2; }
private method(int) unfolded(n: int) { return if (n % 2 == 1) -(n / 2) - 1 else n / 2; }
private method(bool) isSmall(n: int) { return n > -(1 << 61) && n < 1 << 61; }

private class Packer {
    let out: int[] = [];
    let names: int[string] = [];

    private method name(s: string) {
        if (!names.contains(s)) { names[s] = names.length; }
        push(out, names[s]!);
    }
    private method sort(s: Sort) { out.push(rankOf(s)); }

    method block(b: Block) {
        name(b.kind);
        out.push((if (b.id != null) 1 else 0) + (if (b.name != null) 2 else 0));
        if (let id = b.id) { push(out, folded(id)); }
        if (let n = b.name) { name(n); }
        fields(b.fields);
        push(out, b.blocks.length);
        for (let inner in b.blocks) { block(inner); }
    }
    private method fields(all: Json[string]) {
        push(out, all.length);
        for (let k, v in all) { name(k); value(v); }
    }
    private method value(v: Json) {
        match (v) {
            Null => sort(Sort.Null);
            Bool(b) => sort(if (b) Sort.True else Sort.False);
            Int(n) => { if (isSmall(n)) { sort(Sort.Int); push(out, folded(n)); } else { sort(Sort.Text); name("${n}"); } }
            Double(x) => {
                if (abs(x) < 1e15 && x == floor(x)) { sort(Sort.Whole); push(out, folded(round(x))); } else { sort(Sort.Double); out.pushLittleDouble(x, 8); }
            }
            Text(s) => { sort(Sort.Text); name(s); }
            List(l) => { sort(Sort.List); push(out, l.length); for (let x in l) { value(x); } }
            Object(o) => { sort(Sort.Object); fields(o); }
        }
    }
}

private let SORTS = [Sort.Null, Sort.False, Sort.True, Sort.Int, Sort.Double, Sort.Whole, Sort.Text, Sort.List, Sort.Object];
private method(int) rankOf(s: Sort) { return SORTS.indexOf(s)!; }

private class Unpacker {
    let bytes: int[];
    private var pos: int = MARK.length;
    private let names: string[] = [];
    private var depth: int = 0;

    method(Block) read() {
        for (let i in 0..<number()) {
            let size = number();
            if (size > bytes.length - pos) { throw broken(); }
            names.push(bytes.slice(pos, pos + size).toText() ?? throw broken());
            pos += size;
        }
        let b = block();
        if (pos != bytes.length) { throw broken(); }
        return b;
    }

    private static method(BlocksError) broken() { return BlocksError { message: "ce fichier est abîmé", line: 0 }; }
    private method(int) next() {
        if (pos >= bytes.length) { throw broken(); }
        pos++;
        return bytes[pos - 1];
    }
    private method(int) number() {
        var n = 0;
        for (let i in 0..8) {
            let b = next();
            n |= (b & 127) << i * 7;
            if (b < 128) { return n; }
        }
        throw broken();
    }
    private method(string) name() {
        let i = number();
        if (i >= names.length) { throw broken(); }
        return names[i];
    }

    private method(Block) block() {
        depth++;
        if (depth > DEEPEST) { throw broken(); }
        let kind = name();
        let has = next();
        let id = if ((has & 1) != 0) unfolded(number()) else null;
        let own = if ((has & 2) != 0) name() else null;
        let all = fields();
        let inner: Block[] = [];
        for (let i in 0..<number()) { inner.push(block()); }
        depth--;
        return Block { kind: kind, id: id, name: own, fields: all, blocks: inner };
    }
    private method(Json[string]) fields() {
        let all: Json[string] = [];
        for (let i in 0..<number()) { let k = name(); all[k] = value(); }
        return all;
    }
    private method(Json) value() {
        let n = next();
        if (n >= SORTS.length) { throw broken(); }
        return match (SORTS[n]) {
            Null => Json.Null;
            False => Json.Bool(false);
            True => Json.Bool(true);
            Int => Json.Int(unfolded(number()));
            Whole => Json.Double(unfolded(number()));
            Text => Json.Text(name());
            Double => {
                if (pos + 8 > bytes.length) { throw broken(); }
                pos += 8;
                give Json.Double(bytes.littleDoubleAt(pos - 8, 8));
            }
            List => {
                depth++;
                if (depth > DEEPEST) { throw broken(); }
                let all: Json[] = [];
                for (let i in 0..<number()) { all.push(value()); }
                depth--;
                give Json.List(all);
            }
            Object => {
                depth++;
                if (depth > DEEPEST) { throw broken(); }
                let all = fields();
                depth--;
                give Json.Object(all);
            }
        };
    }
}

private let SAMPLE = """
    scene 1
    sky { fog = 0.02 }
    Rules { goal = 5 }
    entity 1 "Pré" {
        position = 0, -0.5, 1e-7
        Shape { color = #62844A
            name = "été \\"chaud\\""
            sizes = [1, -2, 300000, 2.0, 0.1, true, false, null, [], [[]]]
        }
        entity 12 "Porte" { Door { opened { calls = ["4 Alarm.ring"] } } }
    }
    copy -3 "objets/boite.prefab" { }

    """;

test "une scène en binaire a exactement le même contenu qu'en texte" {
    let path = createTempFolder()! + "/a.scene";
    for (let text in [SAMPLE, "", "a = 1\n"]) {
        let doc = parseBlocks(text);
        check(writeBytes(path, packed(doc)));
        check(readBlocks(path)!.text() == doc.text());
        writeFile(path, text);
        check(readBlocks(path)!.text() == doc.text());
    }
    check(readBlocks(path + "x") == null);
}

test "un fichier binaire abîmé le dit, où qu'il soit coupé ou changé" {
    let path = createTempFolder()! + "/a.scene";
    let whole = packed(parseBlocks(SAMPLE));
    for (let i in MARK.length..<whole.length) {
        writeBytes(path, whole.slice(0, i));
        var isSaid = false;
        try { readBlocks(path); } catch (e: BlocksError) { isSaid = true; }
        check(isSaid);
        // Un octet changé peut donner une autre scène ; il ne doit jamais arrêter le programme.
        let other = whole.copy();
        other[i] = other[i] ^ 0xFF;
        writeBytes(path, other);
        try { readBlocks(path); } catch (e: BlocksError) { }
    }
}
