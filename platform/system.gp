// Ce qui change d'un système à l'autre : les dossiers, les polices, et la façon de lancer un programme. Le reste du moteur n'en sait rien.

method(bool) onWindows() { return getEnv("OS") == "Windows_NT"; }

method(string) homeFolder() { return getEnv("HOME") ?? "."; }
method(string) settingsFolder() {
    let own = if (onWindows()) getEnv("APPDATA") else getEnv("XDG_CONFIG_HOME");
    return slashed(own ?? homeFolder() + "/.config") + "/gallop-engine";
}

// « C:\jeux\salle » s'écrit « C:/jeux/salle » partout dans le moteur : Windows accepte les deux.
method(string) slashed(path: string) { return if (onWindows()) path.replace("\\", "/") else path; }
// Un chemin complet, et non à partir du dossier du jeu.
method(bool) isWholePath(path: string) { return path.startsWith("/") || onWindows() && path.length > 1 && path[1] == ':'; }

// Ouvre une source à cette ligne hors du moteur, dans VS Code s'il est là, sinon avec le programme habituel.
method openAt(path: string, line: int) {
    if ((runProgram(if (onWindows()) "code.cmd" else "code", ["-g", "${path}:${line}"]) ?? 1) != 0) { open(path); }
}

// Windows garde ces noms pour ses appareils, quoi que l'on écrive après un point.
method(bool) isTaken(name: string) {
    let n = name.split(".")[0].trim().toUpper();
    return n is "CON" or "PRN" or "AUX" or "NUL" || n.length == 4 && (n.startsWith("COM") || n.startsWith("LPT")) && n[3] >= '0' && n[3] <= '9';
}

// Ce texte comme Windows l'écrit : des nombres de 16 bits, deux pour une lettre rare.
method(int[]) utf16(text: string) {
    let all: int[] = [];
    for (let c in text) {
        let n = int(c);
        if (n < 0x10000) { all.push(n); } else { all.push(0xD800 + (n - 0x10000 >> 10)); all.push(0xDC00 + (n - 0x10000 & 0x3FF)); }
    }
    return all;
}

// --- Un jeu, construit dans son dossier .engine ---

let PARTS_FILE = ".engine/parts.blocks";   // ce que contient un composant neuf de chaque classe du jeu

method(string) gameOf(folder: string) { return folder + "/.engine/game" + (if (onWindows()) ".exe" else ""); }

// Le construit, à partir de main.gp, et lui demande ses composants : ils vont dans .engine/parts.blocks. Ce qu'en dit Gallop va dans .engine/build.txt.
method(int) buildGame(folder: string) {
    let made = if (onWindows()) ".engine/new.exe" else ".engine/new";
    let code = shell(folder, "build", "export NO_COLOR=1\ngallop build main.gp -o ${made} > .engine/build.txt 2>&1 && ${made} --parts > .engine/parts.new 2>> .engine/build.txt",
        "set NO_COLOR=1\ncall gallop build main.gp -o ${made} > .engine\\build.txt 2>&1 || exit /b 1\n.engine\\new.exe --parts > .engine\\parts.new 2>> .engine\\build.txt");
    if (code != 0) { return code; }
    // Celui d'avant tourne peut-être encore. Windows refuse alors de l'effacer, mais pas de le renommer.
    for (let i in 1..9) { deleteFile("${folder}/.engine/old${i}"); }
    let old = (1..9).toArray().map(i => "${folder}/.engine/old${i}").find(f => !fileExists(f)) ?? return 1;
    if (fileExists(gameOf(folder))) { moveFile(gameOf(folder), old); }
    if (!moveFile("${folder}/${made}", gameOf(folder))) { return 1; }
    deleteFile(folder + "/" + PARTS_FILE);
    return if (moveFile(folder + "/.engine/parts.new", folder + "/" + PARTS_FILE)) 0 else 1;
}

// Lance ce programme d'un jeu livré juste le temps d'en garder une image, et rend ce qu'il a dit ; null s'il s'est arrêté sur une faute. Ce qu'il dit
// alors, et l'image, sont dans .engine : said.txt et photo.png.
method(string?) tryGame(folder: string, program: string) {
    let said = folder + "/.engine/said.txt";
    let photo = folder + "/.engine/photo.png";
    deleteFile(photo);
    writeFile(said, "");
    let code = shell(folder, "try", "${plain(program)} --photo ${plain(photo)} > .engine/said.txt 2>&1",
        "\"${program}\" --photo \"${photo}\"".replace("/", "\\").replace("%", "%%") + " > .engine\\said.txt 2>&1");     // un seul % y annonce une variable
    return if (code == 0 && fileExists(photo)) readFile(said) ?? "" else null;
}

// Ce texte tel quel dans une ligne de Linux, quoi qu'il contienne : un nom de jeu ne doit rien y lancer.
private method(string) plain(text: string) { return "'" + text.replace("'", "'\\''") + "'"; }

test "un nom ne lance rien dans un terminal de Linux" { check(plain("l'été $(rm a) `b`") == "'l'\\''été $(rm a) `b`'"); }

// Des lignes du terminal, lancées dans ce dossier. Windows les veut dans un fichier.
private method(int) shell(folder: string, name: string, linux: string, windows: string) {
    if (!onWindows()) { return runProgram("sh", ["-c", "cd \"$1\" || exit 1\n" + linux, "sh", folder]) ?? 1; }
    let file = "${folder}/.engine/${name}.cmd";
    writeFile(file, "@echo off\nchcp 65001 >nul\ncd /d \"%~dp0..\"\n${windows}\nexit /b %ERRORLEVEL%\n".replace("\n", "\r\n"));
    return runProgram(file, []) ?? 1;
}
