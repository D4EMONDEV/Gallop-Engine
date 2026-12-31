// Lire un fichier .ogg : des sons serrés par Vorbis, dont le format est public (xiph.org). Rien n'est lu d'avance : une musique se décode à mesure qu'elle joue.
import core;

// Les bits d'un paquet, du plus petit au plus grand de chaque octet.
private class Bits {
    private var data: int[] = [];
    private var at: int = 0;                // le prochain octet,
    private var held: int = 0;              // et ce qui attend d'être lu
    private var count: int = 0;
    var isOver: bool = false;               // on a lu plus loin que la fin

    method open(packet: int[]) { data = packet; at = 0; held = 0; count = 0; isOver = false; }

    // Les prochains bits, 32 au plus, sans avancer ; des zéros après la fin.
    method(int) peek(n: int) {
        while (count < n) {
            if (at < data.length) { held |= data[at] << count; }
            at++;
            count += 8;
        }
        return held & ((1 << n) - 1);
    }
    method skip(n: int) {
        held = held >>> n;
        count -= n;
        if (at > data.length && (at - data.length) * 8 > count) { isOver = true; }
    }
    method(int) read(n: int) { if (n == 0) { return 0; } let v = peek(n); skip(n); return v; }
    method(bool) flag() { return read(1) == 1; }
    // Ce qui reste à lire : un fichier abîmé peut annoncer bien plus que ce qu'il contient.
    method(int) left() { return max(0, (data.length - at) * 8 + count); }
}

// Combien de bits pour écrire ce nombre.
private method(int) widthOf(n: int) { var w = 0; var v = n; while (v > 0) { w++; v = v >> 1; } return w; }

private method(EngineError) broken(why: string) { return EngineError { message: "ce fichier .ogg ne se lit pas : ${why}" }; }

// Un dictionnaire : des suites de bits, plus courtes pour ce qui revient souvent, et ce que chacune veut dire.
private let QUICK = 10;
private let MOST_WORDS = 1 << 20;
private class Book {
    let size: int;                          // combien de nombres donne chaque mot
    let values: double[] = [];              // ces nombres ; vide : le mot ne donne que son numéro
    private let quick: int[] = [];          // le mot que commencent ces dix bits, et sa longueur ; -1 s'il est plus long
    private let next: int[] = [0, 0];       // un arbre, pour les autres : où mènent 0 et 1 ; négatif, c'est un mot
    private let isFull: bool[] = [false];

    constructor(b: Bits) {
        if (b.read(24) != 0x564342) { throw broken("un dictionnaire n'a pas sa marque"); }
        size = b.read(16);
        let count = b.read(24);
        if (size == 0 || count > MOST_WORDS || count * size > MOST_WORDS) { throw broken("un dictionnaire est trop grand"); }
        let lengths: int[] = [];
        if (b.flag()) {                     // rangés par longueur
            var length = b.read(5) + 1;
            while (lengths.length < count) {
                let same = b.read(widthOf(count - lengths.length));
                if (b.isOver || same > count - lengths.length || length > 32) { throw broken("un dictionnaire est trop long"); }
                for (let i in 0..<same) { lengths.push(length); }
                length++;
            }
        } else {
            let isSparse = b.flag();
            if (count > b.left()) { throw broken("un dictionnaire est coupé"); }
            for (let i in 0..<count) { lengths.push(if (isSparse && !b.flag()) 0 else b.read(5) + 1); }
        }
        for (let e, l in lengths) { if (l > 0 && !place(0, l, e)) { throw broken("un dictionnaire a trop de mots"); } }
        for (let bits in 0..<1 << QUICK) {
            var node = 0;
            var length = 0;
            var found = -1;
            while (length < QUICK) {
                node = next[node * 2 + ((bits >> length) & 1)];
                length++;
                if (node < 0) { found = ((-node - 1) << 6) | length; break; }
                if (node == 0) { break; }
            }
            quick.push(found);
        }
        let kind = b.read(4);
        if (kind == 0) { return; }
        if (kind > 2) { throw broken("un dictionnaire est d'une sorte inconnue"); }
        let low = floatOf(b.read(32));
        let step = floatOf(b.read(32));
        let width = b.read(4) + 1;
        let isRunning = b.flag();           // chaque nombre s'ajoute au précédent
        var many = count * size;
        if (kind == 1) {
            many = 0;
            while (power(many + 1, size, count) <= count) { many++; }
        }
        if (many * width > b.left()) { throw broken("un dictionnaire est coupé"); }
        let all: int[] = [];
        for (let i in 0..<many) { all.push(b.read(width)); }
        for (let e in 0..<count) {
            var last = 0.0;
            var turn = 1;
            for (let k in 0..<size) {
                let v = low + step * all[if (kind == 1) e / turn % many else e * size + k] + last;
                values.push(v);
                if (isRunning) { last = v; }
                if (kind == 1 && k < size - 1) { turn *= many; }
            }
        }
    }

    // Range ce mot au premier endroit libre, à cette profondeur.
    private method(bool) place(node: int, depth: int, entry: int) {
        for (let side in 0..1) {
            let to = next[node * 2 + side];
            if (depth == 1) {
                if (to != 0) { continue; }
                next[node * 2 + side] = -entry - 1;
            } else {
                if (to < 0 || to > 0 && isFull[to]) { continue; }
                var child = to;
                if (child == 0) { child = isFull.length; isFull.push(false); next.push(0); next.push(0); next[node * 2 + side] = child; }
                if (!place(child, depth - 1, entry)) { continue; }
            }
            let a = next[node * 2]; let z = next[node * 2 + 1];
            isFull[node] = (a < 0 || a > 0 && isFull[a]) && (z < 0 || z > 0 && isFull[z]);
            return true;
        }
        return false;
    }

    // Le numéro du prochain mot ; -1 à la fin du paquet.
    method(int) read(b: Bits) {
        let q = quick[b.peek(QUICK)];
        if (q >= 0) { b.skip(q & 63); return if (b.isOver) -1 else q >> 6; }
        var node = 0;
        while (true) {
            node = next[node * 2 + b.read(1)];
            if (b.isOver || node == 0) { return -1; }
            if (node < 0) { return -node - 1; }
        }
    }
}

// n multiplié par lui-même tant de fois ; s'arrête dès que cela dépasse `most`.
private method(int) power(n: int, times: int, most: int) { var v = 1; for (let i in 0..<times) { v *= n; if (v > most) { return v; } } return v; }

// Un nombre à virgule, comme Vorbis l'écrit.
private method(double) floatOf(bits: int) {
    let v = double(bits & 0x1FFFFF) * pow(2.0, ((bits >> 21) & 0x3FF) - 788);
    return if ((bits & 0x80000000) != 0) -v else v;
}

// L'allure d'un son, des graves aux aigus : une ligne brisée.
private class Curve {
    let parts: int[] = [];                  // la classe de chaque morceau,
    let sizes: int[] = [];                  // et, pour chaque classe : combien de points,
    let shifts: int[] = [];
    let masters: int[] = [];                // et quels dictionnaires les donnent
    let books: int[][] = [];
    let steep: int;
    let xs: int[] = [];                     // où est chaque point,
    let order: int[] = [];                  // leur ordre de gauche à droite,
    let lows: int[] = [];                   // et entre lesquels il est, parmi ceux d'avant lui
    let highs: int[] = [];

    // `known` : combien il y a de dictionnaires.
    constructor(b: Bits, known: int) {
        let count = b.read(5);
        var classes = 0;
        for (let i in 0..<count) { let c = b.read(4); parts.push(c); classes = max(classes, c + 1); }
        for (let c in 0..<classes) {
            sizes.push(b.read(3) + 1);
            let shift = b.read(2);
            shifts.push(shift);
            masters.push(if (shift > 0) b.read(8) else -1);
            let own: int[] = [];
            for (let k in 0..<1 << shift) { own.push(b.read(8) - 1); }
            books.push(own);
        }
        for (let c in 0..<classes) { for (let k in books[c]) { if (k >= known) { throw broken("un dictionnaire manque"); } } if (masters[c] >= known) { throw broken("un dictionnaire manque"); } }
        steep = b.read(2) + 1;
        let width = b.read(4);
        xs.push(0);
        xs.push(1 << width);
        for (let c in parts) { for (let k in 0..<sizes[c]) { xs.push(b.read(width)); } }
        for (let i in 0..<xs.length) { order.push(i); }
        order.sortBy(i => xs[i]);
        for (let i, x in xs) {
            var l = 0;
            var h = 1;
            for (let k in 0..<i) { if (xs[k] < x && xs[k] > xs[l]) { l = k; } if (xs[k] > x && xs[k] < xs[h]) { h = k; } }
            if (i > 1 && (xs[l] >= x || xs[h] <= x)) { throw broken("une ligne a deux points au même endroit"); }
            lows.push(l);
            highs.push(h);
        }
    }

    // Les hauteurs de ses points ; false si ce son se tait.
    method(bool) read(b: Bits, all: Book[], ys: int[]) {
        ys.clear();
        if (!b.flag()) { return false; }
        let range = [256, 128, 86, 64][steep - 1];
        let width = widthOf(range - 1);
        ys.push(b.read(width));
        ys.push(b.read(width));
        for (let c in parts) {
            let shift = shifts[c];
            var pick = if (shift > 0) all[masters[c]].read(b) else 0;
            if (pick < 0) { return false; }
            for (let k in 0..<sizes[c]) {
                let book = books[c][pick & ((1 << shift) - 1)];
                pick = pick >> shift;
                let y = if (book >= 0) all[book].read(b) else 0;
                if (y < 0) { return false; }
                ys.push(y);
            }
        }
        return !b.isOver;
    }

    // Multiplie ces nombres par la ligne.
    method apply(ys: int[], to: double[], n: int, sound: double[]) {
        let range = [256, 128, 86, 64][steep - 1];
        let isUsed: bool[] = [true, true];
        let tall = [ys[0], ys[1]];
        for (let i in 2..<xs.length) {
            let l = lows[i];
            let h = highs[i];
            let guess = between(xs[l], tall[l], xs[h], tall[h], xs[i]);
            let y = ys[i];
            isUsed.push(y != 0);
            if (y == 0) { tall.push(guess); continue; }
            isUsed[l] = true;
            isUsed[h] = true;
            let above = range - guess;
            tall.push(if (y >= 2 * min(above, guess)) (if (above > guess) y else guess - y + above - 1) else if ((y & 1) == 1) guess - (y + 1) / 2 else guess + y / 2);
        }
        var x = 0;
        var y = tall[order[0]] * steep;
        for (let k in 1..<order.length) {
            let i = order[k];
            if (!isUsed[i]) { continue; }
            line(x, y, xs[i], tall[i] * steep, to, n, sound);
            x = xs[i];
            y = tall[i] * steep;
        }
        if (x < n) { let f = sound[max(0, min(255, y))]; for (let i in x..<n) { to[i] *= f; } }
    }

    private static method(int) between(x0: int, y0: int, x1: int, y1: int, x: int) {
        let off = abs(y1 - y0) * (x - x0) / (x1 - x0);
        return if (y1 < y0) y0 - off else y0 + off;
    }

    private static method line(x0: int, y0: int, x1: int, y1: int, to: double[], n: int, sound: double[]) {
        let wide = x1 - x0;
        if (wide <= 0) { return; }
        let base = (y1 - y0) / wide;
        let left = abs(y1 - y0) - abs(base) * wide;
        let step = if (y1 < y0) base - 1 else base + 1;
        var y = y0;
        var error = 0;
        for (let x in x0..<min(x1, n)) {
            to[x] *= sound[max(0, min(255, y))];
            error += left;
            if (error >= wide) { error -= wide; y += step; } else { y += base; }
        }
    }
}

// Le détail d'un son, par petits paquets de fréquences.
private class Detail {
    let kind: int;
    private let first: int;
    private let last: int;
    private let step: int;
    private let count: int;                 // de sortes de paquets
    private let master: int;
    private let books: int[][] = [];        // pour chaque sorte, un dictionnaire par passage ; -1 : aucun
    private let sorts: int[][] = [];

    constructor(b: Bits, all: Book[]) {
        kind = b.read(16);
        if (kind > 2) { throw broken("un détail est d'une sorte inconnue"); }
        first = b.read(24);
        last = b.read(24);
        step = b.read(24) + 1;
        count = b.read(6) + 1;
        master = b.read(8);
        let uses: int[] = [];
        for (let i in 0..<count) { let low = b.read(3); uses.push(if (b.flag()) (b.read(5) << 3) | low else low); }
        for (let u in uses) { let own: int[] = []; for (let k in 0..7) { own.push(if (((u >> k) & 1) == 1) b.read(8) else -1); } books.push(own); }
        if (master >= all.length) { throw broken("un dictionnaire manque"); }
        for (let own in books) {
            for (let k in own) { if (k >= 0 && (k >= all.length || all[k].values.length == 0 || step % all[k].size != 0)) { throw broken("un dictionnaire ne convient pas"); } }
        }
    }

    // Ajoute ce détail à chacun de ces sons, sur n nombres.
    method read(b: Bits, all: Book[], to: double[][], n: int) {
        let from = min(first, n);
        let parts = (min(last, n) - from) / step;
        let book = all[master];
        while (sorts.length < to.length) { sorts.push([]); }
        for (let s in sorts) { while (s.length < parts + book.size) { s.push(0); } }
        for (let turn in 0..7) {
            var p = 0;
            while (p < parts) {
                if (turn == 0) {
                    for (let j in 0..<to.length) {
                        var word = book.read(b);
                        if (word < 0) { return; }
                        for (let k in 1..book.size) { sorts[j][p + book.size - k] = word % count; word /= count; }
                    }
                }
                for (let k in 0..<book.size) {
                    if (p >= parts) { break; }
                    for (let j, t in to) {
                        let own = books[sorts[j][p]][turn];
                        if (own >= 0 && !fill(b, all[own], t, from + p * step)) { return; }
                    }
                    p++;
                }
            }
        }
    }

    private method(bool) fill(b: Bits, book: Book, to: double[], at: int) {
        let size = book.size;
        let values = book.values;
        if (kind == 0) {
            let jump = step / size;
            for (let i in 0..<jump) {
                let e = book.read(b) * size;
                if (e < 0) { return false; }
                for (let k in 0..<size) { to[at + i + k * jump] += values[e + k]; }
            }
            return true;
        }
        var i = at;
        while (i < at + step) {
            let e = book.read(b) * size;
            if (e < 0) { return false; }
            for (let k in 0..<size) { to[i + k] += values[e + k]; }
            i += size;
        }
        return true;
    }
}

// Passe des fréquences au son, pour des blocs de cette taille.
private class Turner {
    private let size: int;                  // de ce qui sort ; il entre moitié moins
    private let cosines: double[] = [];
    private let sines: double[] = [];
    private let wheelC: double[] = [];
    private let wheelS: double[] = [];
    private let swap: int[] = [];
    private let re: double[] = [];
    private let im: double[] = [];
    private let flat: double[] = [];

    constructor(size: int) {
        this.size = size;
        let m = size / 2;
        let q = m / 2;
        for (let i in 0..<q) {
            let a = PI * (4 * i + 0.5) / (4.0 * m);
            cosines.push(cos(a));
            sines.push(sin(a));
            wheelC.push(cos(2 * PI * i / q));
            wheelS.push(sin(2 * PI * i / q));
            var r = 0;
            var v = i;
            var k = 1;
            while (k < q) { r = (r << 1) | (v & 1); v = v >> 1; k *= 2; }
            swap.push(r);
            re.push(0);
            im.push(0);
        }
        for (let i in 0..<m) { flat.push(0); }
    }

    // `from` a size / 2 nombres, et `to` en reçoit size.
    method turn(from: double[], to: double[]) {
        let m = size / 2;
        let q = m / 2;
        for (let i in 0..<q) {
            let a = from[2 * i];
            let b = from[m - 1 - 2 * i];
            let c = cosines[i];
            let s = sines[i];
            let k = swap[i];
            re[k] = a * c + b * s;
            im[k] = b * c - a * s;
        }
        var half = 1;
        while (half < q) {
            let jump = q / (2 * half);
            for (let start in 0..<q by 2 * half) {
                for (let k in 0..<half) {
                    let c = wheelC[k * jump];
                    let s = wheelS[k * jump];
                    let i = start + k;
                    let j = i + half;
                    let x = re[j] * c + im[j] * s;
                    let y = im[j] * c - re[j] * s;
                    re[j] = re[i] - x;
                    im[j] = im[i] - y;
                    re[i] += x;
                    im[i] += y;
                }
            }
            half *= 2;
        }
        for (let k in 0..<q) {
            let c = cosines[k];
            let s = sines[k];
            flat[2 * k] = re[k] * c + im[k] * s;
            flat[m - 1 - 2 * k] = re[k] * s - im[k] * c;
        }
        for (let i in 0..<q) { to[i] = flat[i + q]; }
        for (let i in 0..<m) { to[q + i] = -flat[m - 1 - i]; }
        for (let i in 0..<q) { to[m + q + i] = -flat[i]; }
    }
}

private struct Mapping { pairs: int[2][]; mux: int[]; curves: int[]; details: int[]; }
private struct Mode { isLong: bool; mapping: int; }

// Un fichier .ogg est fait de pages, et une page de morceaux de 255 octets au plus. Un paquet en prend un ou plusieurs.
private class Pages {
    private let data: int[];
    private var page: int = 0;              // la page que l'on lit,
    private var sizes: int[] = [];          // la taille de ses morceaux,
    private var piece: int = 0;             // le prochain,
    private var at: int = 0;                // et où il est

    constructor(data: int[]) { this.data = data; open(0); }

    // Où commence le prochain paquet : au début d'une page, après ceux qui décrivent le son.
    method(int) place() { return if (piece >= sizes.length) at else page; }

    method(bool) open(from: int) {
        if (from + 27 > data.length || data.littleIntAt(from, 4) != 0x5367674F) { return false; }
        let count = data[from + 26];
        if (from + 27 + count > data.length) { return false; }
        page = from;
        sizes = data.slice(from + 27, from + 27 + count);
        piece = 0;
        at = from + 27 + count;
        return true;
    }

    // Le prochain paquet, même s'il est à cheval sur deux pages ; null à la fin.
    method(int[]?) packet() {
        let all: int[] = [];
        while (true) {
            if (piece >= sizes.length) { if (!open(at)) { return null; } continue; }
            let size = sizes[piece];
            piece++;
            if (at + size > data.length) { return null; }
            all.pushAll(data.slice(at, at + size));
            at += size;
            if (size < 255) { return all; }
        }
    }

    // Combien d'échantillons la dernière page annonce ; 0 si elle ne le dit pas.
    method(int) length() {
        var i = data.length - 27;
        while (i >= 0) { if (data[i] == 79 && data[i + 1] == 103 && data[i + 2] == 103 && data[i + 3] == 83) { return max(0, data.littleIntAt(i + 6, 8)); } i--; }
        return 0;
    }
}

class Vorbis {
    let rate: int;                          // combien d'échantillons par seconde
    let channels: int;
    let length: int;                        // combien en tout, pour chaque voie
    private let pages: Pages;
    private let start: int;                 // la première page de sons
    private let bits: Bits = Bits { };
    private let books: Book[] = [];
    private let curves: Curve[] = [];
    private let details: Detail[] = [];
    private let mappings: Mapping[] = [];
    private let modes: Mode[] = [];
    private let small: int;
    private let large: int;
    private let turners: Turner[2];
    private let slopes: double[][] = [];    // comment un bloc s'efface devant le suivant, pour chaque taille
    private let sound: double[] = [];       // ce que vaut chaque hauteur d'une ligne
    private let lines: double[][] = [];     // une par voie : ses fréquences,
    private let waves: double[][] = [];     // son bloc,
    private let tails: double[][] = [];     // et la fin du bloc d'avant
    private let heights: int[][] = [];
    private var before: int = 0;            // la taille du bloc d'avant ; 0 : aucun
    private var given: int = 0;

    constructor(bytes: int[]) {
        let file = Pages(bytes);
        pages = file;
        length = file.length();
        // La première page dit de quoi il s'agit.
        let b = bits;
        b.open(file.packet() ?? throw broken("il ne commence pas comme les autres"));
        if (b.read(8) != 1 || !isVorbis(b)) { throw broken("il n'est pas fait par Vorbis"); }
        if (b.read(32) != 0) { throw broken("il est d'une version inconnue"); }
        channels = b.read(8);
        rate = b.read(32);
        for (let i in 1..3) { b.read(32); }
        small = 1 << b.read(4);
        large = 1 << b.read(4);
        if (channels < 1 || rate < 1 || small < 64 || large < small || large > 8192) { throw broken("son début est abîmé"); }
        file.packet();                      // son titre, son auteur : rien pour nous
        b.open(file.packet() ?? throw broken("il s'arrête trop tôt"));
        if (b.read(8) != 5 || !isVorbis(b)) { throw broken("ses dictionnaires manquent"); }
        for (let i in 0..b.read(8)) { books.push(Book(b)); }
        for (let i in 0..b.read(6)) { b.read(16); }
        for (let i in 0..b.read(6)) { if (b.read(16) != 1) { throw broken("il est d'une sorte très ancienne"); } curves.push(Curve(b, books.length)); }
        for (let i in 0..b.read(6)) { details.push(Detail(b, books)); }
        for (let i in 0..b.read(6)) { mappings.push(mapping(b, channels, curves.length, details.length)); }
        for (let i in 0..b.read(6)) { let isLong = b.flag(); b.read(32); modes.push(Mode { isLong: isLong, mapping: b.read(8) }); }
        if (b.isOver) { throw broken("ses dictionnaires sont coupés"); }
        if (modes.any(m => m.mapping >= mappings.length)) { throw broken("une façon de lire manque"); }
        turners = [Turner(small), Turner(large)];
        for (let n in [small / 2, large / 2]) { slopes.push(slopeOf(n)); }
        for (let i in 0..255) { sound.push(pow(10.0, (i - 255) * 0.546875 / 20)); }
        for (let c in 0..<channels) {
            lines.push(zeros(large / 2));
            waves.push(zeros(large));
            tails.push(zeros(large / 2));
            heights.push([]);
        }
        start = file.place();
    }

    private static method(bool) isVorbis(b: Bits) { return b.read(24) == 0x726F76 && b.read(24) == 0x736962; }
    private static method(double[]) zeros(n: int) { let t: double[] = []; for (let i in 0..<n) { t.push(0); } return t; }
    private static method(double[]) slopeOf(n: int) { let t: double[] = []; for (let i in 0..<n) { let s = sin((i + 0.5) / n * PI / 2); t.push(sin(PI / 2 * s * s)); } return t; }

    private static method(Mapping) mapping(b: Bits, channels: int, curves: int, details: int) {
        if (b.read(16) != 0) { throw broken("ses voies sont rangées d'une façon inconnue"); }
        let count = if (b.flag()) b.read(4) + 1 else 1;
        let m = Mapping { pairs: [], mux: [], curves: [], details: [] };
        if (b.flag()) { let w = widthOf(channels - 1); for (let i in 0..b.read(8)) { let x = b.read(w); m.pairs.push([x, b.read(w)]); } }
        b.read(2);
        for (let c in 0..<channels) { m.mux.push(if (count > 1) b.read(4) else 0); }
        for (let i in 0..<count) { b.read(8); m.curves.push(b.read(8)); m.details.push(b.read(8)); }
        if (m.mux.any(k => k >= count) || m.curves.any(k => k >= curves) || m.details.any(k => k >= details) || m.pairs.any(p => p[0] >= channels || p[1] >= channels || p[0] == p[1])) {
            throw broken("ses voies sont mal rangées");
        }
        return m;
    }

    // Reprend au début.
    method rewind() { pages.open(start); before = 0; given = 0; }

    // Les échantillons qui suivent, de -32768 à 32767, une voie après l'autre ; vide à la fin.
    method(int[]) next() {
        while (true) {
            let p = pages.packet() ?? return [];
            let out = block(p);
            if (out.length > 0) { return out; }
        }
    }

    private method(int[]) block(p: int[]) {
        let b = bits;
        b.open(p);
        if (p.length == 0 || b.flag()) { return []; }
        let kind = b.read(widthOf(modes.length - 1));
        if (kind >= modes.length) { return []; }
        let mode = modes[kind];
        let n = if (mode.isLong) large else small;
        var isLeftLong = mode.isLong;
        var isRightLong = mode.isLong;
        if (mode.isLong) { isLeftLong = b.flag(); isRightLong = b.flag(); }
        let m = mappings[mode.mapping];
        let half = n / 2;

        let isHeard: bool[] = [];
        for (let c in 0..<channels) { isHeard.push(curves[m.curves[m.mux[c]]].read(b, books, heights[c])); }
        let hasDetail = isHeard.copy();
        for (let pair in m.pairs) { if (isHeard[pair[0]] || isHeard[pair[1]]) { hasDetail[pair[0]] = true; hasDetail[pair[1]] = true; } }
        for (let c in 0..<channels) { let l = lines[c]; for (let i in 0..<half) { l[i] = 0; } }
        for (let s, d in m.details) {
            let own: double[][] = [];
            var isAny = false;
            for (let c in 0..<channels) { if (m.mux[c] == s) { if (hasDetail[c]) { isAny = true; } own.push(lines[c]); } }
            if (!isAny) { continue; }
            let detail = details[d];
            if (detail.kind == 2) {
                // Toutes les voies mêlées en une seule.
                let count = own.length;
                let mixed = zeros(half * count);
                detail.read(b, books, [mixed], half * count);
                for (let k, l in own) { for (let i in 0..<half) { l[i] = mixed[i * count + k]; } }
            } else {
                let some: double[][] = [];
                for (let c in 0..<channels) { if (m.mux[c] == s && hasDetail[c]) { some.push(lines[c]); } }
                detail.read(b, books, some, half);
            }
        }
        for (let k in 1..m.pairs.length) {
            let pair = m.pairs[m.pairs.length - k];
            let x = lines[pair[0]];
            let y = lines[pair[1]];
            for (let i in 0..<half) {
                let v = x[i];
                let a = y[i];
                if (v > 0) { if (a > 0) { y[i] = v - a; } else { y[i] = v; x[i] = v + a; } }
                else if (a > 0) { y[i] = v + a; } else { y[i] = v; x[i] = v - a; }
            }
        }
        for (let c in 0..<channels) {
            let l = lines[c];
            if (isHeard[c]) { curves[m.curves[m.mux[c]]].apply(heights[c], l, half, sound); } else { for (let i in 0..<half) { l[i] = 0; } }
            turners[if (mode.isLong) 1 else 0].turn(l, waves[c]);
        }
        return joined(n, isLeftLong, isRightLong);
    }

    // Mêle le début de ce bloc à la fin de celui d'avant.
    private method(int[]) joined(n: int, isLeftLong: bool, isRightLong: bool) {
        let out: int[] = [];
        let slope = slopes[if (isLeftLong) 1 else 0];
        let wide = if (isLeftLong) large / 2 else small / 2;
        let from = n / 4 - wide / 2;        // avant, ce bloc se tait ; après wide, il est seul
        if (before > 0) {
            // Les deux blocs se croisent entre leurs milieux. Le précédent a gardé sa seconde moitié, déjà effacée comme il faut.
            let count = before / 4 + n / 4;
            let shift = n / 4 - before / 4;                 // où tombe le début de ce qui sort, dans la première moitié de ce bloc
            var many = count;
            if (length > 0) { many = max(0, min(many, length - given)); }
            for (let i in 0..<many) {
                for (let c in 0..<channels) {
                    let k = i + shift;
                    var v = if (i < before / 2) tails[c][i] else 0;
                    if (k >= from) { v += if (k < from + wide) waves[c][k] * slope[k - from] else waves[c][k]; }
                    out.push(if (v < 1) (if (v > -1) round(v * 32767) else -32768) else 32767);
                }
            }
            given += many;
        }
        let down = slopes[if (isRightLong) 1 else 0];
        let end = if (isRightLong) large / 2 else small / 2;
        let begin = n / 4 - end / 2;
        for (let c in 0..<channels) {
            let w = waves[c];
            let t = tails[c];
            for (let i in 0..<n / 2) { t[i] = if (i < begin) w[n / 2 + i] else if (i < begin + end) w[n / 2 + i] * down[end - 1 - i + begin] else 0; }
        }
        before = n;
        return out;
    }
}
