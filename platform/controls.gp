// Les commandes d'un jeu : « Sauter », et ce qui la déclenche au clavier, à la souris ou à la manette. Le jeu demande « Sauter », et c'est le joueur qui choisit.
//
// Le fichier commandes.blocks du jeu les garde :
//
//     { "Sauter": ["Space", "Pad A"], "Tirer": ["Mouse Left", "Pad RT"] }
//
// Une touche y est nommée par sa place, comme sur un clavier américain : « W » est la touche du haut à gauche, où un clavier français écrit Z. Un jeu se joue
// ainsi avec les mêmes doigts partout. L'éditeur, lui, montre la lettre écrite sur la touche.
import blocks;
import core;
import native.sdl;

let CONTROLS_FILE = "commandes.blocks";

// Une touche, un bouton ou un manche poussé d'un côté, en un seul nombre.
let MOUSE = 1000;                           // 1000 et le bouton de la souris,
let PAD = 2000;                             // 2000 et le bouton de la manette,
let STICK = 3000;                           // 3000 et deux par axe : poussé vers moins, puis vers plus

private let BUTTONS = ["A", "B", "X", "Y", "Back", "Guide", "Start", "L3", "R3", "LB", "RB", "Up", "Down", "Left", "Right"];
private let BUTTON_LABELS = ["A", "B", "X", "Y", "Retour", "Guide", "Start", "L3", "R3", "LB", "RB", "croix haut", "croix bas", "croix gauche", "croix droite"];
private let STICKS = ["Stick Left", "Stick Right", "Stick Up", "Stick Down", "Look Left", "Look Right", "Look Up", "Look Down", "", "LT", "", "RT"];
private let STICK_LABELS = ["manche ←", "manche →", "manche ↑", "manche ↓", "manche droit ←", "manche droit →", "manche droit ↑", "manche droit ↓", "", "LT", "", "RT"];
private let MICE = ["", "Mouse Left", "Mouse Middle", "Mouse Right", "Mouse 4", "Mouse 5"];
private let MOUSE_LABELS = ["", "clic gauche", "clic du milieu", "clic droit", "bouton 4", "bouton 5"];

// Celles qu'un jeu a toujours, et dont se servent CharacterController et VehicleController.
let AHEAD = "Avancer";
let BACK = "Reculer";
let LEFT = "Gauche";
let RIGHT = "Droite";
let JUMP = "Sauter";
let RUN = "Courir";
let LOOK_LEFT = "Regarder à gauche";
let LOOK_RIGHT = "Regarder à droite";
let LOOK_UP = "Regarder en haut";
let LOOK_DOWN = "Regarder en bas";

method(string[][string]) usualControls() {
    let all: string[][string] = [];
    all[AHEAD] = ["W", "Up", "Pad Stick Up", "Pad Up"];
    all[BACK] = ["S", "Down", "Pad Stick Down", "Pad Down"];
    all[LEFT] = ["A", "Left", "Pad Stick Left", "Pad Left"];
    all[RIGHT] = ["D", "Right", "Pad Stick Right", "Pad Right"];
    all[JUMP] = ["Space", "Pad A"];
    all[RUN] = ["Left Shift", "Right Shift", "Pad L3"];
    all[LOOK_LEFT] = ["Pad Look Left"];
    all[LOOK_RIGHT] = ["Pad Look Right"];
    all[LOOK_UP] = ["Pad Look Up"];
    all[LOOK_DOWN] = ["Pad Look Down"];
    // Pour une voiture : vehicle.gp.
    all["Accélérer"] = ["W", "Up", "Pad RT"];
    all["Freiner"] = ["S", "Down", "Pad LT"];
    all["Frein à main"] = ["Space", "Pad B"];
    // Pour les menus : widgets.gp. On y choisit un bouton avec les commandes qui font avancer et tourner.
    all["Pause"] = ["Escape", "P", "Pad Start"];
    all["Valider"] = ["Return", "Space", "Pad A"];
    all["Retour"] = ["Escape", "Backspace", "Pad B"];
    return all;
}

// Le nombre de cette touche ; null si ce nom ne veut rien dire.
method(int?) sourceOf(name: string) {
    if (name == "") { return null; }
    if (let i = MICE.indexOf(name)) { return MOUSE + i; }
    if (name.startsWith("Pad ")) {
        let own = name.substring(4);
        if (let i = BUTTONS.indexOf(own)) { return PAD + i; }
        return STICK + (STICKS.indexOf(own) ?? return null);
    }
    let code = SDL_GetScancodeFromName(name);
    return if (code == 0) null else code;
}

// Son nom dans le fichier.
method(string) nameOf(source: int) {
    if (source >= STICK) { return "Pad " + STICKS[source - STICK]; }
    if (source >= PAD) { return "Pad " + BUTTONS[source - PAD]; }
    if (source >= MOUSE) { return MICE[source - MOUSE]; }
    return SDL_GetScancodeName(source) ?? "";
}

// Et celui que lit le joueur, avec la lettre de son propre clavier : « Z », « Espace », « manette A ».
method(string) labelOf(name: string) {
    let source = sourceOf(name) ?? return name;
    if (source >= STICK) { return "manette " + STICK_LABELS[source - STICK]; }
    if (source >= PAD) { return "manette " + BUTTON_LABELS[source - PAD]; }
    if (source >= MOUSE) { return MOUSE_LABELS[source - MOUSE]; }
    let key = SDL_GetKeyFromScancode(source, 0, false);
    return match (name) {
        "Space" => "Espace"; "Return" => "Entrée"; "Escape" => "Échap"; "Tab" => "Tab"; "Backspace" => "Retour arrière"; "Delete" => "Suppr";
        "Up" => "↑"; "Down" => "↓"; "Left" => "←"; "Right" => "→"; "Left Shift" => "Maj gauche"; "Right Shift" => "Maj droite";
        "Left Ctrl" => "Ctrl gauche"; "Right Ctrl" => "Ctrl droite"; "Left Alt" => "Alt"; "Right Alt" => "Alt Gr"; "CapsLock" => "Verr. maj";
        "PageUp" => "Page haut"; "PageDown" => "Page bas"; "Home" => "Début"; "End" => "Fin"; "Insert" => "Inser";
        else => { let own = SDL_GetKeyName(key) ?? ""; give if (own == "") name else own; }
    };
}

// Celles de ce fichier, avec celles que tout jeu a et qu'il ne dit pas. Sans fichier, ces dernières seulement.
method(string[][string]) readControls(path: string) {
    let all = usualControls();
    let text = readFile(path) ?? return all;
    try { for (let name, sources in fromBlocks<string[][string]>(text)) { all[name] = sources; } }
    catch (e: BlocksError) { throw EngineError { message: "« ${path} » ne se lit pas : ${e.message}" }; }
    for (let name, sources in all) {
        for (let s in sources) { if (sourceOf(s) == null) { throw EngineError { message: "« ${path} » : la commande « ${name} » attend « ${s} », et aucune touche ne s'appelle ainsi" }; } }
    }
    return all;
}
method saveControls(path: string, all: string[][string]) {
    if (!writeFile(path, toBlocks(all))) { throw EngineError { message: "impossible d'écrire « ${path} »" }; }
}

test "chaque touche a un nom dans le fichier, et le retrouve" {
    for (let sources in usualControls().values()) { for (let s in sources) { check(nameOf(sourceOf(s)!) == s); } }
    for (let s in ["Mouse Left", "Pad RT", "Pad LB", "E", "F5"]) { check(nameOf(sourceOf(s)!) == s); }
    check(sourceOf("Pad Z") == null && sourceOf("Espace") == null && sourceOf("") == null);
    check(labelOf("Space") == "Espace" && labelOf("Pad A") == "manette A" && labelOf("Mouse Right") == "clic droit");
}

test "un jeu ajoute ses commandes à celles que tous ont" {
    let folder = createTempFolder()!;
    let path = folder + "/" + CONTROLS_FILE;
    check(readControls(path) == usualControls());
    writeFile(path, "Tirer = [\"Mouse Left\"]\nSauter = [\"J\"]");
    let all = readControls(path);
    check(all["Tirer"] == ["Mouse Left"] && all[JUMP] == ["J"] && all[RUN] == usualControls()[RUN]);
    saveControls(path, all);
    check(readControls(path) == all);
    writeFile(path, "Tirer = [\"Souris\"]");
    var message = "";
    try { readControls(path); } catch (e: EngineError) { message = e.message; }
    check(message.contains("Tirer") && message.contains("« Souris »"));
}
