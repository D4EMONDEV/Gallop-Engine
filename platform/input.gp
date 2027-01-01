// Le clavier, la souris et la manette, tels que les voit une image du jeu.
//
//     if (input().wasPressed("Tirer")) { shoot(); }
//
// « Tirer » est une commande : platform/controls.gp dit ce qui la déclenche.
import core;
import native.sdl;
import platform.clipboard;
import platform.controls;

// Ce que montre la souris.
enum Pointer { Arrow, Text, Hand, Move, Across, Down }

// Tout ce qu'un Input sait à un moment, pour le donner à un autre programme.
struct Touches {
    keys: int[] = [];
    spots: int[] = [];
    buttons: int[] = [];
    fresh: int[] = [];
    freshSources: int[] = [];
    pads: int[] = [];                       // ce que l'on pousse sur la manette,
    amounts: double[] = [];                 // et de combien
    typedKeys: int[] = [];
    freshButtons: int[] = [];
    doneButtons: int[] = [];
    x: double = 0;
    y: double = 0;
    wheel: double = 0;
    lookX: double = 0;
    lookY: double = 0;
    typed: string = "";
    pasted: string? = null;                 // ce que vient d'apporter Ctrl + V
    clicks: int = 0;
}

private let SLACK = 0.15;                    // ce qu'un manche bouge sans que cela compte

class Input {
    private let keys: bool[int] = [];       // les touches enfoncées, par leur lettre
    private let spots: bool[int] = [];      // les mêmes, par leur place
    private let fresh: bool[int] = [];      // celles qui viennent de l'être, par leur lettre,
    private let freshSources: bool[int] = [];       // et par leur place, avec les boutons de la souris et de la manette
    private let pads: double[int] = [];     // ce que l'on pousse sur la manette, de 0 à 1
    private let buttons: bool[int] = [];
    private let freshButtons: bool[int] = [];
    private let doneButtons: bool[int] = [];
    private let typedKeys: bool[int] = [];
    var mouseX: double = 0;                 // où est la souris, en vrais pixels
    var mouseY: double = 0;
    var wheel: double = 0;                  // crans de la molette depuis l'image d'avant, négatifs vers le bas
    var across: double = 0;                 // de même vers la droite, pour une souris ou un pavé tactile qui le permet
    var typed: string = "";                 // texte tapé depuis l'image d'avant
    var clicks: int = 0;                    // 2 au second clic d'un double clic
    var isTyping: bool = false;             // on écrit dans un champ : les touches sont des lettres, et ne donnent plus de commande
    var clipboard: Clipboard = Clipboard { };       // ce que l'on a copié
    private var pasted: string? = null;
    private var lookX: double = 0;
    private var lookY: double = 0;
    private var controls: string[][string] = usualControls();
    private let sources: int[][string] = [];        // les mêmes, en nombres : trouvés quand on les demande

    // --- Les commandes ---

    // Cette commande est-elle tenue ? input().isDown("Courir")
    method(bool) isDown(control: string) { return strength(control) > 0.5; }

    // Vient-elle d'être donnée ? Vrai pendant une seule image.
    method(bool) wasPressed(control: string) {
        for (let s in sourcesOf(control)) { if (!isLetter(s) && (freshSources[s] ?? false)) { return true; } }
        return false;
    }
    private method(bool) isLetter(source: int) { return isTyping && source < MOUSE; }

    // De combien on la pousse, de 0 à 1 : une touche ne sait dire que 0 ou 1, et le manche d'une manette tout ce qu'il y a entre les deux.
    method(double) strength(control: string) {
        var most = 0.0;
        for (let s in sourcesOf(control)) {
            if (isLetter(s)) { continue; }
            most = max(most, if (freshSources[s] ?? false) 1 else if (s >= PAD) pads[s] ?? 0 else if (if (s >= MOUSE) buttons[s - MOUSE] ?? false else held(s)) 1 else 0);
        }
        return most;
    }

    // Entre deux commandes contraires, de -1 à 1 : between("Freiner", "Accélérer").
    method(double) between(less: string, more: string) { return strength(more) - strength(less); }

    // De -1 pour reculer à 1 pour avancer. De même vers la droite.
    method(double) ahead() { return between(BACK, AHEAD); }
    method(double) side() { return between(LEFT, RIGHT); }

    // Choisit ce qui donne une commande, ou en crée une : bind("Tirer", ["Mouse Left", "Pad RT"]). Pour un écran où le joueur règle ses touches.
    method bind(control: string, names: string[]) {
        for (let n in names) { if (sourceOf(n) == null) { throw EngineError { message: "la commande « ${control} » attend « ${n} », et aucune touche ne s'appelle ainsi" }; } }
        controls[control] = names;
        sources.remove(control);
    }
    method(string[]) bound(control: string) { return controls[control] ?? []; }
    method use(all: string[][string]) { controls = all; sources.clear(); }

    // Ce que l'on vient d'enfoncer, quoi que ce soit, sous le nom qu'attend bind ; null si rien.
    method(string?) pressed() { for (let s in freshSources.keys()) { let n = nameOf(s); if (n != "") { return n; } } return null; }

    private method(int[]) sourcesOf(control: string) {
        if (let known = sources[control]) { return known; }
        let names = controls[control] ?? throw EngineError { message: "aucune commande ne s'appelle « ${control} » : il y a ${list(controls.keys())}. ${CONTROLS_FILE} les garde." };
        let own: int[] = [];
        for (let n in names) { if (let s = sourceOf(n)) { own.push(s); } }
        sources[control] = own;
        return own;
    }
    private static method(string) list(names: string[]) { return names.map(n => "« ${n} »").join(", "); }

    // --- Les touches, la souris ---

    // Cette touche est-elle enfoncée ? Si elle l'a été puis relâchée pendant la même image, elle compte aussi : un Ctrl + D très rapide ne se perd pas.
    method(bool) isDown(key: Key) { let k = codeOf(key); return (keys[k] ?? false) || (fresh[k] ?? false); }

    // Vient-elle de l'être ? Vrai pendant une seule image.
    method(bool) wasPressed(key: Key) { return fresh[codeOf(key)] ?? false; }

    // Comme wasPressed, et encore vrai de temps en temps si la touche reste enfoncée.
    method(bool) wasTyped(key: Key) { return typedKeys[codeOf(key)] ?? false; }

    // Une touche que Gallop ne nomme pas : « / », par exemple.
    method(bool) wasTyped(letter: char) { return typedKeys[int(letter)] ?? false; }

    method(bool) wasReleased(button: MouseButton) { return doneButtons[numberOf(button)] ?? false; }
    method(bool) isMouseDown(button: MouseButton) { return buttons[numberOf(button)] ?? false; }
    method(bool) wasClicked(button: MouseButton) { return freshButtons[numberOf(button)] ?? false; }

    // De combien la souris a bougé depuis le dernier appel : x vers la droite, y vers le bas.
    method(double[2]) look() {
        let moved: double[2] = [lookX, lookY];
        lookX = 0;
        lookY = 0;
        return moved;
    }

    private method(bool) held(spot: int) { return spots[spot] ?? false; }

    // --- Pour Screen ---

    method forget() {
        fresh.clear();
        freshSources.clear();
        freshButtons.clear();
        doneButtons.clear();
        typedKeys.clear();
        wheel = 0;
        across = 0;
        typed = "";
    }
    method release() { keys.clear(); spots.clear(); buttons.clear(); pads.clear(); }
    method setKey(key: int, spot: int, isDown: bool, isRepeat: bool) {
        keys[key] = isDown;
        spots[spot] = isDown;
        if (isDown && !isRepeat) { fresh[key] = true; freshSources[spot] = true; }
        if (isDown) { typedKeys[key] = true; }
    }
    method setButton(button: int, isDown: bool) {
        buttons[button] = isDown;
        if (isDown) { freshButtons[button] = true; freshSources[MOUSE + button] = true; } else { doneButtons[button] = true; }
    }
    // De la manette, ce bouton ; ou cet axe, de -1 à 1.
    method setPad(button: int, isDown: bool) { push(PAD + button, if (isDown) 1 else 0); }
    method setStick(axis: int, value: double) {
        // Un manche au repos n'est jamais tout à fait au milieu.
        let far = max(0, min(1, (abs(value) - SLACK) / (1 - SLACK)));
        push(STICK + 2 * axis, if (value < 0) far else 0);
        push(STICK + 2 * axis + 1, if (value > 0) far else 0);
    }
    private method push(source: int, amount: double) {
        if (amount > 0.5 && (pads[source] ?? 0) <= 0.5) { freshSources[source] = true; }
        if (amount > 0) { pads[source] = amount; } else { pads.remove(source); }
    }
    method releasePad() { pads.clear(); }
    method moveMouse(x: double, y: double) { lookX += x; lookY += y; }

    // --- Pour un jeu qui tourne dans un autre programme ---

    // Ajoute ce que cet autre vient de recevoir, avec la souris à cet endroit. Son mouvement ne sert plus à personne d'autre.
    method absorb(o: Input, x: double, y: double) {
        copy(o.keys, keys);
        copy(o.spots, spots);
        copy(o.buttons, buttons);
        pads.clear();
        for (let s, amount in o.pads) { pads[s] = amount; }
        for (let s in o.freshSources.keys()) { freshSources[s] = true; }
        for (let k in o.fresh.keys()) { fresh[k] = true; }
        for (let k in o.typedKeys.keys()) { typedKeys[k] = true; }
        for (let k in o.freshButtons.keys()) { freshButtons[k] = true; }
        for (let k in o.doneButtons.keys()) { doneButtons[k] = true; }
        if (o.freshButtons.length > 0) { clicks = o.clicks; }
        mouseX = x;
        mouseY = y;
        wheel += o.wheel;
        typed += o.typed;
        if (o.isDown(Key.Control) && o.wasTyped(Key.V)) { pasted = o.clipboard.read(); }        // l'autre programme n'a pas celui de l'ordinateur
        let moved = o.look();
        lookX += moved[0];
        lookY += moved[1];
    }
    private static method copy(from: bool[int], to: bool[int]) { to.clear(); for (let k, isDown in from) { if (isDown) { to[k] = true; } } }

    // Le donne, et oublie ce qui ne sert qu'une fois.
    method(Touches) share() {
        let moved = look();
        let t = Touches { keys: down(keys), spots: down(spots), buttons: down(buttons), fresh: fresh.keys(), freshSources: freshSources.keys(), pads: pads.keys(), amounts: pads.values(),
            typedKeys: typedKeys.keys(), freshButtons: freshButtons.keys(),
            doneButtons: doneButtons.keys(), x: mouseX, y: mouseY, wheel: wheel, lookX: moved[0], lookY: moved[1], typed: typed, pasted: pasted, clicks: clicks };
        forget();
        pasted = null;
        return t;
    }
    private static method(int[]) down(from: bool[int]) { return from.keys().filter(k => from[k]!); }

    // Le reçoit.
    method take(t: Touches) {
        forget();
        fill(keys, t.keys);
        fill(spots, t.spots);
        fill(buttons, t.buttons);
        fill(fresh, t.fresh);
        fill(freshSources, t.freshSources);
        pads.clear();
        for (let i, s in t.pads) { pads[s] = t.amounts[i]; }
        fill(typedKeys, t.typedKeys);
        fill(freshButtons, t.freshButtons);
        fill(doneButtons, t.doneButtons);
        mouseX = t.x;
        mouseY = t.y;
        wheel = t.wheel;
        typed = t.typed;
        if (let s = t.pasted) { clipboard.text = s; }
        clicks = t.clicks;
        lookX += t.lookX;
        lookY += t.lookY;
    }
    private static method fill(to: bool[int], from: int[]) { to.clear(); for (let k in from) { to[k] = true; } }
}

private method(int) numberOf(button: MouseButton) { return match (button) { Left => SDL_BUTTON_LEFT; Middle => SDL_BUTTON_MIDDLE; Right => SDL_BUTTON_RIGHT; }; }

private method(int) codeOf(key: Key) {
    return match (key) {
        A => SDLK_A; B => SDLK_B; C => SDLK_C; D => SDLK_D; E => SDLK_E; F => SDLK_F; G => SDLK_G; H => SDLK_H; I => SDLK_I; J => SDLK_J;
        K => SDLK_K; L => SDLK_L; M => SDLK_M; N => SDLK_N; O => SDLK_O; P => SDLK_P; Q => SDLK_Q; R => SDLK_R; S => SDLK_S; T => SDLK_T;
        U => SDLK_U; V => SDLK_V; W => SDLK_W; X => SDLK_X; Y => SDLK_Y; Z => SDLK_Z;
        Digit0 => SDLK_0; Digit1 => SDLK_1; Digit2 => SDLK_2; Digit3 => SDLK_3; Digit4 => SDLK_4; Digit5 => SDLK_5; Digit6 => SDLK_6;
        Digit7 => SDLK_7; Digit8 => SDLK_8; Digit9 => SDLK_9;
        Space => SDLK_SPACE; Enter => SDLK_RETURN; Escape => SDLK_ESCAPE; Tab => SDLK_TAB; Backspace => SDLK_BACKSPACE; Delete => SDLK_DELETE;
        Right => SDLK_RIGHT; Left => SDLK_LEFT; Down => SDLK_DOWN; Up => SDLK_UP;
        Insert => SDLK_INSERT; Home => SDLK_HOME; PageUp => SDLK_PAGEUP; End => SDLK_END; PageDown => SDLK_PAGEDOWN;
        Control => SDLK_LCTRL; Shift => SDLK_LSHIFT; Alt => SDLK_LALT;
        F1 => SDLK_F1; F2 => SDLK_F2; F3 => SDLK_F3; F4 => SDLK_F4; F5 => SDLK_F5; F6 => SDLK_F6; F7 => SDLK_F7; F8 => SDLK_F8; F9 => SDLK_F9;
        F10 => SDLK_F10; F11 => SDLK_F11; F12 => SDLK_F12;
    };
}

test "les touches se lisent par leur lettre et par leur place" {
    let i = Input { };
    i.setKey(SDLK_Z, SDL_SCANCODE_W, true, false);                     // la touche Z d'un clavier français
    check(i.isDown(Key.Z) && i.wasPressed(Key.Z));
    check(i.ahead() == 1);
    i.forget();
    check(i.isDown(Key.Z) && !i.wasPressed(Key.Z));
    i.setKey(SDLK_Z, SDL_SCANCODE_W, false, false);
    check(!i.isDown(Key.Z) && i.ahead() == 0);
}

test "une touche relâchée pendant la même image compte pour cette image" {
    let i = Input { };
    i.setKey(SDLK_LCTRL, SDL_SCANCODE_LCTRL, true, false);
    i.setKey(SDLK_D, SDL_SCANCODE_D, true, false);
    i.setKey(SDLK_D, SDL_SCANCODE_D, false, false);
    i.setKey(SDLK_LCTRL, SDL_SCANCODE_LCTRL, false, false);
    check(i.isDown(Key.Control) && i.wasPressed(Key.D));
    i.forget();
    check(!i.isDown(Key.Control) && !i.isDown(Key.D));
}

test "le mouvement de la souris ne sert qu'une fois" {
    let i = Input { };
    i.moveMouse(3, -2);
    i.moveMouse(1, 0);
    check(i.look() == [4, -2]);
    check(i.look() == [0, 0]);
}

test "le clavier et la souris se donnent à un autre programme, sans rien perdre en route" {
    let window = Input { };
    let mine = Input { };
    let other = Input { };
    window.setKey(SDLK_Z, SDL_SCANCODE_W, true, false);
    window.setButton(SDL_BUTTON_LEFT, true);
    window.wheel = 1;
    window.typed = "z";
    window.moveMouse(3, 1);
    mine.absorb(window, 10, 20);
    // Le jeu n'a pas encore répondu : une seconde image s'ajoute à la première.
    window.forget();
    window.setKey(SDLK_Z, SDL_SCANCODE_W, false, false);
    window.setButton(SDL_BUTTON_LEFT, false);
    window.wheel = 2;
    window.typed = "é";
    window.moveMouse(1, 1);
    mine.absorb(window, 11, 21);
    other.take(fromJson<Touches>(toJson(mine.share())));
    check(other.wasPressed(Key.Z) && other.ahead() == 1 && other.wheel == 3 && other.typed == "zé" && other.look() == [4, 2]);
    check(other.wasClicked(MouseButton.Left) && other.wasReleased(MouseButton.Left) && !other.isMouseDown(MouseButton.Left) && other.mouseX == 11);
    other.take(mine.share());
    check(!other.isDown(Key.Z) && !other.wasClicked(MouseButton.Left) && other.wheel == 0 && other.typed == "");
}

test "une commande se donne au clavier, à la souris ou à la manette" {
    let i = Input { };
    i.bind("Tirer", ["Mouse Left", "Pad RT", "E"]);
    check(!i.isDown("Tirer") && i.strength("Tirer") == 0);
    i.setButton(SDL_BUTTON_LEFT, true);
    check(i.wasPressed("Tirer") && i.isDown("Tirer") && i.pressed() == "Mouse Left");
    i.forget();
    check(!i.wasPressed("Tirer") && i.isDown("Tirer") && i.pressed() == null);
    i.setButton(SDL_BUTTON_LEFT, false);
    check(!i.isDown("Tirer"));
    i.setStick(SDL_GAMEPAD_AXIS_RIGHT_TRIGGER, 0.4);
    check(!i.isDown("Tirer") && !i.wasPressed("Tirer") && i.strength("Tirer") > 0.2);
    i.setStick(SDL_GAMEPAD_AXIS_RIGHT_TRIGGER, 0.9);
    check(i.isDown("Tirer") && i.wasPressed("Tirer"));
    i.setPad(SDL_GAMEPAD_BUTTON_SOUTH, true);
    check(i.wasPressed(JUMP) && i.isDown(JUMP));
    i.release();
    i.forget();
    check(!i.isDown("Tirer") && !i.isDown(JUMP));
}

test "un manche fait avancer plus ou moins vite, et ne tremble pas au repos" {
    let i = Input { };
    i.setStick(SDL_GAMEPAD_AXIS_LEFTY, 0.1);
    check(i.ahead() == 0);
    i.setStick(SDL_GAMEPAD_AXIS_LEFTY, -0.575);
    check(abs(i.ahead() - 0.5) < 1e-9);
    i.setStick(SDL_GAMEPAD_AXIS_LEFTY, 1);
    check(i.ahead() == -1);
    i.setKey(SDLK_Z, SDL_SCANCODE_W, true, false);
    check(i.ahead() == 0);                              // les deux à la fois : il reste sur place
}

test "la manette passe aussi d'un programme à l'autre" {
    let window = Input { };
    let mine = Input { };
    let other = Input { };
    window.setStick(SDL_GAMEPAD_AXIS_LEFTX, 0.575);
    window.setPad(SDL_GAMEPAD_BUTTON_SOUTH, true);
    mine.absorb(window, 0, 0);
    window.forget();
    window.setPad(SDL_GAMEPAD_BUTTON_SOUTH, false);
    mine.absorb(window, 0, 0);
    other.take(fromJson<Touches>(toJson(mine.share())));
    check(abs(other.side() - 0.5) < 1e-9 && other.wasPressed(JUMP));
    other.take(mine.share());
    check(!other.isDown(JUMP) && other.side() > 0.4);
}

test "ce que l'on tape dans un champ ne donne pas de commande" {
    let i = Input { };
    i.isTyping = true;
    i.setKey(SDLK_Z, SDL_SCANCODE_W, true, false);
    i.setKey(SDLK_SPACE, SDL_SCANCODE_SPACE, true, false);
    check(i.ahead() == 0 && !i.isDown(JUMP) && !i.wasPressed(JUMP) && i.wasPressed(Key.Space));
    i.setPad(SDL_GAMEPAD_BUTTON_SOUTH, true);
    check(i.wasPressed(JUMP));                          // la manette, elle, n'écrit rien
    i.isTyping = false;
    check(i.ahead() == 1);
}

test "ce que l'on colle passe d'un programme à l'autre" {
    let window = Input { };
    let mine = Input { };
    let other = Input { };
    window.clipboard.write("Bob");
    mine.absorb(window, 0, 0);
    other.take(fromJson<Touches>(toJson(mine.share())));
    check(other.clipboard.read() == "");                // tant que l'on ne colle pas, il ne le sait pas
    window.setKey(SDLK_LCTRL, SDL_SCANCODE_LCTRL, true, false);
    window.setKey(SDLK_V, SDL_SCANCODE_V, true, false);
    mine.absorb(window, 0, 0);
    other.take(fromJson<Touches>(toJson(mine.share())));
    check(other.clipboard.read() == "Bob" && other.wasTyped(Key.V) && !other.clipboard.hasNew);
}

test "une commande qui n'existe pas le dit" {
    let i = Input { };
    var message = "";
    try { i.isDown("Suater"); } catch (e: EngineError) { message = e.message; }
    check(message.contains("« Suater »") && message.contains("« Sauter »"));
}
