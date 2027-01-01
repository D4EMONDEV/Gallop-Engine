// Une fenêtre, par SDL : son clavier, sa souris, une manette, les fichiers que l'on y dépose. Ce qui s'y voit vient de render/front.gp.
import core;
import native;
import native.sdl;
import platform.clipboard;
import platform.input;
import platform.system;

// Celui de l'ordinateur, que tous ses programmes partagent.
private class SystemClipboard extends Clipboard {
    override method(string) read() { return SDL_GetClipboardText() ?? ""; }
    override method write(text: string) { SDL_SetClipboardText(text); }
}

class Screen {
    let input: Input = Input { clipboard: SystemClipboard { } };
    var isOpen: bool = true;
    var dropped: string[] = [];             // les fichiers que l'on vient d'y déposer
    private let window: int;                // celle de SDL
    private var isHeld: bool = false;
    private var isFull: bool = false;
    private var isAsking: bool = false;     // il reçoit du texte
    private var pointer: Pointer = Pointer.Arrow;
    private let pointers: int[Pointer] = [];
    private let pads: int[int] = [];        // les manettes branchées
    private let event: SDL_Event = SDL_Event { };

    // `isHidden` dessine sans rien montrer, même sans écran : pour les essais.
    constructor(title: string, width: int, height: int, isHidden: bool) {
        // Sans fenêtre, personne ne répondrait à une demande de fermeture : Ctrl + C arrête alors le programme, comme d'habitude.
        // Windows a toujours un écran, et sait garder une fenêtre cachée.
        if (isHidden && !onWindows()) { SDL_SetHint(SDL_HINT_VIDEO_DRIVER, "offscreen"); SDL_SetHint(SDL_HINT_NO_SIGNAL_HANDLERS, "1"); }
        let hidden = if (isHidden && onWindows()) SDL_WINDOW_HIDDEN else 0;
        try {
            sdlCheck(SDL_Init(SDL_INIT_VIDEO));
            window = sdlCheck(SDL_CreateWindow(title, width, height, hidden | SDL_WINDOW_VULKAN | SDL_WINDOW_RESIZABLE | SDL_WINDOW_HIGH_PIXEL_DENSITY));
        } catch (e: SdlError) { throw EngineError { message: "impossible d'ouvrir une fenêtre : ${e.message}" }; }
        SDL_InitSubSystem(SDL_INIT_GAMEPAD);            // un jeu se passe d'une manette
    }

    destructor() {
        for (let p in pads.values()) { SDL_CloseGamepad(p); }
        SDL_DestroyWindow(window);
        // Ce qu'elle a ouvert, et rien d'autre : SDL_Quit() emporterait aussi les sons, qui s'en vont parfois après elle.
        SDL_QuitSubSystem(SDL_INIT_GAMEPAD);
        SDL_QuitSubSystem(SDL_INIT_VIDEO);
    }

    // Où la carte graphique peut dessiner : une « surface » de Vulkan, que celui qui la demande devra rendre.
    method(int) surface(instance: int) {
        let to = [0];
        if (!SDL_Vulkan_CreateSurface(window, instance, 0, to)) {
            throw EngineError { message: "la carte graphique ne peut pas dessiner dans la fenêtre : ${SDL_GetError() ?? ""}" };
        }
        return to[0];
    }

    method rename(title: string) { SDL_SetWindowTitle(window, title); }
    // Sa taille, comme à l'ouverture, et si le joueur peut en changer.
    method resize(width: int, height: int) { SDL_SetWindowSize(window, width, height); }
    method loosen(isResizable: bool) { SDL_SetWindowResizable(window, isResizable); }

    // L'image de la fenêtre, et de la barre des tâches.
    method badge(icon: Image) {
        let m = Memory { };
        let s = SDL_CreateSurfaceFrom(icon.width, icon.height, SDL_PIXELFORMAT_ARGB8888, m.ints(icon.pixels()), icon.width * 4);
        if (s == 0) { return; }
        SDL_SetWindowIcon(window, s);           // il en garde une copie
        SDL_DestroySurface(s);
    }
    method maximize() { SDL_MaximizeWindow(window); }
    method raise() { SDL_RaiseWindow(window); }

    // Garde la souris dans la fenêtre, sans la montrer : elle ne sert plus qu'à regarder autour de soi.
    method hold(isOn: bool) {
        if (isOn == isHeld) { return; }
        isHeld = isOn;
        SDL_SetWindowRelativeMouseMode(window, isOn);
        input.look();
    }
    method(bool) isHolding() { return isHeld; }

    method fill(isOn: bool) {
        isFull = isOn;
        SDL_SetWindowFullscreen(window, isOn);
    }
    method(bool) isFilling() { return isFull; }

    // Un champ attend-il du texte ? Un clavier à l'écran ne se montre qu'à ce moment-là.
    method ask(isOn: bool) {
        if (isOn == isAsking) { return; }
        isAsking = isOn;
        if (isOn) { SDL_StartTextInput(window); } else { SDL_StopTextInput(window); }
    }

    method point(p: Pointer) {
        if (p == pointer) { return; }
        pointer = p;
        let c = pointers[p] ?? SDL_CreateSystemCursor(match (p) {
            Arrow => SDL_SYSTEM_CURSOR_DEFAULT; Text => SDL_SYSTEM_CURSOR_TEXT; Hand => SDL_SYSTEM_CURSOR_POINTER; Move => SDL_SYSTEM_CURSOR_MOVE;
            Across => SDL_SYSTEM_CURSOR_EW_RESIZE; Down => SDL_SYSTEM_CURSOR_NS_RESIZE;
        });
        if (c == 0) { return; }
        pointers[p] = c;
        SDL_SetCursor(c);
    }

    // Le texte copié, et comment en copier un.
    method(string) copied() { return input.clipboard.read(); }
    method copy(text: string) { input.clipboard.write(text); }

    // Sa largeur et sa hauteur, en vrais pixels.
    method(int[2]) size() {
        let width = [0];
        let height = [0];
        SDL_GetWindowSizeInPixels(window, width, height);
        return [width[0], height[0]];
    }

    // Combien de vrais pixels pour un pixel de l'ordinateur : 2 sur un écran très fin.
    method(double) scale() { return max(double(SDL_GetWindowPixelDensity(window)), 0.5); }

    // Lit ce que l'utilisateur a fait depuis la dernière fois.
    method read() {
        input.forget();
        dropped = [];
        let fine = scale();
        while (SDL_PollEvent(event)) {
            if (event.type is SDL_EVENT_QUIT or SDL_EVENT_WINDOW_CLOSE_REQUESTED) { isOpen = false; }
            else if (event.type == SDL_EVENT_WINDOW_FOCUS_LOST) { input.release(); }
            else if (let k = event.key) { input.setKey(plain(k.key), k.scancode, k.down, k.repeat); }
            else if (let b = event.button) {
                input.mouseX = b.x * fine;
                input.mouseY = b.y * fine;
                input.clicks = b.clicks;
                input.setButton(b.button, b.down);
            } else if (let m = event.motion) {
                if (isHeld) { input.moveMouse(m.xrel, m.yrel); continue; }
                input.mouseX = m.x * fine;
                input.mouseY = m.y * fine;
            } else if (let w = event.wheel) { input.wheel += w.y; input.across += w.x; }
            else if (let a = event.gaxis) { input.setStick(a.axis, a.value / 32767.0); }
            else if (let b = event.gbutton) { input.setPad(b.button, b.down); }
            else if (let g = event.gdevice) {
                if (event.type == SDL_EVENT_GAMEPAD_ADDED) { let p = SDL_OpenGamepad(g.which); if (p != 0) { pads[g.which] = p; } }
                else if (event.type == SDL_EVENT_GAMEPAD_REMOVED) { if (let p = pads[g.which]) { SDL_CloseGamepad(p); pads.remove(g.which); } input.releasePad(); }
            } else if (let t = event.text) { input.typed += t.text ?? ""; }
            else if (event.type == SDL_EVENT_DROP_FILE) { if (let d = event.drop) { dropped.push(slashed(d.data ?? "")); } }
        }
    }

    // Les touches qui existent en double comptent comme une seule.
    private method(int) plain(key: int) {
        return match (key) { SDLK_RCTRL => SDLK_LCTRL; SDLK_RSHIFT => SDLK_LSHIFT; SDLK_RALT => SDLK_LALT; SDLK_KP_ENTER => SDLK_RETURN; else => key; };
    }
}
