// Livrer un jeu : un dossier prêt à donner, avec son programme et tout ce dont il se sert. Celui qui le reçoit n'a rien à installer.
//
//     export/Conduite/Conduite.exe        son icône et son nom sont ceux des réglages du projet
//     export/Conduite/SDL3.dll            sous Windows
//     export/Conduite/data/               les scènes et les modèles, en binaire, et les autres fichiers tels quels
import asset.packed;
import blocks;
import core;
import editor.guide;
import editor.project;
import editor.stamp;
import platform.shipped;
import platform.system;
import settings;
import zip;

struct Export {
    folder: string;                         // où il est
    program: string;
    archive: string = "";                   // le .zip, si l'on en voulait un
    files: int = 0;                         // combien, et leur taille en octets
    size: int = 0;
    said: string = "";                      // ce qu'a dit le jeu, essayé une fois : un fichier qui manque, par exemple
}

// Un jeu livré, ou ce qui l'en empêche.
struct Shipment { export: Export? = null; problem: string = ""; }
method(Shipment) tryExport(folder: string, isZipped: bool) {
    try { return Shipment { export: exportGame(folder, isZipped) }; } catch (e: EngineError) { return Shipment { problem: e.message }; }
}

// Ce qui part avec un jeu : tout, sauf son code et ce qui sert à le construire, dont les programmes de Linux, qui n'ont pas de point dans leur nom.
private method(string[]) givenBy(folder: string) {
    return filesOf(folder).filter(f => !f.endsWith(".gp") && !f.startsWith("captures/") && !(f is "gallop.toml" or "gallop.lock") && !(isExecutable(folder + f) && !f.contains(".")));
}

// Construit ce jeu, le range, et le lance une fois pour voir. `folder` finit par un /. Lance une EngineError si quelque chose manque.
method(Export) exportGame(folder: string, isZipped: bool) {
    var s = optionsOf(folder);
    if (s.scene == "") { throw EngineError { message: "ce jeu n'a pas de première scène : choisis-la dans les réglages du projet" }; }
    if (!fileExists(folder + s.scene)) { throw EngineError { message: "la première scène, « ${s.scene} », n'existe pas" }; }
    let icon = iconOf(folder, s.icon);
    let root = folder.substring(0, folder.length - 1);
    if (build(root) != 0) { throw EngineError { message: readFile(folder + ".engine/build.txt") ?? "le jeu ne se construit pas" }; }

    let name = fileNameOf(if (s.name == "") nameOf(folder) else s.name);
    let to = folder + SHIPPED + name + "/";
    let data = to + DATA;
    // Le jeu pourra changer de nom : les parties de ses joueurs resteront où la première version les a mises.
    let isFirst = s.saves == "";
    if (isFirst) { s.saves = name; }
    let scenes = scenesOf(folder);          // une scène qui ne se lit pas arrête tout avant que l'on touche au dernier export
    // Seul ce dossier-là est refait : il ne contient que ce qu'un export y a mis.
    clear(data);
    let program = to + name + (if (onWindows()) ".exe" else "");
    copy(gameOf(root), program);
    if (onWindows()) {
        stamp(program, icon, if (s.name == "") name else s.name, s.version);
        copy(folder + ".engine/SDL3.dll", to + "SDL3.dll");
    } else { makeExecutable(program); }

    lay(folder, data, s, scenes);
    let before = datesIn(data);
    let said = tryGame(root, program) ?? throw EngineError { message: "le jeu est construit, mais ne démarre pas : ${(readFile(folder + ".engine/said.txt") ?? "").trim()}" };
    // Il y a peut-être écrit quelque chose, que le joueur n'a pas à recevoir.
    if (datesIn(data) != before) { clear(data); lay(folder, data, s, scenes); }
    if (isFirst) { saveProject(folder + PROJECT_FILE, s); }
    let all = listAllFiles(to) ?? [];
    var archive = "";
    if (isZipped) {
        archive = "${folder}${SHIPPED}${name} ${fileNameOf(s.version)}.zip";
        try {
            let z = Zip { };
            z.addFolder(name, to);
            z.save(archive);
        } catch (e: ZipError) { throw EngineError { message: e.message }; }
    }
    return Export { folder: to, program: program, archive: archive, files: all.length, size: all.map(f => fileSize(f) ?? 0).sum(), said: said.trim() };
}

// Les scènes et les modèles du jeu, en binaire.
private method(int[][string]) scenesOf(folder: string) {
    let all: int[][string] = [];
    for (let f in givenBy(folder)) {
        if (!(f.endsWith(".scene") || f.endsWith(".prefab"))) { continue; }
        try { all[f] = packed(parseBlocks(readFile(folder + f) ?? "")); } catch (e: BlocksError) { throw EngineError { message: "« ${f} » ne se lit pas : ${e.message}" }; }
    }
    return all;
}

// Range les fichiers du jeu dans ce dossier.
private method lay(folder: string, data: string, s: ProjectSettings, scenes: int[][string]) {
    for (let f in givenBy(folder)) {
        createFolder(data + f.substring(0, f.lastIndexOf("/") ?? 0));
        if (let bytes = scenes[f]) { if (!writeBytes(data + f, bytes)) { throw EngineError { message: "impossible d'écrire « ${data + f} »" }; } } else { copy(folder + f, data + f); }
    }
    saveProject(data + PROJECT_FILE, s);
}
private method clear(data: string) {
    if (folderExists(data) && !deleteWholeFolder(data)) { throw EngineError { message: "impossible de refaire « ${data} » : le jeu livré tourne peut-être encore" }; }
    createFolder(data);
}
private method(string) datesIn(folder: string) { return (listAllFiles(folder) ?? []).map(f => "${f} ${if (let d = fileDate(f)) toJson(d) else ""} ${fileSize(f) ?? 0}").join("\n"); }

// copyFile n'écrase jamais rien.
private method copy(from: string, to: string) { deleteFile(to); if (!copyFile(from, to)) { throw EngineError { message: "impossible de copier « ${from} » en « ${to} »" }; } }

// Celle des réglages, ou le fer à cheval du moteur.
method(Image) iconOf(folder: string, path: string) {
    if (path == "") { return loadImage(inside("logo.png")); }
    try { return loadImage(folder + path); } catch (e: MediaError) { throw EngineError { message: "l'icône ne se lit pas : ${e.message}" }; }
}
