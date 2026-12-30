// Un jeu, c'est un projet Gallop ordinaire : ses composants dans des fichiers .gp, ses scènes dans scenes/. L'éditeur y ajoute deux fichiers qu'il écrit
// lui-même, components.gp et edit.gp, se construit avec, et se relance quand une source change.
import core;
import editor.editor;
import editor.guide;
import physics;
import platform.input;
import runtime;
import runtime.kinds;
import scene;

private let WRITTEN = "// Écrit par Gallop Engine à chaque lancement : inutile de le changer.\n";

struct Settings {
    engine: string = "";                    // où sont les sources du moteur
    projects: string[] = [];                // les derniers ouverts
}

private method(string) settingsFolder() { return (getEnv("XDG_CONFIG_HOME") ?? (getEnv("HOME") ?? ".") + "/.config") + "/gallop-engine"; }

method(Settings) readSettings() {
    var s = Settings { };
    try { s = fromJson<Settings>(readFile(settingsFolder() + "/settings.json") ?? "{}"); } catch (e: JsonError) { }
    // Lancé depuis les sources du moteur : elles sont donc ici.
    if (fileExists("scene.gp") && fileExists("editor/editor.gp")) { s.engine = fullPath(".")!; }
    return s;
}
method writeSettings(s: Settings) {
    createFolder(settingsFolder());
    writeFile(settingsFolder() + "/settings.json", toJson(s, 2));
}

// Retient ce projet comme le dernier ouvert.
method remember(folder: string) {
    var s = readSettings();
    s.projects = [folder] + s.projects.filter(p => p != folder && folderExists(p));
    if (s.projects.length > 12) { s.projects = s.projects.slice(0, 12); }
    writeSettings(s);
}

method(bool) isProject(folder: string) { return fileExists(folder + "/gallop.toml") && (readFile(folder + "/gallop.toml") ?? "").contains("engine"); }

method(string) nameOf(folder: string) {
    let f = if (folder.endsWith("/")) folder.substring(0, folder.length - 1) else folder;
    return f.substring((f.lastIndexOf("/") ?? -1) + 1, f.length);
}

// --- Un nouveau jeu ---

method createProject(folder: string) {
    if (folderExists(folder) && (listFolder(folder) ?? []).length > 0) { throw EngineError { message: "« ${folder} » existe déjà, et n'est pas vide" }; }
    let s = readSettings();
    if (s.engine == "") { throw EngineError { message: "je ne sais plus où sont les sources du moteur : lance-le une fois depuis leur dossier, par « gallop run »" }; }
    createFolder(folder);
    createFolder(folder + "/scenes");
    var name = "";
    for (let c in nameOf(folder).toLower()) { name += if (c >= 'a' && c <= 'z' || c >= '0' && c <= '9') "${c}" else "-"; }
    let write = (file: string, text: string) => { if (!writeFile(folder + "/" + file, text)) { throw EngineError { message: "impossible d'écrire « ${folder}/${file} »" }; } };
    write("gallop.toml", "name = \"${name}\"\nversion = \"0.1.0\"\n\n[packages]\nengine = { path = \"${s.engine}\" }\n");
    write(".gitignore", "/${name}\n/main\n/packages/\n/.engine/\n/captures/\n");
    write("main.gp", """
        // Le jeu, sans l'éditeur : « gallop run » le lance, « gallop build » en fait un programme.
        import engine.runtime;
        import components;

        method(int) main(args: string[]) { return runGame("${nameOf(folder)}", "scenes/depart.json", args, w => know(w)); }

        """);
    write("spin.gp", """
        import engine.scene;

        // Tourne sur lui-même, comme une toupie.
        class Spin extends Component {
            var speed: double = 90;                 // en degrés par seconde

            override method update(seconds: double) {
                entity().turn.y += speed * seconds;
            }
        }

        """);
    write("scenes/depart.json", firstScene());
    writeGlue(folder);
}

// De quoi commencer : un sol, un cube qui tourne, et un joueur.
private method(string) firstScene() {
    let w = newWorld(Input { });
    let floor = w.add("Sol", vec(0, -0.5, 0));
    floor.size = vec(20, 1, 20);
    floor.add(Shape { color: rgb(176, 182, 170), hasGrid: true });
    floor.add(Solid { });
    let cube = w.add("Cube", vec(0, 1, -2));
    cube.add(Shape { color: rgb(238, 138, 58), matter: Matter.Polished, rough: 0.15 });
    let me = w.add("Joueur", vec(0, 0.9, 6));
    me.add(Walker { });
    me.add(Eye { height: 0.7 });
    // Spin est une classe du jeu, que ce programme-ci ne connaît pas : elle s'ajoute dans le texte.
    let doc = parseJson(w.toText());
    let parts = doc["entities"][1]["parts"];
    if (parts is List(items)) { items.push(parseJson("{\"kind\": \"Spin\", \"data\": {}}")); }
    return toJson(doc, 2);
}

// --- Ce que l'éditeur écrit ---

private method(string[]) sourcesOf(folder: string) { return filesOf(folder).filter(f => f.endsWith(".gp")); }

// Écrit ce fichier s'il a changé : sinon, il serait reconstruit pour rien.
private method keep(path: string, text: string) { if (readFile(path) != text && !writeFile(path, text)) { throw EngineError { message: "impossible d'écrire « ${path} »" }; } }

method writeGlue(folder: string) {
    let guide = Guide { };
    guide.readEngine();
    for (let f in sourcesOf(folder)) { if (!(f is "main.gp" or "components.gp" or "edit.gp")) { guide.read(f, readFile(folder + "/" + f) ?? ""); } }
    let own = guide.parts(false);
    let files: string[] = [];
    for (let k in own) { if (!files.contains(k.file)) { files.push(k.file); } }
    files.sort();
    var text = WRITTEN + "import engine.scene;\n";
    for (let f in files) { text += "import ${f.substring(0, f.length - 3).replace("/", ".")};\n"; }
    text += "\n// Les composants de ce jeu.\nmethod know(w: World) {\n";
    for (let k in own) { text += "    w.know<${k.name}>(\"${k.name}\");\n"; }
    keep(folder + "/components.gp", text + "}\n");
    keep(folder + "/edit.gp", WRITTEN + "import engine.editor.project;\nimport components;\n\nmethod(int) main(args: string[]) { return edit(args, w => know(w)); }\n");
}

// --- Construire et lancer ---

// Construit l'éditeur de ce jeu. Ce qu'en dit Gallop va dans .engine/build.txt.
method(int) build(folder: string) {
    createFolder(folder + "/.engine");
    let log = folder + "/.engine/build.txt";
    try { writeGlue(folder); } catch (e: EngineError) { writeFile(log, e.message); return 1; }
    return shell("cd \"$1\" && NO_COLOR=1 gallop build edit.gp -o .engine/new > .engine/build.txt 2>&1 && mv .engine/new .engine/edit", folder);
}

// Une ligne du terminal, où $1 est ce dossier.
private method(int) shell(line: string, folder: string) { return runProgram("sh", ["-c", line, "sh", folder]) ?? 1; }

// Ouvre ce jeu dans l'éditeur, et l'y rouvre tant qu'il le demande. Une faute du jeu arrête tout le programme : on revient alors où l'on en était.
method(int) launch(folder: string) {
    remember(folder);
    if (build(folder) != 0) {
        eprintln(readFile(folder + "/.engine/build.txt") ?? "");
        // L'éditeur d'avant marche encore : il montrera ces erreurs.
        if (!fileExists(folder + "/.engine/edit")) { return 1; }
        writeFile(folder + "/.engine/stop.txt", readFile(folder + "/.engine/build.txt") ?? "");
    } else { deleteFile(folder + "/.engine/stop.txt"); }
    deleteFile(folder + "/.engine/session.json");
    while (true) {
        let started = clock();
        let code = shell("cd \"$1\" && .engine/edit \"$1\" 2> .engine/fault.txt", folder);
        let fault = readFile(folder + "/.engine/fault.txt") ?? "";
        if (code == 0) { return 0; }
        if (code == AGAIN) { continue; }
        eprintln(fault);
        if (clock() - started < 2) { return code; }             // il ne tient pas debout : inutile d'insister
        writeFile(folder + "/.engine/stop.txt", "Le jeu s'est arrêté, et l'éditeur est revenu où il en était.\n" + fault.trim());
    }
}

// Le programme de edit.gp : l'éditeur de ce jeu.
method(int) edit(args: string[], know: (World) => void) {
    let folder = (if (args.length > 0) args[0] else fullPath(".")!) + "/";
    return guarded(() => {
        let ed = Editor(folder, nameOf(folder), know, args.contains("--cache"));
        openIn(ed, folder);
        ed.run();
        return ed.code;
    });
}

// Reprend où l'on en était, ou ouvre la première scène.
method openIn(ed: Editor, folder: string) {
    let session = readFile(folder + ".engine/session.json");
    let stop = readFile(folder + ".engine/stop.txt");
    deleteFile(folder + ".engine/session.json");
    deleteFile(folder + ".engine/stop.txt");
    if (session != null) { try { ed.resume(fromJson<Session>(session)); } catch (e: JsonError) { } }
    else {
        let scenes = (listFolder(folder + "scenes") ?? []).filter(f => f.endsWith(".json"));
        scenes.sort();
        if (scenes.length > 0) { ed.load("scenes/" + (if (scenes.contains("depart.json")) "depart.json" else scenes[0])); }
    }
    if (stop != null && stop != "") { ed.note(stop, true); }
}
