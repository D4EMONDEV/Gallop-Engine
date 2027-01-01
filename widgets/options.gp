// Un écran d'options : une case, un curseur, une liste, un champ à écrire.
//
//     Volume              Slider { setting = Volume }
//     Plein écran         CheckBox { setting = Fullscreen }
//     Ombres              Dropdown { setting = Shadows }
//     Difficulté          Dropdown { options = ["Facile", "Normal", "Difficile"]; keepAs = "difficulté" }
//     Nom du pilote       TextField { keepAs = "pilote" }
//
// Avec `setting`, il règle le jeu lui-même. Avec `keepAs`, son choix est gardé sous ce nom, et se lit de n'importe quelle scène :
//
//     let level = world().options().load<int>("difficulté") ?? 1;
//
// Dans les deux cas, le joueur retrouve ce qu'il a choisi la fois d'après. `changed` dit chaque changement, et aussi, au début, ce qu'il avait gardé.
import platform.input;
import platform.line;
import saves;
import scene;
import settings;
import signals;
import ui;
import widgets;
import widgets.drawing;

private let CALM = 0.3;                     // un choix se garde quand on n'y touche plus depuis ce temps : un fichier à chaque cran ferait sauter des images
private let SHARE = 0.45;                   // où commence ce que l'on règle, s'il y a de la place : les lignes d'un menu s'alignent
private let SMOOTH = [Antialiasing.None, Antialiasing.FXAA, Antialiasing.MSAA2, Antialiasing.MSAA4, Antialiasing.MSAA8];
private let SHADES = [ShadowQuality.None, ShadowQuality.Low, ShadowQuality.Medium, ShadowQuality.High];

// Ce que chacun sait régler dans le jeu.
method(GameSetting[]) settingsFor(kind: string) {
    return match (kind) {
        "CheckBox" => [GameSetting.None, GameSetting.Fullscreen, GameSetting.Vsync, GameSetting.Halo];
        "Slider" => [GameSetting.None, GameSetting.Volume, GameSetting.RenderScale];
        "Dropdown" => [GameSetting.None, GameSetting.Antialiasing, GameSetting.Shadows, GameSetting.MaxFps];
        else => [GameSetting.None];
    };
}

// Ce qu'ils ont tous : un texte à gauche, et à droite ce qui se règle. Sans texte, ce qui se règle prend toute la place.
abstract class OptionWidget extends Selectable {
    var text: string = "Réglage";           // ce qui s'écrit devant
    var size: double = 24;                  // la hauteur des lettres
    var color: Color = rgb(52, 104, 214);   // de ce qui est choisi
    var background: Color = rgb(44, 52, 68);        // de ce qui se règle
    var textColor: Color = Color.White;
    var font: string = "";                  // un fichier .ttf ; vide : la police habituelle
    var keepAs: string = "";                // le nom sous lequel le choix du joueur est gardé, pour qu'il le retrouve ; vide : il est oublié
    private var myField: Rect = Rect { };
    private var isBack: bool = false;       // il vient de retrouver ce qui était gardé, et ne l'a pas encore dit
    private var calm: double? = null;       // depuis quand il a changé, s'il n'est pas encore gardé

    // --- Ce que chacun fait à sa façon ---

    // Ce qu'on lui demande de régler dans le jeu, et sous quel nom settingsFor le connaît.
    method(GameSetting) asked() { return GameSetting.None; }
    method(string) kind() { return ""; }
    // La largeur de ce qui se règle, si rien ne la choisit.
    abstract method(double) own(hud: Hud);
    abstract method paintField(hud: Hud, f: Rect);
    // Dit ce qu'il vaut à qui l'écoute.
    abstract method announce();
    abstract method(bool) recall(from: Saves);
    abstract method store(to: Saves);
    // Prend ce que vaut le réglage du jeu, et le lui donne.
    method follow(w: World) { }
    method apply(w: World) { }
    // Pour l'éditeur : le montre comme au début du jeu, et rend de quoi revenir à ce que dit la scène.
    method(() => void) preview(w: World) { return () => { }; }

    // --- Ce que tous font pareil ---

    method(Rect) field() { return myField; }
    method(double) wide(hud: Hud, s: string) { return hud.textWidth(s, size, font); }
    method ink(hud: Hud, x: double, f: Rect, s: string, color: Color) { hud.text(x, f.y + (f.height - hud.lineHeight(size, font)) / 2, s, size, inked(color), font); }

    private method(double) lead(hud: Hud) { return if (text == "") 0 else wide(hud, text) + size * 0.8; }
    override method(double[]) natural(hud: Hud) { return [lead(hud) + own(hud), hud.lineHeight(size, font) + 0.7 * size]; }

    override method paint(hud: Hud) {
        let r = rect();
        let before = lead(hud);
        let from = if (before > 0 && r.width > natural(hud)[0] + 1) max(before, r.width * SHARE) else before;
        myField = Rect { x: r.x + from, y: r.y, width: max(0, r.width - from), height: r.height };
        surround(hud, r, 6);
        if (text != "") { ink(hud, r.x, r, text, textColor); }
        paintField(hud, myField);
    }

    // Ce qu'il y règle vraiment : un curseur ne sait pas choisir des ombres.
    method(GameSetting) goal() { return if (settingsFor(kind()).contains(asked())) asked() else GameSetting.None; }

    override method start() {
        if (goal() != asked()) { say("« ${entity().name} » : un ${kind()} ne règle pas ${asked()}"); }
        if (goal() == GameSetting.None && keepAs != "") { isBack = recall(world().options()); }
    }
    override method beforeQuit() { keep(world()); }

    // Le joueur, ou un signal, vient d'en changer la valeur.
    method report() {
        if (let w = worldOrNull()) { apply(w); }
        calm = 0;
        announce();
    }

    // --- Pour Desk ---

    method live(w: World, seconds: double) {
        if (isBack) { isBack = false; announce(); }
        if (goal() != GameSetting.None) { follow(w); }
        age(seconds);
    }
    method age(seconds: double) { }
    method(bool) isLate() { return calm != null; }
    // Le garde, s'il est tranquille depuis assez longtemps ou s'il n'est plus là. Vrai si c'est fait.
    method(bool) keepLater(w: World, seconds: double) {
        calm = (calm ?? return true) + seconds;
        if (calm! < CALM && isThere()) { return false; }
        keep(w);
        return true;
    }
    method keep(w: World) {
        if (calm == null) { return; }
        calm = null;
        if (goal() != GameSetting.None) { w.keepSetting(goal()); } else if (keepAs != "") { store(w.options()); }
    }
}

// --- Une case ---

// Une case à cocher.
class CheckBox extends OptionWidget {
    var isChecked: bool = false;            // elle est cochée
    var setting: GameSetting = GameSetting.None;            // ce qu'elle règle dans le jeu, sans une ligne de code
    let changed: SignalOf<bool> = SignalOf<bool> { };       // elle vient de changer : cochée, ou non

    // Comme si le joueur le faisait.
    method set(value: bool) { if (value != isChecked) { isChecked = value; report(); } }

    override method(GameSetting) asked() { return setting; }
    override method(string) kind() { return "CheckBox"; }
    override method announce() { changed.send(isChecked); }
    override method(bool) recall(from: Saves) {
        let old = isChecked;
        isChecked = from.load<bool>(keepAs) ?? old;
        return isChecked != old;
    }
    override method store(to: Saves) { to.save(keepAs, isChecked); }
    override method follow(w: World) { isChecked = match (setting) { Fullscreen => w.window.isFullscreen; Vsync => w.graphics.hasVsync; else => w.graphics.hasHalo; }; }
    override method(() => void) preview(w: World) { let old = isChecked; if (goal() != GameSetting.None) { follow(w); } return () => { isChecked = old; }; }
    override method apply(w: World) {
        match (goal()) { Fullscreen => { w.window.isFullscreen = isChecked; } Vsync => { w.graphics.hasVsync = isChecked; } Halo => { w.graphics.hasHalo = isChecked; } else => { } }
    }

    private method(double) side() { return size * 1.2; }
    override method(double) own(hud: Hud) { return side(); }
    override method paintField(hud: Hud, f: Rect) {
        let s = side();
        let y = f.y + (f.height - s) / 2;
        hud.box(f.x, y, s, s, s * 0.22, shaded(if (isChecked) color else background));
        if (isChecked) { tick(hud, f.x, y, s, inked(Color.White)); } else { hud.frame(f.x, y, s, s, s * 0.22, 1.5, faded(textColor, 70)); }
    }
    override method pick() { set(!isChecked); }
}

// --- Un curseur ---

// Un curseur : un nombre, entre deux autres.
class Slider extends OptionWidget {
    var value: double = 0.5;                // où il est,
    var minValue: double = 0;               // tout à gauche,
    var maxValue: double = 1;               // et tout à droite
    var step: double = 0.05;                // de combien il avance à chaque cran ; 0 : aussi finement que l'on veut
    var setting: GameSetting = GameSetting.None;            // ce qu'il règle dans le jeu, sans une ligne de code
    var showsValue: bool = true;            // le nombre s'écrit à droite
    var isPercent: bool = true;             // « 80 % », et non « 0,8 »
    var suffix: string = "";                // ce qui s'écrit après le nombre, comme « m »
    let changed: SignalOf<double> = SignalOf<double> { };   // il vient de bouger : voici son nombre
    private var myTrack: Rect = Rect { };

    // Comme si le joueur le faisait.
    method set(value: double) {
        let v = neat(value);
        if (abs(v - this.value) > 1e-9) { this.value = v; report(); }
    }
    // Ce nombre, sur un cran et entre les deux bouts.
    private method(double) neat(x: double) {
        let on = if (step > 0) minValue + round((x - minValue) / step) * step else x;
        return max(minValue, min(maxValue, round(on * 1e6) / 1e6));
    }

    override method(GameSetting) asked() { return setting; }
    override method(string) kind() { return "Slider"; }
    override method announce() { changed.send(value); }
    override method(bool) recall(from: Saves) {
        let old = value;
        value = neat(from.load<double>(keepAs) ?? return false);
        return value != old;
    }
    override method store(to: Saves) { to.save(keepAs, value); }
    override method follow(w: World) { value = if (setting == GameSetting.Volume) w.volume else w.graphics.renderScale; }
    override method(() => void) preview(w: World) { let old = value; if (goal() != GameSetting.None) { follow(w); } return () => { value = old; }; }
    override method apply(w: World) { match (goal()) { Volume => { w.volume = value; } RenderScale => { w.graphics.renderScale = value; } else => { } } }

    private method(string) written(x: double) {
        if (isPercent) { return "${round(x * 100)} %"; }
        var digits = 0;
        var k = if (step > 0) step else 0.01;
        while (digits < 4 && abs(k - round(k)) > 1e-6) { k *= 10; digits++; }
        return decimal(x, digits) + (if (suffix == "") "" else " " + suffix);
    }

    override method(double) own(hud: Hud) { return 260; }
    override method paintField(hud: Hud, f: Rect) {
        let knob = size * 0.42;
        let room = if (showsValue) max(wide(hud, written(minValue)), wide(hud, written(maxValue))) + size * 0.5 else 0;
        let track = Rect { x: f.x + knob, y: f.y, width: max(1, f.width - 2 * knob - room), height: f.height };
        myTrack = track;
        let middle = f.y + f.height / 2;
        let part = if (maxValue > minValue) max(0, min(1, (value - minValue) / (maxValue - minValue))) else 0;
        hud.box(track.x, middle - 3, track.width, 6, 3, shaded(background));
        if (part > 0) { hud.box(track.x, middle - 3, track.width * part, 6, 3, shaded(color)); }
        hud.box(track.x + track.width * part - knob, middle - knob, 2 * knob, 2 * knob, knob, inked(Color.White));
        if (showsValue) { let s = written(value); ink(hud, f.x + f.width - wide(hud, s), f, s, textColor); }
    }

    override method(bool) keepsMouse() { return true; }
    override method grab(x: double, y: double, isFirst: bool) { set(minValue + (x - myTrack.x) / myTrack.width * (maxValue - minValue)); }
    override method(bool) nudge(way: int) { set(value + way * (if (step > 0) step else (maxValue - minValue) / 20)); return true; }
}

// --- Une liste ---

// Une liste dont on choisit une ligne. Elle s'ouvre par un clic ou « Valider » ; ← et → passent d'une ligne à l'autre sans l'ouvrir.
class Dropdown extends OptionWidget {
    let options: string[] = [];             // ses lignes ; aucune, avec un réglage du jeu : celles qui lui vont
    var value: int = 0;                     // le rang de celle qui est choisie ; 0 pour la première
    var setting: GameSetting = GameSetting.None;            // ce qu'elle règle dans le jeu, sans une ligne de code
    let changed: SignalOf<int> = SignalOf<int> { };         // on vient d'en choisir une autre : voici son rang
    private var isOpen: bool = false;
    private var lit: int = -1;              // celle que l'on choisirait
    private var first: int = 0;             // la première que l'on voit, si toutes ne tiennent pas
    private var myList: Rect = Rect { };
    private var high: double = 1;           // la hauteur d'une ligne

    // Comme si le joueur le faisait.
    method set(value: int) {
        let v = max(0, min(value, names().length - 1));
        if (v != this.value) { this.value = v; report(); }
    }

    // Ses lignes. Pour le lissage et les ombres, elles sont dans l'ordre du plus léger au plus beau ; pour les images par seconde, une ligne sans nombre ne limite rien.
    method(string[]) names() {
        if (options.length > 0) { return options; }
        return match (setting) {
            Antialiasing => ["Aucun", "FXAA", "MSAA 2x", "MSAA 4x", "MSAA 8x"]; Shadows => ["Aucune", "Simples", "Moyennes", "Fines"]; MaxFps => ["30", "60", "120", "144", "Sans limite"];
            else => [];
        };
    }
    // Le texte de la ligne choisie.
    method(string) chosen() { let all = names(); return if (value >= 0 && value < all.length) all[value] else if (setting == GameSetting.MaxFps) "${worldOrNull()?.graphics?.maxFps ?? 0}" else ""; }

    override method(GameSetting) asked() { return setting; }
    override method(string) kind() { return "Dropdown"; }
    override method announce() { changed.send(value); }
    override method(bool) recall(from: Saves) {
        let old = value;
        value = max(0, min(from.load<int>(keepAs) ?? return false, names().length - 1));
        return value != old;
    }
    override method store(to: Saves) { to.save(keepAs, value); }
    override method follow(w: World) {
        value = match (setting) { Antialiasing => SMOOTH.indexOf(w.graphics.antialiasing) ?? 0; Shadows => SHADES.indexOf(w.graphics.shadows) ?? 0; else => names().map(n => numberIn(n)).indexOf(w.graphics.maxFps) ?? -1; };
    }
    override method(() => void) preview(w: World) { let old = value; if (goal() != GameSetting.None) { follow(w); } return () => { value = old; }; }
    override method apply(w: World) {
        match (goal()) {
            Antialiasing => { w.graphics.antialiasing = SMOOTH[min(value, SMOOTH.length - 1)]; }
            Shadows => { w.graphics.shadows = SHADES[min(value, SHADES.length - 1)]; }
            MaxFps => { w.graphics.maxFps = numberIn(chosen()); }
            else => { }
        }
    }
    private static method(int) numberIn(s: string) {
        var n = 0;
        for (let c in s) { if (c >= '0' && c <= '9') { n = n * 10 + (int(c) - int('0')); } }
        return n;
    }

    override method(double) own(hud: Hud) { return (names().map(n => wide(hud, n)).max() ?? 0) + size * 2.2; }
    override method paintField(hud: Hud, f: Rect) {
        hud.box(f.x, f.y, f.width, f.height, 8, shaded(background));
        ink(hud, f.x + size * 0.6, f, chosen(), textColor);
        chevron(hud, f.x + f.width - size * 1.3, f.y + (f.height - size) / 2, size, inked(textColor));
    }

    // La liste ouverte, par-dessus tout le reste : sous le champ s'il y a la place, sinon au-dessus, sinon là où elle tient.
    method paintList(hud: Hud) {
        if (!isOpen) { return; }
        let f = field();
        let all = names();
        high = f.height;
        let count = max(1, min(all.length, int((hud.height - 32) / high)));
        let tall = count * high + 8;
        let y = if (f.y + f.height + 4 + tall <= hud.height - 8) f.y + f.height + 4 else if (f.y - 4 - tall >= 8) f.y - 4 - tall else max(8, hud.height - 8 - tall);
        first = max(0, min(first, all.length - count));
        myList = Rect { x: f.x, y: y, width: f.width, height: tall };
        hud.box(f.x - 1, y - 1, f.width + 2, tall + 2, 9, toward(background, Color.White, 0.25));
        hud.box(f.x, y, f.width, tall, 8, background);
        for (let i in 0..<count) {
            let rank = first + i;
            let r = Rect { x: f.x + 4, y: y + 4 + i * high, width: f.width - 8, height: high };
            if (rank == lit) { hud.box(r.x, r.y, r.width, r.height, 6, color); }
            ink(hud, f.x + size * 0.6, r, all[rank], textColor);
            if (rank == value) { tick(hud, f.x + f.width - size * 1.3, r.y + (high - size) / 2, size, textColor); }
        }
        // Il y en a d'autres, au-dessus ou au-dessous.
        if (count < all.length) { hud.box(f.x + f.width - 5, y + 4 + (tall - 8) * first / all.length, 3, (tall - 8) * count / all.length, 1.5, faded(textColor, 120)); }
    }

    override method pick() {
        if (names().length == 0) { return; }
        isOpen = true;
        lit = max(0, value);
        first = lit;                        // la ligne choisie se voit ; paintList recule ce qu'il faut
    }
    override method(bool) nudge(way: int) { set(value + way); return true; }
    override method(bool) isCapturing() { return isOpen; }
    override method abandon() { isOpen = false; }
    override method(Pointer) pointer() { return if (isOpen && lit < 0) Pointer.Arrow else Pointer.Hand; }

    override method(bool) capture(input: Input, x: double, y: double, way: double[]?, isByMouse: bool) {
        let all = names();
        let count = int((myList.height - 8) / high + 0.5);
        if (isByMouse) {
            if (input.wheel != 0) { first = max(0, min(first - round(input.wheel), all.length - count)); }
            lit = if (myList.has(x, y)) min(first + max(0, int((y - myList.y - 4) / high)), all.length - 1) else -1;
            if (input.wasClicked(MouseButton.Left)) { if (lit >= 0) { set(lit); } isOpen = false; }
        } else if (way != null && way![1] != 0) {
            lit = max(0, min(lit + int(way![1]), all.length - 1));
            first = max(lit - count + 1, min(first, lit));
        }
        if (input.wasPressed("Valider")) { if (lit >= 0) { set(lit); } isOpen = false; } else if (input.wasPressed("Retour")) { isOpen = false; }
        return true;
    }
}

// --- Un champ ---

// Un champ où l'on écrit. Un clic ou « Valider » y met le curseur ; Entrée finit, Échap y renonce. Pendant ce temps, les touches ne commandent plus le jeu.
class TextField extends OptionWidget {
    var value: string = "";                 // ce qui y est écrit
    var placeholder: string = "";           // ce qui se lit quand il est vide
    var maxLength: int = 20;                // combien de lettres au plus ; 0 : autant que l'on veut
    let changed: SignalOf<string> = SignalOf<string> { };   // on vient d'y écrire ou d'y effacer une lettre
    let submitted: SignalOf<string> = SignalOf<string> { };         // on a fini, par Entrée
    private var line: TextLine? = null;     // pendant que l'on écrit,
    private var before: string = "";        // et ce qui y était
    private var first: int = 0;             // la première lettre que l'on voit, si toutes ne tiennent pas
    private var still: double = 0;          // depuis quand on n'a rien tapé : le curseur ne clignote pas pendant que l'on écrit
    private var atX: double = 0;
    private var widthOf: (string) => double = s => 0;

    // Comme si le joueur le faisait.
    method write(text: string) { if (text != value) { value = text; report(); } }

    override method announce() { changed.send(value); }
    override method(bool) recall(from: Saves) {
        let old = value;
        value = from.load<string>(keepAs) ?? old;
        return value != old;
    }
    override method store(to: Saves) { to.save(keepAs, value); }

    override method(double) own(hud: Hud) { return 260; }
    override method paintField(hud: Hud, f: Rect) {
        widthOf = s => wide(hud, s);
        hud.box(f.x, f.y, f.width, f.height, 8, shaded(background));
        let x = f.x + size * 0.5;
        let room = f.width - size;
        let tall = hud.lineHeight(size, font);
        let y = f.y + (f.height - tall) / 2;
        // Le texte glisse pour que le curseur se voie toujours.
        if (let l = line) {
            hud.frame(f.x, f.y, f.width, f.height, 8, 2, color);
            first = min(first, l.caret);
            while (first < l.caret && widthOf(value.substring(first, l.caret)) > room) { first++; }
        } else { first = 0; }
        first = min(first, value.length);
        var end = value.length;
        while (end > first && widthOf(value.substring(first, end)) > room) { end--; }
        if (value == "" && line == null) { ink(hud, x, f, placeholder, faded(textColor, 110)); return; }
        if (let l = line) {
            let from = max(first, min(l.low(), end));
            let to = max(first, min(l.high(), end));
            if (from < to) { hud.box(x + widthOf(value.substring(first, from)), y, widthOf(value.substring(from, to)), tall, 2, faded(color, 170)); }
        }
        ink(hud, x, f, value.substring(first, end), textColor);
        if (let l = line) { if (still - floor(still) < 0.6) { hud.box(x + widthOf(value.substring(first, l.caret)), y, 2, tall, 0, textColor); } }
    }

    override method(Pointer) pointer() { return Pointer.Text; }
    override method(bool) isCapturing() { return line != null; }
    override method(bool) isWriting() { return line != null; }
    override method(bool) isField() { return true; }
    override method abandon() { line = null; }
    override method age(seconds: double) { still += seconds; }

    // Tout est choisi : ce que l'on tape le remplace.
    override method pick() { if (line == null) { begin(0); } }
    private method begin(anchor: int) {
        before = value;
        still = 0;
        line = TextLine { text: value, caret: value.length, anchor: anchor, most: maxLength };
    }
    private method(int) rankAt(l: TextLine, x: double) { return l.rankAt(x - field().x - size * 0.5 + widthOf(value.substring(0, first)), widthOf); }

    override method grab(x: double, y: double, isFirst: bool) {
        if (line != null) { return; }
        begin(value.length);
        line!.go(rankAt(line!, x), false);
        atX = x;
    }

    override method(bool) capture(input: Input, x: double, y: double, way: double[]?, isByMouse: bool) {
        let l = line ?? return false;
        if (input.wasClicked(MouseButton.Left)) {
            // Un clic ailleurs finit d'écrire, et sert aussi à ce qui est dessous.
            if (!field().has(x, y)) { line = null; return false; }
            if (input.clicks == 2) { l.chooseAll(); } else { l.go(rankAt(l, x), input.isDown(Key.Shift)); }
            still = 0;
        } else if (input.isMouseDown(MouseButton.Left) && x != atX) { l.go(rankAt(l, x), true); still = 0; }
        atX = x;
        let caret = l.caret;
        l.type(input);
        if (l.text != value || l.caret != caret) { still = 0; }
        write(l.text);
        if (input.wasPressed(Key.Escape)) { line = null; write(before); }
        else if (input.wasPressed(Key.Enter)) { line = null; submitted.send(value); }
        else if (input.wasPressed(Key.Tab) || input.wasPressed("Valider") || input.wasPressed("Retour")) { line = null; }          // ces deux-là, à la manette
        return true;
    }
}
