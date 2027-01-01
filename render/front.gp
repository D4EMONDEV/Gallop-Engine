// Dessiner dans une fenêtre : des formes à plat, des textes et des images, par-dessus ce qu'un Painter a dessiné en 3D.
//
//     let front = Front(instance => screen.surface(instance));
//     let painter = Painter(front.card, 4);
//     while (screen.isOpen) {
//         screen.read();
//         front.begin(width, height);                     // sa taille, en vrais pixels
//         front.sheet(painter.draw(frame, width, height), 0, 0);
//         front.text(20, 20, "Bonjour !", 24, Color.White);
//         front.show();
//     }
//
// Sans fenêtre, front.develop() prend la place de front.show(), et donne les pixels au programme.
import native.vulkan;
import render.vulkan.device;
import render.vulkan.memory;
import render.vulkan.orders;
import render.vulkan.pipelines;
import render.vulkan.window;

private let FOR_FORMS = VK_BUFFER_USAGE_VERTEX_BUFFER_BIT;
private let TO_FILL = VK_IMAGE_USAGE_SAMPLED_BIT | VK_IMAGE_USAGE_TRANSFER_SRC_BIT | VK_IMAGE_USAGE_TRANSFER_DST_BIT;
private let TO_SEND = VK_IMAGE_USAGE_COLOR_ATTACHMENT_BIT | VK_IMAGE_USAGE_TRANSFER_SRC_BIT;
private let PLACING = VK_SHADER_STAGE_VERTEX_BIT;           // les étapes d'un shader : placer les coins, colorier
private let COLORING = VK_SHADER_STAGE_FRAGMENT_BIT;

// --- Les lettres ---

private let SIDE = 2048;                    // une grande image où chaque lettre n'est dessinée qu'une fois par taille
private let AIR = 2;                        // l'espace autour d'une lettre, qui peut dépasser un peu de sa place

private class Letter {
    let wide: double;                       // de combien avance le texte
    let x: int;                             // où elle est dans cette image ; -1 si elle ne se voit pas
    let y: int;
    let width: int;
    let height: int;
}

private class Letters {
    let sheet: Sheet;
    var font: string? = null;
    var isFull: bool = false;
    private let known: Letter[int] = [];
    private let wides: double[int] = [];
    private let heights: double[int] = [];
    private let fonts: string[] = [];
    private let ruler: Canvas = Canvas(1, 1);
    private var x: int = 0;                 // où ranger la suivante : par lignes, de gauche à droite
    private var y: int = 0;
    private var tall: int = 0;
    private var pixels: int[] = [];         // celles que la carte n'a pas encore
    private var parts: int[] = [];

    constructor(card: Card) { sheet = Sheet(card, SIDE, SIDE, COLORS, TO_FILL, 1, 1); }

    private method(int) fontNow() {
        let name = font ?? "";
        if (let i = fonts.indexOf(name)) { return i; }
        fonts.push(name);
        return fonts.length - 1;
    }
    private method(int) keyOf(size: double) { return fontNow() << 40 | round(size * 4) << 24; }

    method(double) width(c: char, size: double) {
        let key = keyOf(size) | int(c);
        if (let w = wides[key]) { return w; }
        ruler.font = font;
        let w = ruler.textWidth("${c}", round(size * 4) / 4.0);
        wides[key] = w;
        return w;
    }
    method(double) height(size: double) {
        let key = keyOf(size);
        if (let h = heights[key]) { return h; }
        ruler.font = font;
        let h = ruler.textHeight(round(size * 4) / 4.0);
        heights[key] = h;
        return h;
    }

    // Cette lettre, dessinée `quarter` quarts de pixel plus à droite.
    method(Letter) get(c: char, size: double, quarter: int) {
        let key = keyOf(size) | quarter << 21 | int(c);
        if (let l = known[key]) { return l; }
        let wide = width(c, size);
        if (c is ' ' or '\t' or '\n') { return keep(key, Letter { wide: wide, x: -1, y: 0, width: 0, height: 0 }); }
        let w = int(wide) + 2 + AIR * 2;
        let h = int(height(size)) + 2 + AIR;
        if (x + w > SIDE) { x = 0; y += tall; tall = 0; }
        if (y + h > SIDE || w > SIDE) { isFull = true; return Letter { wide: wide, x: -1, y: 0, width: 0, height: 0 }; }
        let drawing = Canvas(w, h);
        drawing.font = font;
        drawing.text(AIR + quarter / 4.0, 0, "${c}", round(size * 4) / 4.0, Color.White);
        parts.pushAll([pixels.length * 4, x, y, w, h]);
        pixels.pushAll(drawing.pixels());
        let l = Letter { wide: wide, x: x, y: y, width: w, height: h };
        x += w;
        tall = max(tall, h);
        return keep(key, l);
    }
    private method(Letter) keep(key: int, l: Letter) { known[key] = l; return l; }

    // Donne à la carte celles qui sont nouvelles.
    method send(card: Card) {
        if (parts.length == 0) { return; }
        let s = Store(card, pixels.length * 4, VK_BUFFER_USAGE_TRANSFER_SRC_BIT, Home.Written);
        s.putInts(pixels, 0);
        let all = parts;
        card.later(o => o.patch(sheet, s, all));
        pixels = [];
        parts = [];
    }

    // Quand il n'y a plus de place, on recommence avec celles qui servent encore.
    method restart() {
        known.clear();
        x = 0;
        y = 0;
        tall = 0;
        isFull = false;
    }
}

// --- Le dessin à plat ---

private let FORM = 20;                      // les nombres d'une forme : voir flat.vert

// Une image que la carte sait regarder, et la dernière fois qu'elle a servi.
private class Page {
    let table: Table;
    var last: int = 0;
}

// Des formes qui se suivent, et regardent la même image.
private class Run {
    let table: Table;
    let first: int;
    var count: int = 0;
}

class Front {
    var width: int = 0;                     // en vrais pixels
    var height: int = 0;
    var isUncapped: bool = false;           // plus vite que l'écran, pour mesurer
    var background: Color = Color.Black;
    let card: Card;
    private let surface: Surface?;          // null : il n'y a pas de fenêtre
    private let came: int;                  // le signal qu'une image de la fenêtre est libre
    private var chain: Chain? = null;
    private var paper: Sheet? = null;       // sans fenêtre, où dessiner,
    private var album: Store? = null;       // et où le programme lit les pixels
    private var mail: Store? = null;        // par où passent les images de send()
    private var photoPath: string? = null;

    private let lookForm: Handle;
    private let forms: Handle;
    private let vertex: Handle;
    private let fragment: Handle;
    private var painting: Handle? = null;
    private var paintingFormat: int = 0;
    private let edge: Handle;
    private let letters: Letters;
    private let lettersTable: Table;
    private var pictures: Page[Image] = [];
    private var sheets: Page[Sheet] = [];
    private var frames: int = 0;

    private var data: float[] = [];
    private var count: int = 0;
    private var runs: Run[] = [];
    private var store: Store;
    private var clips: double[] = [];       // les cadres ouverts, quatre nombres chacun
    private var left: double = 0;           // le dernier
    private var top: double = 0;
    private var right: double = 0;
    private var bottom: double = 0;

    // `open` reçoit l'instance de Vulkan, et donne la surface de la fenêtre. null : il n'y en a pas.
    constructor(open: ((int) => int)?) {
        let c = Card();
        card = c;
        surface = if (open == null) null else Surface(c, open);
        came = vkCreateSemaphore(c.device.code, VkSemaphoreCreateInfo { });
        let f = c.form([LOOK], COLORING);
        lookForm = f;
        forms = c.forms([f], PLACING, 8);
        vertex = c.shader(readBytes(inside("../shaders/flat.vert.spv"))!);
        fragment = c.shader(readBytes(inside("../shaders/flat.frag.spv"))!);
        let e = c.look(true, Edge.Stops);
        edge = e;
        let l = Letters(c);
        letters = l;
        c.later(o => o.move(l.sheet, READY));
        lettersTable = Table(c, f, [Given.Picture(l.sheet, e)]);
        store = Store(c, 2000 * FORM * 4, FOR_FORMS, Home.Written);
    }

    destructor() {
        card.rest();
        vkDestroySemaphore(card.device.code, came, null);
    }

    method(string) cardName() { return card.name; }

    // Commence une image de cette taille : celle de la fenêtre, en vrais pixels.
    method begin(width: int, height: int) {
        this.width = width;
        this.height = height;
        frames++;
        if (letters.isFull) { letters.restart(); }
        count = 0;
        runs = [];
        clips = [];
        left = 0;
        top = 0;
        right = width;
        bottom = height;
    }

    // --- Où dessiner ---

    // Rien ne se verra plus hors de ce cadre, jusqu'à unclip(). Un cadre dans un autre ne montre que ce qui est dans les deux.
    method clip(x: double, y: double, width: double, height: double) {
        clips.pushAll([left, top, right, bottom]);
        left = max(left, x);
        top = max(top, y);
        right = min(right, x + width);
        bottom = min(bottom, y + height);
    }
    method unclip() {
        bottom = clips.pop();
        right = clips.pop();
        top = clips.pop();
        left = clips.pop();
    }

    // Ce point est-il dans le cadre du moment ?
    method(bool) shows(x: double, y: double) { return x >= left && y >= top && x < right && y < bottom; }

    // --- Des formes ---

    method rect(x: double, y: double, width: double, height: double, color: Color) { add(null, 0, x, y, width, height, 0, 0, 0, 0, 0, 0, 0, color); }

    // Le tour d'un rectangle.
    method rect(x: double, y: double, width: double, height: double, thickness: double, color: Color) { add(null, 0, x, y, width, height, 0, 0, 0, 0, 0, thickness, 0, color); }

    // Un rectangle aux coins ronds, puis seulement son tour.
    method roundRect(x: double, y: double, width: double, height: double, radius: double, color: Color) { add(null, 0, x, y, width, height, 0, 0, 0, 0, radius, 0, 0, color); }
    method roundRect(x: double, y: double, width: double, height: double, radius: double, thickness: double, color: Color) {
        add(null, 0, x, y, width, height, 0, 0, 0, 0, radius, thickness, 0, color);
    }

    // Une ombre de ce rectangle, floue sur cette distance.
    method shadow(x: double, y: double, width: double, height: double, blur: double, color: Color) { add(null, 0, x, y, width, height, 0, 0, 0, 0, blur, 0, blur, color); }

    method circle(x: double, y: double, radius: double, color: Color) { roundRect(x - radius, y - radius, radius * 2, radius * 2, radius, color); }
    method circle(x: double, y: double, radius: double, thickness: double, color: Color) { roundRect(x - radius, y - radius, radius * 2, radius * 2, radius, thickness, color); }

    method line(x1: double, y1: double, x2: double, y2: double, thickness: double, color: Color) { add(null, 3, x1, y1, x2, y2, 0, 0, 0, 0, thickness, 0, 0, color); }

    method triangle(x1: double, y1: double, x2: double, y2: double, x3: double, y3: double, color: Color) { add(null, 4, x1, y1, x2, y2, x3, y3, 0, 0, 0, 0, 0, color); }

    // --- Du texte ---

    // Un fichier .ttf ; null : la police habituelle.
    method font(path: string?) { letters.font = path; }

    method text(x: double, y: double, text: string, size: double, color: Color) {
        var at = x;
        var down = round(y);
        for (let c in text) {
            if (c == '\n') { at = x; down += round(letters.height(size)); continue; }
            if (at > right) { continue; }
            let quarters = floor(at * 4 + 0.5);
            let l = letters.get(c, size, quarters & 3);
            if (l.x >= 0 && at + l.width > left) {
                add(lettersTable, 1, (quarters >> 2) - AIR, down, l.width, l.height, double(l.x) / SIDE, double(l.y) / SIDE,
                    double(l.x + l.width) / SIDE, double(l.y + l.height) / SIDE, 0, 0, 0, color);
            }
            at += l.wide;
        }
    }

    method(double) textWidth(text: string, size: double) {
        var most = 0.0;
        var wide = 0.0;
        for (let c in text) { if (c == '\n') { most = max(most, wide); wide = 0; } else { wide += letters.width(c, size); } }
        return max(most, wide);
    }
    method(double) textHeight(size: double) { return letters.height(size); }

    // --- Des images ---

    // Remplit cette image, au plus une fois par image de la fenêtre : `write` en range les pixels à l'adresse qu'il reçoit, comme les donne develop().
    method send(to: Sheet, write: (int) => void) {
        let size = to.width * to.height * 4;
        if (mail == null || mail!.size != size) { mail = Store(card, size, VK_BUFFER_USAGE_TRANSFER_SRC_BIT, Home.Written); }
        let from = mail!;
        write(from.place());
        card.later(o => o.fill(to, from));
    }
    method(Sheet) blank(width: int, height: int) { return Sheet(card, width, height, COLORS, TO_FILL, 1, 1); }

    // Une image à cette taille. Elle est donnée à la carte la première fois.
    method image(image: Image, x: double, y: double, width: double, height: double) { this.image(image, x, y, width, height, Color.White); }

    // De même, teintée par cette couleur.
    method image(image: Image, x: double, y: double, width: double, height: double, color: Color) {
        var v = pictures[image];
        if (v == null) {
            let s = Sheet(card, image.width, image.height, COLORS, TO_FILL, 1, 1);
            let from = Store(card, image.width * image.height * 4, VK_BUFFER_USAGE_TRANSFER_SRC_BIT, Home.Written);
            from.putInts(image.pixels(), 0);
            card.run(o => o.fill(s, from));
            v = Page { table: Table(card, lookForm, [Given.Picture(s, edge)]) };
            pictures[image] = v!;
        }
        v!.last = frames;
        add(v!.table, 2, x, y, width, height, 0, 0, 1, 1, 0, 0, 0, color);
    }

    // Une image que la carte vient de dessiner, à sa taille : celle d'un Painter.
    method sheet(s: Sheet, x: double, y: double) { sheet(s, round(x), round(y), s.width, s.height); }
    // De même, à une autre taille.
    method sheet(s: Sheet, x: double, y: double, width: double, height: double) {
        let v = sheets[s] ?? Page { table: Table(card, lookForm, [Given.Picture(s, edge)]) };
        sheets[s] = v;
        v.last = frames;
        add(v.table, 2, x, y, width, height, 0, 0, 1, 1, 0, 0, 0, Color.White);
    }

    private method add(table: Table?, kind: int, a: double, b: double, c: double, d: double, e: double, f: double, g: double, h: double, radius: double, thickness: double,
            blur: double, color: Color) {
        if (right <= left || bottom <= top) { return; }
        // Une forme sans image va avec celles d'avant, quelle que soit la leur.
        if (runs.length == 0 || table != null && runs[runs.length - 1].table != table) { runs.push(Run { table: table ?? lettersTable, first: count }); }
        let at = count * FORM;
        while (data.length < at + FORM) { data.push(0); }
        let t = data;
        t[at] = float(a); t[at + 1] = float(b); t[at + 2] = float(c); t[at + 3] = float(d);
        t[at + 4] = float(e); t[at + 5] = float(f); t[at + 6] = float(g); t[at + 7] = float(h);
        t[at + 8] = float(color.red() / 255.0); t[at + 9] = float(color.green() / 255.0); t[at + 10] = float(color.blue() / 255.0); t[at + 11] = float(color.alpha() / 255.0);
        t[at + 12] = float(radius); t[at + 13] = float(thickness); t[at + 14] = float(blur); t[at + 15] = float(kind);
        t[at + 16] = float(left); t[at + 17] = float(top); t[at + 18] = float(right); t[at + 19] = float(bottom);
        count++;
        runs[runs.length - 1].count++;
    }

    // --- Montrer ---

    // La prochaine image montrée ira aussi dans ce fichier .png.
    method photo(path: string) { photoPath = path; }

    private method(Chain) renew() {
        card.rest();
        let c = Chain(surface!, chain?.code ?? 0, width, height, isUncapped);
        chain = c;
        return c;
    }

    // Montre tout ce qui a été dessiné depuis begin(), et attend le moment de l'image suivante.
    method show() {
        if (width == 0 || height == 0) { return; }
        var c = chain ?? renew();
        if (c.width != width || c.height != height || c.isUncapped != isUncapped) { c = renew(); }
        var free = c.next(came);
        if (free == null) { c = renew(); free = c.next(came); }
        let i = free ?? return;
        prepare(c.format);
        let shot = if (photoPath == null) null else Store(card, c.width * c.height * 4, VK_BUFFER_USAGE_TRANSFER_DST_BIT, Home.Read);
        card.run(o => {
            o.moveOther(c.images[i], VK_IMAGE_LAYOUT_UNDEFINED, DRAWN);
            paint(o, c.views[i], c.width, c.height);
            if (let a = shot) {
                o.moveOther(c.images[i], DRAWN, TAKEN);
                o.copyOther(c.images[i], c.width, c.height, a);
                o.settle();
                o.moveOther(c.images[i], TAKEN, SHOWN);
            } else { o.moveOther(c.images[i], DRAWN, SHOWN); }
        }, came, c.ready[i]);
        if (let a = shot) { savePhoto(a, c); }
        if (!c.show(i)) { renew(); }
        clean();
    }

    // Sans fenêtre : les pixels de tout ce qui a été dessiné depuis begin(), bleu, vert, rouge et un quatrième octet. Ils ne valent que jusqu'à la suivante.
    method(Store) develop() {
        var p = paper;
        if (p == null || p.width != width || p.height != height) {
            paper = null;                   // sa mémoire est rendue avant d'en prendre une autre
            album = null;
            p = Sheet(card, width, height, COLORS, TO_SEND, 1, 1);
            paper = p;
            album = Store(card, width * height * 4, VK_BUFFER_USAGE_TRANSFER_DST_BIT, Home.Read);
        }
        prepare(COLORS);
        card.run(o => {
            o.move(p!, DRAWN);
            paint(o, p!.view, width, height);
            o.copy(p!, album!);
        });
        clean();
        return album!;
    }

    // Sans fenêtre : garde tout ce qui a été dessiné depuis begin() dans ce fichier .png.
    method keep(path: string) {
        let picture = Canvas(width, height);
        picture.setPixels(develop().pixels().map(p => p | 0xFF000000));
        picture.save(path);
    }

    // Donne à la carte ce dont paint se servira.
    private method prepare(format: int) {
        letters.send(card);
        if (count * FORM * 4 > store.size) { store = Store(card, count * FORM * 8, FOR_FORMS, Home.Written); }
        store.put(data, 0, count * FORM);
        if (painting == null || paintingFormat != format) {
            painting = card.flat(vertex, fragment, forms, format, FORM * 4);
            paintingFormat = format;
        }
    }

    private method paint(o: Orders, view: int, width: int, height: int) {
        o.beginFlat(view, width, height, [background.red() / 255.0, background.green() / 255.0, background.blue() / 255.0, 1]);
        o.use(PAINT, painting!);
        o.tell(forms, PLACING, 0, [float(width), float(height)]);
        o.list(0, store);
        for (let r in runs) {
            o.give(PAINT, forms, 0, r.table);
            o.scatter(4, r.count, r.first);
        }
        o.end();
    }

    private method savePhoto(from: Store, c: Chain) {
        let isBlueFirst = c.format == VK_FORMAT_B8G8R8A8_UNORM;
        let picture = Canvas(c.width, c.height);
        picture.setPixels(from.pixels().map(p => 0xFF000000 | (if (isBlueFirst) p else (p & 0xFF) << 16 | p & 0xFF00 | p >> 16 & 0xFF)));
        picture.save(photoPath!);
        photoPath = null;
    }

    // Rend ce qui ne sert plus.
    private method clean() {
        for (let s, v in sheets.copy()) { if (v.last < frames) { sheets.remove(s); } }
        if (frames % 300 == 0) { for (let i, v in pictures.copy()) { if (frames - v.last > 300) { pictures.remove(i); } } }
    }

    // Une image déjà dessinée a changé depuis : la carte la reçoit de nouveau.
    method refresh(image: Image) { pictures.remove(image); }
}
