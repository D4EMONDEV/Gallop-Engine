// Un jeu livré : son programme, et à côté un dossier data, qui contient ses scènes, ses images et ses sons. Le programme s'y place en partant : tous les
// chemins du jeu y sont alors les mêmes que dans son projet, d'où qu'on le lance.
import native.sdl;
import platform.shared;
import platform.system;

let DATA = "data/";

// Ces deux fonctions n'existent chacune que sous un système.
extern findSystem {
    private method(int32) chdir(path: string);
    private method(int32) SetCurrentDirectoryW(path: uint16[]);
}

// Le dossier de ce programme, avec un / à la fin.
method(string) programFolder() { return slashed(SDL_GetBasePath() ?? "./"); }

// Se place dans ce dossier : un chemin qui ne dit pas d'où il part y mène.
method(bool) enter(folder: string) { return if (onWindows()) SetCurrentDirectoryW(utf16(folder) + [0]) != 0 else chdir(folder) == 0; }

// Où vont les parties du joueur : dans son propre dossier, et non à côté du jeu, qu'une nouvelle version remplace. Il finit par un /.
method(string) savesFolder(game: string) {
    let own = if (onWindows()) getEnv("APPDATA") else getEnv("XDG_DATA_HOME");
    return slashed(own ?? homeFolder() + "/.local/share") + "/Gallop Engine/" + fileNameOf(game) + "/";
}

// Le nom de ce jeu, tel que tous les systèmes l'acceptent pour un fichier.
method(string) fileNameOf(name: string) {
    var out = "";
    for (let c in name) { out += if ("/\\:*?\"<>|".contains(c) || int(c) < 32) " " else "${c}"; }
    out = out.split(" ").filter(w => w != "").join(" ");
    while (out.endsWith(".")) { out = out.substring(0, out.length - 1).trim(); }
    while (out.startsWith(".")) { out = out.substring(1, out.length).trim(); }
    return if (out == "") "Jeu" else if (isTaken(out)) out + "_" else out;
}

// Dit pourquoi ce jeu ne peut pas commencer : le joueur n'a pas de terminal où le lire.
method complain(title: string, text: string) { SDL_ShowSimpleMessageBox(SDL_MESSAGEBOX_ERROR, title, text, 0); }

test "le nom d'un jeu devient un nom de fichier, et ses parties ne sortent pas de leur dossier" {
    check(fileNameOf("Conduite") == "Conduite" && fileNameOf("Course : l'été !") == "Course l'été !" && fileNameOf("a/b\\c") == "a b c");
    check(fileNameOf("...") == "Jeu" && fileNameOf("") == "Jeu" && fileNameOf("v1.") == "v1" && fileNameOf("Aux") == "Aux_");
    check(savesFolder("../../x").endsWith("/Gallop Engine/x/") && isWholePath(savesFolder("Conduite")));
}

test "se placer dans un dossier, même avec des accents" {
    let folder = createTempFolder()! + "/jeu d'été ☀ 🎮";
    createFolder(folder);
    writeFile(folder + "/a.txt", "ici");
    let before = fullPath(".")!;
    check(enter(folder) && readFile("a.txt") == "ici");
    check(enter(before) && readFile("a.txt") == null);
    check(!enter(folder + "/absent"));
    check(programFolder().endsWith("/") && folderExists(programFolder()));
}
