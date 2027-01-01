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

// Dit pourquoi ce jeu ne peut pas commencer : le joueur n'a pas de terminal où le lire.
method complain(title: string, text: string) { SDL_ShowSimpleMessageBox(SDL_MESSAGEBOX_ERROR, title, text, 0); }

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
