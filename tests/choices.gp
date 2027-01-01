// Un écran d'options : des cases, des curseurs, des listes et des champs, à la souris, au clavier et à la manette. Et ce que le joueur a choisi, gardé.
import maths.space;
import native.sdl;
import platform.input;
import runtime.kinds;
import runtime.play;
import saves;
import scene;
import settings;
import ui;
import widgets;
import widgets.options;

private let ENTER = SDL_SCANCODE_RETURN;
private let DOWN = SDL_SCANCODE_DOWN;
private let RIGHT = SDL_SCANCODE_RIGHT;
private let LEFT = SDL_SCANCODE_LEFT;
private let ESCAPE = SDL_SCANCODE_ESCAPE;

// Un écran où une lettre fait la moitié de sa hauteur en largeur, et qui retient ce que l'on y écrit.
private class Bench {
    let input: Input = Input { };
    let world: World;
    let texts: string[] = [];
    constructor(folder: string) { world = newWorld(input); world.saves = Saves { folder: folder }; }
    method paint() {
        texts.clear();
        world.screens!.paint(world, Hud { width: 1280, height: 720, write: (x, y, text, size, color, font) => { texts.push(text); }, measure: (text, size, font) => text.length * size / 2, tall: (size, font) => size,
            fill: (x, y, w, h, radius, color) => { }, edge: (x, y, w, h, radius, thickness, color) => { }, stroke: (x, y, a, b, thickness, color) => { }, paste: (file, x, y, w, h, color) => { }, sizeOf: file => null });
    }
    // Une image du jeu : un pas, puis le dessin.
    method turn(act: (Input) => void) { input.forget(); act(input); advance(world, 1.0 / 60); paint(); }
    method rest(seconds: double) { for (let i in 1..round(seconds * 60)) { turn(i => { }); } }
    method press(spot: int) { let key = SDL_GetKeyFromScancode(spot, 0, false); turn(i => i.setKey(key, spot, true, false)); turn(i => i.setKey(key, spot, false, false)); }
    method pad(button: int) { turn(i => i.setPad(button, true)); turn(i => i.setPad(button, false)); }
    method type(text: string) { turn(i => { i.typed = text; }); }
    method go(x: double, y: double) { turn(i => { i.mouseX = x; i.mouseY = y; }); }
    method down(x: double, y: double) { go(x, y); turn(i => { i.clicks = 1; i.setButton(1, true); }); }
    method up() { turn(i => i.setButton(1, false)); }
    method click(x: double, y: double) { down(x, y); up(); }
}
private method(T) put<T>(w: World, parent: Entity?, name: string, part: T) { return w.add(name, vec(0, 0, 0), parent).add(part); }
private method(string) fresh() { return createTempFolder()! + "/"; }

// Retient ce qu'un signal apporte.
private class Ear extends Component {
    let heard: string[] = [];
    var box: CheckBox? = null;
    override method start() { box?.changed.connect(b => heard.push("${b}")); }
    method note(x: double) { heard.push("${x}"); }
    method rank(n: int) { heard.push("rang ${n}"); }
    method word(s: string) { heard.push(s); }
}

test "une case se coche d'un clic, et le dit" {
    let b = Bench(fresh());
    let c = put(b.world, null, "Case", CheckBox { text: "Aides", size: 20, width: 400, height: 40, anchor: Anchor.TopLeft });
    let ear = put(b.world, null, "Oreille", Ear { box: c });
    b.paint();
    b.rest(0.1);
    check(!c.isChecked && ear.heard == [] && b.texts.contains("Aides") && b.world.freesMouse());
    b.click(30, 20);                                    // toute la ligne sert
    check(c.isChecked && ear.heard == ["true"]);
    b.click(600, 20);
    check(c.isChecked);
    b.press(DOWN);                                      // au clavier : une direction le choisit, Entrée le décoche
    b.press(ENTER);
    check(!c.isChecked && ear.heard == ["true", "false"]);
    c.isEnabled = false;
    b.click(30, 20);
    check(!c.isChecked);
    c.isEnabled = true;
    c.set(true);
    c.set(true);
    check(ear.heard == ["true", "false", "true"]);
}

test "un curseur suit la souris, même quand elle en sort" {
    let b = Bench(fresh());
    let s = put(b.world, null, "Curseur", Slider { text: "", size: 20, width: 300, height: 40, anchor: Anchor.TopLeft, maxValue: 10, step: 1, isPercent: false, suffix: "m", showsValue: false, value: 2 });
    let other = put(b.world, null, "Bouton", Button { width: 300, height: 40, y: 50, anchor: Anchor.TopLeft });
    let clicks = [0];
    other.clicked.connect(() => { clicks[0]++; });
    b.paint();
    b.down(150, 20);
    check(s.value == 5);
    b.go(213, 70);                                      // sur le bouton, sans relâcher
    check(s.value == 7);
    b.go(900, 300);
    check(s.value == 10);
    b.go(-50, 70);
    check(s.value == 0);
    b.go(100, 70);
    b.up();
    b.go(200, 20);
    check(s.value == 3 && clicks[0] == 0);
    // Au clavier : ← et → le bougent, ↓ va au suivant.
    b.press(RIGHT);
    check(s.value == 4);
    b.press(LEFT);
    b.press(LEFT);
    check(s.value == 2);
    b.press(DOWN);
    b.press(RIGHT);
    b.press(ENTER);
    check(s.value == 2 && clicks[0] == 1);
}

test "un curseur écrit son nombre comme on le lui demande" {
    let b = Bench(fresh());
    let s = put(b.world, null, "Curseur", Slider { value: 0.8 });
    b.paint();
    check(b.texts.contains("80 %"));
    s.isPercent = false;
    b.paint();
    check(b.texts.contains("0,80"));
    s.step = 0.5;
    s.suffix = "m";
    s.set(0.9);
    b.paint();
    check(s.value == 1 && b.texts.contains("1,0 m"));
    s.minValue = -10;
    s.maxValue = 10;
    s.step = 5;
    s.set(-7);
    b.paint();
    check(s.value == -5 && b.texts.contains("-5 m"));
}

test "une liste s'ouvre, et se ferme sur ce que l'on a choisi" {
    let b = Bench(fresh());
    let d = put(b.world, null, "Liste", Dropdown { text: "", size: 20, width: 200, height: 40, anchor: Anchor.TopLeft, options: ["Facile", "Normal", "Difficile"] });
    let under = put(b.world, null, "Bouton", Button { width: 200, height: 40, y: 90, anchor: Anchor.TopLeft });
    let clicks = [0];
    under.clicked.connect(() => { clicks[0]++; });
    b.paint();
    check(b.texts.contains("Facile") && !b.texts.contains("Normal"));
    b.click(50, 20);
    check(b.texts.contains("Normal") && b.world.keepsEscape());
    b.click(50, 110);                                   // la deuxième ligne, par-dessus le bouton
    check(d.value == 1 && d.chosen() == "Normal" && clicks[0] == 0 && !b.texts.contains("Difficile"));
    b.click(50, 20);
    b.click(700, 500);                                  // à côté : rien ne change
    check(d.value == 1 && !b.texts.contains("Difficile"));
    b.click(50, 110);
    check(clicks[0] == 1);
    // À la manette : A l'ouvre, la croix descend, A choisit ; B y renonce.
    b.pad(SDL_GAMEPAD_BUTTON_DPAD_UP);
    b.pad(SDL_GAMEPAD_BUTTON_SOUTH);
    b.pad(SDL_GAMEPAD_BUTTON_DPAD_DOWN);
    b.pad(SDL_GAMEPAD_BUTTON_DPAD_DOWN);
    b.pad(SDL_GAMEPAD_BUTTON_SOUTH);
    check(d.value == 2);
    b.pad(SDL_GAMEPAD_BUTTON_SOUTH);
    b.pad(SDL_GAMEPAD_BUTTON_DPAD_UP);
    b.pad(SDL_GAMEPAD_BUTTON_EAST);
    check(d.value == 2);
    b.pad(SDL_GAMEPAD_BUTTON_DPAD_LEFT);                // sans l'ouvrir
    check(d.value == 1 && clicks[0] == 1);
}

test "une longue liste défile, et reste dans l'écran" {
    let b = Bench(fresh());
    let d = put(b.world, null, "Liste", Dropdown { text: "", size: 20, width: 200, height: 40, anchor: Anchor.Bottom, options: (1..30).map(i => "Ligne ${i}"), value: 20 });
    b.paint();
    let r = d.rect();
    b.click(r.x + 20, r.y + 20);
    let seen = b.texts.filter(t => t.startsWith("Ligne "));
    check(seen.length == 18 && seen.contains("Ligne 21") && seen.contains("Ligne 30"));         // 17 lignes, et celle du champ
    b.turn(i => { i.wheel = 40; });
    check(b.texts.contains("Ligne 1") && !b.texts.contains("Ligne 30"));
    b.press(ESCAPE);
    b.press(DOWN);
    check(!b.texts.contains("Ligne 1") && d.value == 20);
}

test "on écrit dans un champ sans commander le jeu" {
    let b = Bench(fresh());
    let m = put(b.world, null, "Menu", Menu { isOpen: false, control: "Pause", width: 600, height: 300, layout: Layout.Column });
    let f = put(b.world, m.entity(), "Champ", TextField { text: "", size: 20, width: 300, height: 40, placeholder: "Ton nom", maxLength: 8 });
    let done = put(b.world, null, "Oreille", Ear { });
    f.submitted.connect(s => done.word(s));
    b.press(ESCAPE);
    check(m.isOpen && b.texts.contains("Ton nom") && !b.world.screens!.isTyping());
    let r = f.rect();
    b.click(r.x + 50, r.y + 20);
    check(b.world.screens!.isTyping() && b.world.screens!.pointer() == Pointer.Text);
    b.type("Gallop");
    b.turn(i => { i.typed = "p"; i.setKey(SDLK_P, SDL_SCANCODE_P, true, false); });         // P ouvre et ferme ce menu, mais c'est une lettre
    b.turn(i => i.setKey(SDLK_P, SDL_SCANCODE_P, false, false));
    check(m.isOpen && f.value == "Gallopp" && b.texts.contains("Gallopp"));
    b.press(SDL_SCANCODE_BACKSPACE);
    b.type("ing !");
    check(f.value == "Gallopin" && m.isOpen);           // huit lettres au plus
    b.press(ENTER);
    check(!b.world.screens!.isTyping() && m.isOpen && done.heard == ["Gallopin"]);
    // Échap y renonce, et ne ferme le menu qu'à la fois suivante.
    b.click(r.x + 290, r.y + 20);
    b.type("");
    b.press(SDL_SCANCODE_BACKSPACE);
    check(f.value == "Gallopi");
    b.press(ESCAPE);
    check(f.value == "Gallopin" && m.isOpen && !b.world.screens!.isTyping());
    b.press(ESCAPE);
    check(!m.isOpen);
}

test "un clic ailleurs finit un champ et sert à ce qui est dessous ; Tab passe au suivant" {
    let b = Bench(fresh());
    let at = (y: double) => TextField { text: "", size: 20, width: 300, height: 40, y: y, anchor: Anchor.TopLeft };
    let one = put(b.world, null, "Un", at(0));
    let two = put(b.world, null, "Deux", at(50));
    let c = put(b.world, null, "Case", CheckBox { text: "Aides", size: 20, width: 300, height: 40, y: 100, anchor: Anchor.TopLeft });
    b.paint();
    b.click(50, 20);
    b.type("abc");
    b.click(50, 120);
    check(one.value == "abc" && c.isChecked && !b.world.screens!.isTyping());
    b.click(50, 20);
    b.press(SDL_SCANCODE_TAB);
    b.type("def");
    check(one.value == "abc" && two.value == "def");
    b.press(ENTER);
    b.press(ENTER);                                     // tout est choisi : ce que l'on tape le remplace
    b.type("g");
    check(two.value == "g");
}

test "un long texte glisse pour que le curseur se voie" {
    let b = Bench(fresh());
    let f = put(b.world, null, "Champ", TextField { text: "", size: 20, width: 120, height: 40, anchor: Anchor.TopLeft, maxLength: 0 });
    b.paint();
    b.click(50, 20);
    b.type("abcdefghijklmnop");                         // dix lettres tiennent
    check(b.texts == ["ghijklmnop"]);
    b.press(SDL_SCANCODE_HOME);
    check(b.texts == ["abcdefghij"]);
    b.press(SDL_SCANCODE_END);
    b.press(ENTER);
    check(b.texts == ["abcdefghij"] && f.value.length == 16);
}

test "sans une ligne de code, un écran d'options règle le jeu, et le joueur le retrouve" {
    let folder = fresh();
    let b = Bench(folder);
    let w = b.world;
    let volume = put(w, null, "Volume", Slider { setting: GameSetting.Volume, width: 400, height: 40, y: 0, anchor: Anchor.TopLeft });
    let full = put(w, null, "Plein écran", CheckBox { setting: GameSetting.Fullscreen, width: 400, height: 40, y: 50, anchor: Anchor.TopLeft });
    let smooth = put(w, null, "Lissage", Dropdown { setting: GameSetting.Antialiasing, width: 400, height: 40, y: 100, anchor: Anchor.TopLeft });
    let shade = put(w, null, "Ombres", Dropdown { setting: GameSetting.Shadows, width: 400, height: 40, y: 150, anchor: Anchor.TopLeft });
    let fps = put(w, null, "Images", Dropdown { setting: GameSetting.MaxFps, width: 400, height: 40, y: 200, anchor: Anchor.TopLeft });
    b.rest(0.1);
    // Chacun montre d'abord ce que dit le projet.
    check(volume.value == 1 && !full.isChecked && smooth.chosen() == "MSAA 4x" && shade.chosen() == "Moyennes" && fps.chosen() == "Sans limite");
    check(!fileExists(folder + "settings/settings.blocks"));
    volume.set(0.3);
    full.pick();
    smooth.set(1);
    shade.nudge(-1);
    fps.set(1);
    check(w.volume == 0.3 && w.window.isFullscreen && w.graphics.antialiasing == Antialiasing.FXAA && w.graphics.shadows == ShadowQuality.Low && w.graphics.maxFps == 60);
    w.window.isFullscreen = false;                      // F11 : la case le montre
    b.rest(0.5);
    check(!full.isChecked);
    // La fois suivante. Ce que le joueur n'a pas touché suit le projet, même s'il a changé.
    let next = Bench(folder);
    next.world.use(ProjectSettings { graphics: GraphicsSettings { hasHalo: false, antialiasing: Antialiasing.MSAA8 } });
    next.world.recallSettings();
    check(next.world.volume == 0.3 && next.world.graphics.antialiasing == Antialiasing.FXAA && next.world.graphics.maxFps == 60 && !next.world.graphics.hasHalo);
    // Un jeu livré commence sans rien de gardé.
    let first = Bench(fresh());
    first.world.recallSettings();
    check(first.world.volume == 1 && first.world.saves.names() == []);
}

test "un choix du jeu se garde sous son nom, et se dit au début" {
    let folder = fresh();
    let make = () => {
        let b = Bench(folder);
        b.world.know<Ear>("Ear");
        b.world.act<Ear, int>("rank", (e, n) => e.rank(n));
        let ear = put(b.world, null, "Oreille", Ear { });
        let d = put(b.world, null, "Difficulté", Dropdown { options: ["Facile", "Normal", "Difficile"], value: 1, keepAs: "difficulté", width: 300, height: 40 });
        d.changed.calls.push("${ear.entity().id} Ear.rank");
        put(b.world, null, "Pilote", TextField { keepAs: "pilote", width: 300, height: 40, y: 50 });
        b.rest(0.1);
        return b;
    };
    let b = make();
    let ear = (b: Bench) => b.world.find("Oreille")!.get<Ear>()!.heard;
    check(ear(b) == [] && b.world.options().load<int>("difficulté") == null);
    b.world.find("Difficulté")!.get<Dropdown>()!.set(2);
    b.world.find("Pilote")!.get<TextField>()!.write("Bob");
    check(ear(b) == ["rang 2"] && !b.world.options().has("difficulté"));
    b.rest(0.5);
    check(b.world.options().load<int>("difficulté") == 2 && b.world.options().load<string>("pilote") == "Bob" && b.world.saves.names() == []);
    let next = make();
    check(ear(next) == ["rang 2"] && next.world.find("Difficulté")!.get<Dropdown>()!.chosen() == "Difficile" && next.world.find("Pilote")!.get<TextField>()!.value == "Bob");
}

test "un choix fait juste avant de quitter, ou de changer de scène, n'est pas perdu" {
    let folder = fresh();
    let b = Bench(folder);
    put(b.world, null, "Aides", CheckBox { keepAs: "aides" });
    b.rest(0.1);
    b.world.find("Aides")!.get<CheckBox>()!.set(true);
    b.world.finish();
    check(b.world.options().load<bool>("aides") == true);
    b.world.find("Aides")!.get<CheckBox>()!.set(false);
    b.rest(1 / 60.0);
    b.world.find("Aides")!.remove();
    b.rest(0.1);
    check(b.world.options().load<bool>("aides") == false);
}

test "un curseur ne règle pas ce qu'il ne sait pas régler" {
    let b = Bench(fresh());
    let said: string[] = [];
    b.world.hear = s => said.push(s);
    let s = put(b.world, null, "Ombres", Slider { setting: GameSetting.Shadows });
    b.rest(0.1);
    s.set(1);
    check(b.world.graphics == GraphicsSettings { } && s.value == 1);
    check(said == ["« Ombres » : un Slider ne règle pas Shadows"]);
}
