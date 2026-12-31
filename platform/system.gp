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

// Une police dont toutes les lettres ont la même largeur ; null s'il n'y en a pas.
method(string?) typewriterFont() {
    let names = if (onWindows()) ["consola.ttf", "cour.ttf", "lucon.ttf"]
        else ["dejavu/DejaVuSansMono.ttf", "liberation/LiberationMono-Regular.ttf", "ubuntu/UbuntuMono-R.ttf", "noto/NotoSansMono-Regular.ttf"];
    let folder = if (onWindows()) slashed(getEnv("WINDIR") ?? "C:/Windows") + "/Fonts/" else "/usr/share/fonts/truetype/";
    return names.map(n => folder + n).find(f => fileExists(f));
}

// Ouvre une source à cette ligne dans VS Code s'il est là, sinon avec le programme habituel.
method openAt(path: string, line: int) {
    if ((runProgram(if (onWindows()) "code.cmd" else "code", ["-g", "${path}:${line}"]) ?? 1) != 0) { open(path); }
}

// --- L'éditeur d'un jeu, construit dans son dossier .engine ---

private method(string) editorOf(folder: string) { return folder + "/.engine/edit" + (if (onWindows()) ".exe" else ""); }
method(bool) hasEditor(folder: string) { return fileExists(editorOf(folder)); }

// Le construit, à partir de edit.gp. Ce qu'en dit Gallop va dans .engine/build.txt.
method(int) buildEditor(folder: string) {
    let made = if (onWindows()) ".engine/new.exe" else ".engine/new";
    let code = shell(folder, "build", "NO_COLOR=1 gallop build edit.gp -o ${made} > .engine/build.txt 2>&1", "set NO_COLOR=1\ngallop build edit.gp -o ${made} > .engine\\build.txt 2>&1");
    if (code != 0) { return code; }
    // Celui d'avant tourne peut-être encore. Windows refuse alors de l'effacer, mais pas de le renommer.
    let old = folder + "/.engine/old";
    deleteFile(old);
    if (hasEditor(folder)) { moveFile(editorOf(folder), old); }
    return if (moveFile("${folder}/${made}", editorOf(folder))) 0 else 1;
}

// Le lance, et attend sa fin. Ce qu'il dit d'une faute va dans .engine/fault.txt.
method(int) runEditor(folder: string) {
    return shell(folder, "run", ".engine/edit \"$PWD\" 2> .engine/fault.txt", ".engine\\edit.exe \"%CD%\" 2> .engine\\fault.txt");
}

// Des lignes du terminal, lancées dans ce dossier. Windows les veut dans un fichier.
private method(int) shell(folder: string, name: string, linux: string, windows: string) {
    if (!onWindows()) { return runProgram("sh", ["-c", "cd \"$1\" && " + linux, "sh", folder]) ?? 1; }
    let file = "${folder}/.engine/${name}.cmd";
    writeFile(file, "@echo off\ncd /d \"%~dp0..\"\n${windows}\nexit /b %ERRORLEVEL%\n".replace("\n", "\r\n"));
    return runProgram(file, []) ?? 1;
}
