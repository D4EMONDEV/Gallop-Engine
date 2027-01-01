// L'icône et le nom d'un jeu dans son programme Windows : ce que montrent l'Explorateur, la barre des tâches et le gestionnaire des tâches.
//
// Un .exe est fait de morceaux, dont une liste au début dit la place. L'icône et le nom vont dans un morceau de plus, à la fin, rangés comme Windows le
// veut : par sorte, puis par numéro, puis par langue.
import core;
import platform.system;

private let SIZES = [16, 24, 32, 48, 256];  // celles que Windows montre
private let ICON = 3;                       // les sortes : une image d'icône,
private let ICONS = 14;                     // la liste de ces images,
private let VERSION = 16;                   // et ce que dit le programme de lui
private let FRENCH = 0x40C;
private let UNICODE = 1200;

private struct Part { sort: int; id: int; bytes: int[]; }

method stamp(program: string, icon: Image, name: string, version: string) {
    let bytes = readBytes(program) ?? throw EngineError { message: "impossible de lire « ${program} »" };
    let parts: Part[] = [];
    for (let i, size in SIZES) { parts.push(Part { sort: ICON, id: i + 1, bytes: if (size == 256) pngOf(fitted(icon, size)) else bitmapOf(fitted(icon, size)) }); }
    parts.push(Part { sort: ICONS, id: 1, bytes: listOf(parts) });
    parts.push(Part { sort: VERSION, id: 1, bytes: aboutOf(name, version, program.substring((program.lastIndexOf("/") ?? -1) + 1, program.length)) });
    if (!writeBytes(program, grown(bytes, at => treeOf(parts, at)))) { throw EngineError { message: "impossible d'écrire « ${program} »" }; }
}

// --- Le programme ---

private method(int) aligned(n: int, step: int) { return (n + step - 1) / step * step; }
private method put(bytes: int[], at: int, n: int, size: int) { for (let i in 0..<size) { bytes[at + i] = n >> i * 8 & 0xFF; } }
private method fill(bytes: int[], step: int) { while (bytes.length % step != 0) { bytes.push(0); } }

// Ce programme, avec un morceau de plus. `make` reçoit la place qu'aura ce morceau dans la mémoire.
private method(int[]) grown(from: int[], make: (int) => int[]) {
    let b = from.copy();
    let odd = EngineError { message: "ce programme n'a pas la forme attendue" };
    if (b.length < 1024 || b.littleIntAt(0, 2) != 0x5A4D) { throw odd; }
    let pe = b.littleIntAt(0x3C, 4);
    if (pe > b.length - 264 || b.littleIntAt(pe, 4) != 0x4550 || b.littleIntAt(pe + 24, 2) != 0x20B) { throw odd; }
    let head = pe + 24;
    let count = b.littleIntAt(pe + 6, 2);
    let line = head + b.littleIntAt(pe + 20, 2) + count * 40;           // celle que l'on ajoute à la liste
    let memoryStep = b.littleIntAt(head + 32, 4);
    let fileStep = b.littleIntAt(head + 36, 4);
    if (line + 40 > b.littleIntAt(head + 60, 4) || b.littleIntAt(head + 128, 4) != 0) { throw odd; }        // plus de place, ou une icône déjà là
    let at = aligned(b.littleIntAt(head + 56, 4), memoryStep);
    let tree = make(at);
    let size = tree.length;
    fill(tree, fileStep);
    fill(b, fileStep);
    let place = b.length;
    b.pushAll(tree);
    for (let i, c in ".rsrc".toBytes()) { b[line + i] = c; }
    put(b, line + 8, size, 4);
    put(b, line + 12, at, 4);
    put(b, line + 16, tree.length, 4);
    put(b, line + 20, place, 4);
    put(b, line + 36, 0x40000040, 4);       // se lit, et ne change pas
    put(b, pe + 6, count + 1, 2);
    put(b, head + 128, at, 4);
    put(b, head + 132, size, 4);
    put(b, head + 56, aligned(at + size, memoryStep), 4);
    return b;
}

// Le morceau entier. `at` : où il sera dans la mémoire.
private method(int[]) treeOf(parts: Part[], at: int) {
    let sorts: int[] = [];
    for (let p in parts) { if (!sorts.contains(p.sort)) { sorts.push(p.sort); } }
    let out: int[] = [];
    let folder = (count: int) => { out.pushLittleInt(0, 8); out.pushLittleInt(0, 4); out.pushLittleInt(0, 2); out.pushLittleInt(count, 2); };
    let ids = 16 + 8 * sorts.length;                        // où commencent les listes de numéros,
    let tongues = ids + 16 * sorts.length + 8 * parts.length;       // celles des langues,
    let places = tongues + 24 * parts.length;               // les places,
    let data = places + 16 * parts.length;                  // et ce qu'elles désignent
    let inside = 1 << 31;                                   // « ceci mène à une autre liste »
    folder(sorts.length);
    var next = ids;
    for (let s in sorts) { out.pushLittleInt(s, 4); out.pushLittleInt(next | inside, 4); next += 16 + 8 * parts.filter(p => p.sort == s).length; }
    var rank = 0;
    for (let s in sorts) {
        let all = parts.filter(p => p.sort == s);
        folder(all.length);
        for (let p in all) { out.pushLittleInt(p.id, 4); out.pushLittleInt(tongues + 24 * rank | inside, 4); rank++; }
    }
    for (let i, p in parts) { folder(1); out.pushLittleInt(FRENCH, 4); out.pushLittleInt(places + 16 * i, 4); }
    var end = data;
    for (let p in parts) { out.pushLittleInt(at + end, 4); out.pushLittleInt(p.bytes.length, 4); out.pushLittleInt(0, 8); end += aligned(p.bytes.length, 8); }
    for (let p in parts) { out.pushAll(p.bytes); while ((out.length - data) % 8 != 0) { out.push(0); } }
    return out;
}

// --- L'icône ---

// Cette image dans un carré de cette taille : en entier, au milieu, et sans rien autour.
private method(Canvas) fitted(image: Image, size: int) {
    let from = image.pixels();
    let most = max(image.width, image.height);
    let left = (most - image.width) / 2.0;
    let top = (most - image.height) / 2.0;
    let step = double(most) / size;
    let out: int[] = [];
    for (let y in 0..<size) {
        for (let x in 0..<size) {
            // La moyenne des pixels que celui-ci recouvre : plusieurs dans une grande image, un seul dans une petite.
            let x1 = floor(x * step - left);
            let y1 = floor(y * step - top);
            let x2 = max(x1, ceil((x + 1) * step - left) - 1);
            let y2 = max(y1, ceil((y + 1) * step - top) - 1);
            var a = 0;
            var r = 0;
            var g = 0;
            var b = 0;
            for (let v in max(y1, 0)..min(y2, image.height - 1)) {
                for (let u in max(x1, 0)..min(x2, image.width - 1)) {
                    let c = from[v * image.width + u];
                    let alpha = c >> 24 & 0xFF;
                    a += alpha;
                    r += (c >> 16 & 0xFF) * alpha;
                    g += (c >> 8 & 0xFF) * alpha;
                    b += (c & 0xFF) * alpha;
                }
            }
            let count = (x2 - x1 + 1) * (y2 - y1 + 1);
            out.push(if (a == 0) 0 else a / count << 24 | r / a << 16 | g / a << 8 | b / a);
        }
    }
    let c = Canvas(size, size);
    c.setPixels(out);
    return c;
}

private method(int[]) pngOf(c: Canvas) {
    let path = createTempFolder()! + "/icone.png";
    c.save(path);
    return readBytes(path)!;
}

// Une image comme Windows en a toujours voulu dans une icône : de bas en haut, et suivie d'un masque qui ne sert plus.
private method(int[]) bitmapOf(c: Canvas) {
    let out: int[] = [];
    for (let n in [40, c.width, c.height * 2]) { out.pushLittleInt(n, 4); }
    out.pushLittleInt(1, 2);
    out.pushLittleInt(32, 2);
    for (let n in [0, c.width * c.height * 4, 0, 0, 0, 0]) { out.pushLittleInt(n, 4); }
    let all = c.pixels();
    for (let y in 0..<c.height) { for (let x in 0..<c.width) { out.pushLittleInt(all[(c.height - 1 - y) * c.width + x] & 0xFFFFFFFF, 4); } }
    for (let i in 0..<aligned(c.width, 32) / 8 * c.height) { out.push(0); }
    return out;
}

private method(int[]) listOf(images: Part[]) {
    let out: int[] = [];
    for (let n in [0, 1, images.length]) { out.pushLittleInt(n, 2); }
    for (let i, p in images) {
        out.push(SIZES[i] & 0xFF);          // 256 s'écrit 0
        out.push(SIZES[i] & 0xFF);
        out.pushLittleInt(0, 2);
        out.pushLittleInt(1, 2);
        out.pushLittleInt(32, 2);
        out.pushLittleInt(p.bytes.length, 4);
        out.pushLittleInt(p.id, 2);
    }
    return out;
}

// --- Le nom et la version ---

// Un bloc : sa longueur, son nom, sa valeur, et les blocs qui sont dedans, chacun à une place multiple de quatre.
private method(int[]) blockOf(name: string, value: int[], isText: bool, inner: int[][]) {
    let out: int[] = [];
    out.pushLittleInt(0, 2);
    out.pushLittleInt(if (isText) value.length / 2 else value.length, 2);
    out.pushLittleInt(if (isText) 1 else 0, 2);
    out.pushAll(wide(name));
    if (value.length > 0) { fill(out, 4); out.pushAll(value); }
    for (let b in inner) { fill(out, 4); out.pushAll(b); }
    put(out, 0, out.length, 2);
    return out;
}
private method(int[]) wide(text: string) {
    let out: int[] = [];
    for (let n in utf16(text) + [0]) { out.pushLittleInt(n, 2); }
    return out;
}

// « 1.2 » donne 1, 2, 0, 0.
private method(int[]) numbersOf(version: string) {
    let all = version.split(".").map(s => min(max(s.trim().toInt() ?? 0, 0), 65535));
    while (all.length < 4) { all.push(0); }
    return all.slice(0, 4);
}

private method(int[]) aboutOf(name: string, version: string, file: string) {
    let v = numbersOf(version);
    let fixed: int[] = [];
    for (let n in [0xFEEF04BD, 0x10000, v[0] << 16 | v[1], v[2] << 16 | v[3], v[0] << 16 | v[1], v[2] << 16 | v[3], 0x3F, 0, 0x40004, 1, 0, 0, 0]) { fixed.pushLittleInt(n, 4); }
    let texts = ["FileDescription": name, "FileVersion": version, "OriginalFilename": file, "ProductName": name, "ProductVersion": version];
    let all: int[][] = [];
    for (let k, t in texts) { all.push(blockOf(k, wide(t), true, [])); }
    let tongue: int[] = [];
    tongue.pushLittleInt(FRENCH, 2);
    tongue.pushLittleInt(UNICODE, 2);
    return blockOf("VS_VERSION_INFO", fixed, false, [blockOf("StringFileInfo", [], true, [blockOf("040C04B0", [], true, all)]), blockOf("VarFileInfo", [], true, [blockOf("Translation", tongue, false, [])])]);
}

test "une icône garde les proportions et les couleurs de son image" {
    let c = Canvas(200, 100);
    c.rect(0, 0, 200, 100, Color.Red);
    let small = fitted(c, 16);
    check(small.pixels()[0] == 0 && small.pixels()[8 * 16 + 8] == c.pixels()[0]);
    check(fitted(c, 256).pixels()[128 * 256 + 128] == c.pixels()[0]);
}

test "un nom et une version se rangent comme Windows les veut" {
    check(numbersOf("1.2") == [1, 2, 0, 0] && numbersOf("bêta") == [0, 0, 0, 0]);
    let b = aboutOf("Été", "1.2", "ete.exe");
    check(b.littleIntAt(0, 2) == b.length && b.littleIntAt(40, 4) == 0xFEEF04BD);
}
