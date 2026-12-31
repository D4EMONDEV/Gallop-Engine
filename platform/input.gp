// Le clavier et la souris, tels que les voit une image du jeu.
import native.sdl;

// Une touche, par sa place sur le clavier et non par sa lettre : Spot.Forward est W sur un clavier américain, et Z sur un clavier français.
enum Spot { Forward, Back, Left, Right }

// Ce que montre la souris.
enum Pointer { Arrow, Text, Hand, Move, Across, Down }

// Tout ce qu'un Input sait à un moment, pour le donner à un autre programme.
struct Touches {
    keys: int[] = [];
    spots: int[] = [];
    buttons: int[] = [];
    fresh: int[] = [];
    typedKeys: int[] = [];
    freshButtons: int[] = [];
    doneButtons: int[] = [];
    x: double = 0;
    y: double = 0;
    wheel: double = 0;
    lookX: double = 0;
    lookY: double = 0;
    typed: string = "";
    clicks: int = 0;
}

class Input {
    private let keys: bool[int] = [];       // les touches enfoncées, par leur lettre
    private let spots: bool[int] = [];      // les mêmes, par leur place
    private let fresh: bool[int] = [];      // celles qui viennent de l'être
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
    private var lookX: double = 0;
    private var lookY: double = 0;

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

    method(bool) isDown(spot: Spot) {
        return match (spot) {
            Forward => held(SDL_SCANCODE_W) || held(SDL_SCANCODE_UP);
            Back => held(SDL_SCANCODE_S) || held(SDL_SCANCODE_DOWN);
            Left => held(SDL_SCANCODE_A) || held(SDL_SCANCODE_LEFT);
            Right => held(SDL_SCANCODE_D) || held(SDL_SCANCODE_RIGHT);
        };
    }

    // 1 pour avancer, -1 pour reculer, 0 sinon. De même vers la droite.
    method(int) ahead() { return (if (isDown(Spot.Forward)) 1 else 0) - (if (isDown(Spot.Back)) 1 else 0); }
    method(int) side() { return (if (isDown(Spot.Right)) 1 else 0) - (if (isDown(Spot.Left)) 1 else 0); }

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
        freshButtons.clear();
        doneButtons.clear();
        typedKeys.clear();
        wheel = 0;
        across = 0;
        typed = "";
    }
    method release() { keys.clear(); spots.clear(); buttons.clear(); }
    method setKey(key: int, spot: int, isDown: bool, isRepeat: bool) {
        keys[key] = isDown;
        spots[spot] = isDown;
        if (isDown && !isRepeat) { fresh[key] = true; }
        if (isDown) { typedKeys[key] = true; }
    }
    method setButton(button: int, isDown: bool) {
        buttons[button] = isDown;
        if (isDown) { freshButtons[button] = true; } else { doneButtons[button] = true; }
    }
    method moveMouse(x: double, y: double) { lookX += x; lookY += y; }

    // --- Pour un jeu qui tourne dans un autre programme ---

    // Ajoute ce que cet autre vient de recevoir, avec la souris à cet endroit. Son mouvement ne sert plus à personne d'autre.
    method absorb(o: Input, x: double, y: double) {
        copy(o.keys, keys);
        copy(o.spots, spots);
        copy(o.buttons, buttons);
        for (let k in o.fresh.keys()) { fresh[k] = true; }
        for (let k in o.typedKeys.keys()) { typedKeys[k] = true; }
        for (let k in o.freshButtons.keys()) { freshButtons[k] = true; }
        for (let k in o.doneButtons.keys()) { doneButtons[k] = true; }
        if (o.freshButtons.length > 0) { clicks = o.clicks; }
        mouseX = x;
        mouseY = y;
        wheel += o.wheel;
        typed += o.typed;
        let moved = o.look();
        lookX += moved[0];
        lookY += moved[1];
    }
    private static method copy(from: bool[int], to: bool[int]) { to.clear(); for (let k, isDown in from) { if (isDown) { to[k] = true; } } }

    // Le donne, et oublie ce qui ne sert qu'une fois.
    method(Touches) share() {
        let moved = look();
        let t = Touches { keys: down(keys), spots: down(spots), buttons: down(buttons), fresh: fresh.keys(), typedKeys: typedKeys.keys(), freshButtons: freshButtons.keys(),
            doneButtons: doneButtons.keys(), x: mouseX, y: mouseY, wheel: wheel, lookX: moved[0], lookY: moved[1], typed: typed, clicks: clicks };
        forget();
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
        fill(typedKeys, t.typedKeys);
        fill(freshButtons, t.freshButtons);
        fill(doneButtons, t.doneButtons);
        mouseX = t.x;
        mouseY = t.y;
        wheel = t.wheel;
        typed = t.typed;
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
    check(other.wasPressed(Key.Z) && other.ahead() == 0 && other.wheel == 3 && other.typed == "zé" && other.look() == [4, 2]);
    check(other.wasClicked(MouseButton.Left) && other.wasReleased(MouseButton.Left) && !other.isMouseDown(MouseButton.Left) && other.mouseX == 11);
    other.take(mine.share());
    check(!other.isDown(Key.Z) && !other.wasClicked(MouseButton.Left) && other.wheel == 0 && other.typed == "");
}
