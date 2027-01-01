// Livrer un jeu, puis lancer ce que reçoit un joueur.
import core;
import editor.export;
import editor.project;
import platform.shipped;
import platform.system;
import settings;
import tests.robot;
import zip;

test "un jeu livré a tout ce qu'il lui faut, sans son code, et démarre d'où que l'on soit" {
    let folder = createTempFolder()! + "/Ma course d'été/";
    createProject(folder.substring(0, folder.length - 1));
    writeFile(folder + "notes.txt", "à lire par le jeu");
    writeFile(folder + "scenes/depart.scene", readFile(folder + "scenes/depart.scene")! + "entity 9 \"Affiche\" {\n    position = 0, 2, -3\n    Shape { texture = \"images/absente.png\" }\n}\n");
    let s = ProjectSettings { name: "Course : l'été 100% fou", version: "1.2", scene: "scenes/depart.scene" };
    saveProject(folder + PROJECT_FILE, s);
    let e = exportGame(folder, true);
    check(e.folder.endsWith("/export/Course l'été 100% fou/") && fileExists(e.program));
    let names = listAllFiles(e.folder)!.map(f => f.substring(e.folder.length, f.length));
    check(names.contains("data/scenes/depart.scene") && names.contains("data/notes.txt") && names.contains("data/projet.blocks"));
    check(!names.any(n => n.endsWith(".gp") || n.contains("packages") || n.endsWith(".toml")));
    check(readBytes(e.folder + "data/scenes/depart.scene", 0, 1) == [0]);
    // Il a été essayé, avec ses propres fichiers : celui qui manque se dit, et rien d'autre.
    check(e.said == "« images/absente.png » n'existe pas");
    check(readProject(e.folder + DATA + PROJECT_FILE) == s with { saves: "Course l'été 100% fou" });
    // L'archive contient le même dossier.
    check(openZip(e.archive).names().filter(n => !n.endsWith("/")).length == names.length && openZip(e.archive).contains("Course l'été 100% fou/data/notes.txt"));
    // Déplacé, il marche encore ; et l'exporter de nouveau ne garde rien d'avant.
    let far = createTempFolder()! + "/ailleurs";
    check(copyFolder(e.folder, far));
    createFolder(far + "/.engine");
    check(tryGame(far, far + e.program.substring(e.folder.length - 1, e.program.length)) != null);
    deleteFile(folder + "notes.txt");
    // Un nouveau nom ne change pas l'endroit où vont les parties.
    saveProject(folder + PROJECT_FILE, optionsOf(folder) with { name: "Course" });
    let again = exportGame(folder, false);
    check(again.folder.endsWith("/export/Course/") && readProject(again.folder + DATA + PROJECT_FILE).saves == "Course l'été 100% fou");
    check(again.archive == "" && !fileExists(again.folder + "data/notes.txt"));
}

test "ce qu'un jeu enregistre quand l'export l'essaie ne part pas avec lui" {
    let folder = createTempFolder()! + "/jeu/";
    createProject(folder.substring(0, folder.length - 1));
    writeFile(folder + "score.txt", "0");
    writeFile(folder + "saver.gp", "import engine;\n\nclass Saver extends Component { override method start() { writeFile(\"score.txt\", \"9\"); writeFile(\"partie.txt\", \"ma partie\"); } }\n");
    writeFile(folder + "scenes/depart.scene", readFile(folder + "scenes/depart.scene")! + "entity 9 \"Partie\" {\n    Saver { }\n}\n");
    let e = exportGame(folder, false);
    check(readFile(e.folder + "data/score.txt") == "0" && !fileExists(e.folder + "data/partie.txt"));
    // Et le projet, lui, n'a pas bougé.
    check(readFile(folder + "score.txt") == "0" && !fileExists(folder + "partie.txt"));
}

test "exporter depuis l'éditeur" {
    robot(r => {
        let asked = () => { r.tap("Projet"); r.tap("menu Exporter le jeu..."); };
        asked();
        r.tap("zip");                       // sans archive
        r.until(() => !r.ed.isBuilding());
        r.tap("Exporter");
        check(r.until(() => r.sees("Ouvrir le dossier") && r.sees("Recommencer")));
        check(folderExists("${r.folder}/export/jeu/data") && !(listAllFiles("${r.folder}/export") ?? []).any(f => f.endsWith(".zip")));
        var opened = "";
        r.ed.reach = path => { opened = path; };
        r.tap("Ouvrir le dossier");
        check(opened == "${r.folder}/export");
        r.key(27);
        check(!r.ed.ui.hasPopup());
        // Les jeux livrés ne sont pas des fichiers du projet.
        r.ed.look();
        r.wait(1);
        check(!r.ed.files.any(f => f.startsWith("export")));
        // Ce qui n'est pas enregistré se demande d'abord.
        r.tap("Ajouter un objet");
        r.tap("menu Boule");
        r.wait(1);
        asked();
        r.tap("Enregistrer");
        check(!r.ed.doc.isChanged && r.sees("Exporter"));
    });
}

test "une scène qui ne se lit pas arrête l'export sans abîmer celui d'avant" {
    let folder = createTempFolder()! + "/jeu/";
    createProject(folder);
    writeFile(folder + "scenes/autre.scene", "scene 1\n\nentity 1 \"Porte\" {\n    Label { text = porte }\n}\n");
    let refused = tryExport(folder, false);
    check(refused.export == null && refused.problem.contains("autre.scene") && refused.problem.contains("porte") && !folderExists(folder + "export"));
}

test "un jeu sans première scène, ou qui ne se construit pas, ne se livre pas" {
    let folder = createTempFolder()! + "/jeu/";
    createProject(folder.substring(0, folder.length - 1));
    let problem = () => { try { exportGame(folder, false); return ""; } catch (e: EngineError) { return e.message; } };
    saveProject(folder + PROJECT_FILE, ProjectSettings { });
    check(problem().contains("pas de première scène"));
    saveProject(folder + PROJECT_FILE, ProjectSettings { scene: "scenes/rien.scene" });
    check(problem().contains("scenes/rien.scene"));
    saveProject(folder + PROJECT_FILE, ProjectSettings { scene: "scenes/depart.scene" });
    writeFile(folder + "spin.gp", "import engine;\n\nclass Spin extends Component { var speed: double = oups; }\n");
    check(problem().contains("oups"));
    check(!folderExists(folder + "export"));
}
