// La fenêtre du jeu, le clavier et la souris, par SDL3. La carte graphique y dessine directement : voir gpu.gp.

exception EngineError { message: string; }

extern "libSDL3.so.0" {
    class SDL_Window;
    private method(bool) SDL_Init(flags: int);
    private method SDL_Quit();
    private method(bool) SDL_SetHint(name: string, value: string);
    private method(string) SDL_GetError();
    private method(SDL_Window?) SDL_CreateWindow(title: string, width: int, height: int, flags: int);
    private method SDL_DestroyWindow(w: SDL_Window);
    private method(bool) SDL_SetWindowTitle(w: SDL_Window, title: string);
    private method(bool) SDL_SetWindowFullscreen(w: SDL_Window, isOn: bool);
    private method(bool) SDL_GetWindowSizeInPixels(w: SDL_Window, width: int32[], height: int32[]);
    private method(bool) SDL_SetWindowRelativeMouseMode(w: SDL_Window, isOn: bool);
    private method(bool) SDL_PollEvent(to: uint8[]);
    private method(int64) SDL_Vulkan_GetInstanceExtensions(count: uint32[]);
    private method(bool) SDL_Vulkan_CreateSurface(w: SDL_Window, instance: int, none: int, to: int64[]);
}

private let VIDEO = 0x20;                   // SDL_init.h
private let RESIZABLE = 0x20;               // SDL_video.h
private let FINE_PIXELS = 0x2000;
private let FOR_VULKAN = 0x10000000;

private let QUIT = 0x100;                   // les sortes d'événements, dans SDL_events.h
private let FOCUS_LOST = 0x20F;
private let CLOSE = 0x210;
private let KEY_DOWN = 0x300;
private let KEY_UP = 0x301;
private let MOUSE_MOVE = 0x400;
private let MOUSE_DOWN = 0x401;
private let MOUSE_UP = 0x402;

// Une touche, par sa place sur le clavier et non par sa lettre : Spot.Forward est W sur un clavier américain, et Z sur un clavier français.
enum Spot { Forward, Back, Left, Right }

class Input {
    private let keys: bool[int] = [];       // les touches enfoncées, par leur lettre
    private let spots: bool[int] = [];      // les mêmes, par leur place
    private let fresh: bool[int] = [];      // celles qui viennent de l'être
    private let buttons: bool[int] = [];
    private let freshButtons: bool[int] = [];
    private var lookX: double = 0;
    private var lookY: double = 0;

    // Cette touche est-elle enfoncée ?
    method(bool) isDown(key: Key) { return keys[codeOf(key)] ?? false; }

    // Vient-elle de l'être ? Vrai pendant une seule image.
    method(bool) wasPressed(key: Key) { return fresh[codeOf(key)] ?? false; }

    method(bool) isMouseDown(button: MouseButton) { return buttons[numberOf(button)] ?? false; }
    method(bool) wasClicked(button: MouseButton) { return freshButtons[numberOf(button)] ?? false; }

    method(bool) isDown(spot: Spot) {
        return match (spot) {
            Forward => held(26) || held(82);        // les numéros de SDL_scancode.h : W et la flèche du haut
            Back => held(22) || held(81);
            Left => held(4) || held(80);
            Right => held(7) || held(79);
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

    method forget() { fresh.clear(); freshButtons.clear(); }
    method release() { keys.clear(); spots.clear(); buttons.clear(); }
    method setKey(key: int, spot: int, isDown: bool, isRepeat: bool) {
        keys[key] = isDown;
        spots[spot] = isDown;
        if (isDown && !isRepeat) { fresh[key] = true; }
    }
    method setButton(button: int, isDown: bool) {
        buttons[button] = isDown;
        if (isDown) { freshButtons[button] = true; }
    }
    method moveMouse(x: double, y: double) { lookX += x; lookY += y; }
}

private method(int) numberOf(button: MouseButton) { return match (button) { Left => 1; Middle => 2; Right => 3; }; }

// Le numéro de SDL_keycode.h.
private method(int) codeOf(key: Key) {
    return match (key) {
        A => 97; B => 98; C => 99; D => 100; E => 101; F => 102; G => 103; H => 104; I => 105; J => 106; K => 107; L => 108; M => 109;
        N => 110; O => 111; P => 112; Q => 113; R => 114; S => 115; T => 116; U => 117; V => 118; W => 119; X => 120; Y => 121; Z => 122;
        Digit0 => 48; Digit1 => 49; Digit2 => 50; Digit3 => 51; Digit4 => 52; Digit5 => 53; Digit6 => 54; Digit7 => 55; Digit8 => 56; Digit9 => 57;
        Space => 32; Enter => 13; Escape => 27; Tab => 9; Backspace => 8; Delete => 127;
        Right => 0x4000004F; Left => 0x40000050; Down => 0x40000051; Up => 0x40000052;
        Insert => 0x40000049; Home => 0x4000004A; PageUp => 0x4000004B; End => 0x4000004D; PageDown => 0x4000004E;
        Control => 0x400000E0; Shift => 0x400000E1; Alt => 0x400000E2;
        F1 => 0x4000003A; F2 => 0x4000003B; F3 => 0x4000003C; F4 => 0x4000003D; F5 => 0x4000003E; F6 => 0x4000003F;
        F7 => 0x40000040; F8 => 0x40000041; F9 => 0x40000042; F10 => 0x40000043; F11 => 0x40000044; F12 => 0x40000045;
    };
}

class Screen {
    let input: Input = Input { };
    var isOpen: bool = true;
    private let handle: SDL_Window;
    private var isHeld: bool = false;
    private var isFull: bool = false;
    private let event: int[] = [0; 128];

    // `isHidden` dessine sans rien montrer, même sans écran : pour les essais.
    constructor(title: string, width: int, height: int, isHidden: bool) {
        if (isHidden) { SDL_SetHint("SDL_VIDEO_DRIVER", "offscreen"); }
        if (!SDL_Init(VIDEO)) { throw EngineError { message: "impossible d'ouvrir une fenêtre : ${SDL_GetError()}" }; }
        handle = SDL_CreateWindow(title, width, height, FOR_VULKAN | RESIZABLE | FINE_PIXELS)
            ?? throw EngineError { message: "impossible d'ouvrir une fenêtre : ${SDL_GetError()}" };
    }

    destructor() {
        SDL_DestroyWindow(handle);
        SDL_Quit();
    }

    method rename(title: string) { SDL_SetWindowTitle(handle, title); }

    // Garde la souris dans la fenêtre, sans la montrer : elle ne sert plus qu'à regarder autour de soi.
    method hold(isOn: bool) {
        isHeld = isOn;
        SDL_SetWindowRelativeMouseMode(handle, isOn);
    }
    method(bool) isHolding() { return isHeld; }

    method fill(isOn: bool) {
        isFull = isOn;
        SDL_SetWindowFullscreen(handle, isOn);
    }
    method(bool) isFilling() { return isFull; }

    // Sa largeur et sa hauteur, en vrais pixels.
    method(int[2]) size() {
        let width = [0];
        let height = [0];
        SDL_GetWindowSizeInPixels(handle, width, height);
        return [width[0], height[0]];
    }

    // Lit ce que l'utilisateur a fait depuis la dernière fois.
    method read() {
        input.forget();
        while (SDL_PollEvent(event)) {
            match (event.littleIntAt(0, 4)) {
                QUIT, CLOSE => { isOpen = false; }
                FOCUS_LOST => input.release();
                KEY_DOWN, KEY_UP => input.setKey(plain(event.littleIntAt(28, 4)), event.littleIntAt(24, 4), event[36] != 0, event[37] != 0);
                MOUSE_DOWN, MOUSE_UP => input.setButton(event[24], event[25] != 0);
                MOUSE_MOVE => { if (isHeld) { input.moveMouse(event.littleDoubleAt(36, 4), event.littleDoubleAt(40, 4)); } }
                else => { }
            }
        }
    }

    // Les touches qui existent en double comptent comme une seule.
    private method(int) plain(key: int) {
        return match (key) { 0x400000E4 => 0x400000E0; 0x400000E5 => 0x400000E1; 0x400000E6 => 0x400000E2; 0x40000058 => 13; else => key; };
    }

    // --- Pour la carte graphique ---

    // Où sont les noms de ce que Vulkan doit savoir faire pour dessiner dans cette fenêtre, et combien il y en a.
    method(int[2]) needs() {
        let count = [0];
        let names = SDL_Vulkan_GetInstanceExtensions(count);
        return [names, count[0]];
    }

    method(int) surface(instance: int) {
        let to = [0];
        if (!SDL_Vulkan_CreateSurface(handle, instance, 0, to)) { throw EngineError { message: "la carte graphique ne peut pas dessiner dans la fenêtre : ${SDL_GetError()}" }; }
        return to[0];
    }
}

test "les touches se lisent par leur lettre et par leur place" {
    let i = Input { };
    i.setKey(122, 26, true, false);                     // la touche Z d'un clavier français
    check(i.isDown(Key.Z) && i.wasPressed(Key.Z));
    check(i.ahead() == 1);
    i.forget();
    check(i.isDown(Key.Z) && !i.wasPressed(Key.Z));
    i.setKey(122, 26, false, false);
    check(!i.isDown(Key.Z) && i.ahead() == 0);
}

test "le mouvement de la souris ne sert qu'une fois" {
    let i = Input { };
    i.moveMouse(3, -2);
    i.moveMouse(1, 0);
    check(i.look() == [4, -2]);
    check(i.look() == [0, 0]);
}
