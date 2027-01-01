// Un jeu, c'est un projet Gallop ordinaire : ses composants dans des fichiers .gp, ses scènes dans scenes/. L'éditeur y ajoute un fichier qu'il écrit lui-même,
// components.gp, et le construit dans .engine/ pour l'essayer : voir play.gp.
import blocks;
import core;
import editor.editor;
import editor.guide;
import maths.space;
import physics;
import platform.input;
import platform.system;
import runtime.kinds;
import scene;
import settings;

private let WRITTEN = "// Écrit par Gallop Engine à chaque lancement : inutile de le changer.\n";

struct Settings {
    engine: string = "";                    // où sont les sources du moteur
    projects: string[] = [];                // les derniers ouverts
}

method(Settings) readSettings() {
    var s = Settings { };
    try { s = fromBlocks<Settings>(readFile(settingsFolder() + "/settings.blocks") ?? ""); } catch (e: BlocksError) { }
    // Lancé depuis les sources du moteur : elles sont donc ici.
    if (fileExists("scene.gp") && fileExists("editor/editor.gp")) { s.engine = fullPath(".")!; }
    return s;
}
method writeSettings(s: Settings) {
    createFolder(settingsFolder());
    writeFile(settingsFolder() + "/settings.blocks", toBlocks(s));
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
    saveProject(folder + "/" + PROJECT_FILE, ProjectSettings { name: nameOf(folder), scene: "scenes/depart.scene" });
    write("gallop.toml", "name = \"${name}\"\nversion = \"0.1.0\"\n\n[packages]\nengine = { path = \"${s.engine}\" }\n");
    write(".gitignore", "/${name}\n/main\n/*.exe\n/packages/\n/.engine/\n/captures/\n/export/\n");
    write("main.gp", """
        // Le jeu, sans l'éditeur : « gallop run » le lance, « gallop build » en fait un programme.
        import engine.runtime;
        import components;

        method(int) main(args: string[]) { return runGame(args, w => know(w)); }

        """);
    write("spin.gp", """
        import engine;

        // Tourne sur lui-même, comme une toupie.
        class Spin extends Component {
            var speed: double = 90;                 // en degrés par seconde

            override method update(seconds: double) {
                entity().rotation.y += speed * seconds;
            }
        }

        """);
    write("scenes/depart.scene", firstScene());
    writeGlue(folder);
    // Ce que dira de Spin le jeu construit : l'éditeur le sait ainsi dès la première image.
    createFolder(folder + "/.engine");
    write(PARTS_FILE, "Spin {\n    isActive = true\n    speed = 90\n}\n");
    // Les paquets du moteur, qui les a déjà : la première construction n'attend pas le registre, et se passe d'Internet.
    if (copyFolder(s.engine + "/packages", folder + "/packages")) { copyFile(s.engine + "/gallop.lock", folder + "/gallop.lock"); }
    if (onWindows()) { copyFile(s.engine + "/SDL3.dll", folder + "/SDL3.dll"); }        // pour lancer ce jeu sans l'éditeur
}

// Les réglages de ce projet. Un jeu d'avant projet.blocks a son nom et sa première scène dans main.gp : ils sont repris là. `folder` finit par un /.
method(ProjectSettings) optionsOf(folder: string) {
    var s = readProject(folder + PROJECT_FILE);
    let text = readFile(folder + "main.gp") ?? "";
    let at = text.indexOf("runGame(\"") ?? return s;
    let words = text.substring(at, text.length).split("\"");
    if (words.length < 5 || words[2].trim() != ",") { return s; }
    if (s.name == "") { s.name = words[1]; }
    if (s.scene == "") { s.scene = words[3]; }
    return s;
}

// De quoi commencer : un sol, un cube qui tourne, et un joueur.
private method(string) firstScene() {
    let w = newWorld(Input { });
    let floor = w.add("Sol", vec(0, -0.5, 0));
    floor.scale = vec(20, 1, 20);
    floor.add(Shape { color: rgb(176, 182, 170), hasGrid: true });
    floor.add(Collider { });
    let cube = w.add("Cube", vec(0, 1, -2));
    cube.add(Shape { color: rgb(238, 138, 58), material: Material.Polished, roughness: 0.15 });
    let me = w.add("Joueur", vec(0, 0.9, 6));
    me.add(CharacterController { });
    me.add(Camera { height: 0.7 });
    // Spin est une classe du jeu, que ce programme-ci ne connaît pas : elle s'ajoute dans le texte.
    let doc = parseBlocks(w.toText());
    doc.every("entity")[1].blocks.push(Block { kind: "Spin" });
    return doc.text();
}

// --- Ce que l'éditeur écrit ---

private method(string[]) sourcesOf(folder: string) { return filesOf(folder).filter(f => f.endsWith(".gp")); }

// Écrit ce fichier s'il a changé : sinon, il serait reconstruit pour rien.
private method keep(path: string, text: string) { if (readFile(path) != text && !writeFile(path, text)) { throw EngineError { message: "impossible d'écrire « ${path} »" }; } }

// Ce que le monde doit savoir de plus d'une classe : voir World.link.
private method(string) tiesOf(guide: Guide, kind: string) {
    var text = "";
    for (let f in guide.fieldsOf(kind)) {
        let n = f.name;
        if (let t = guide.targetOf(f)) {
            let isEntity = t == "Entity";
            let types = if (isEntity) kind else "${kind}, ${t}";
            text += if (Guide.isMany(f)) "    w.${if (isEntity) "linkEntities" else "links"}<${types}>(\"${n}\", p => p.${n});\n"
                else "    w.${if (isEntity) "linkEntity" else "link"}<${types}>(\"${n}\", p => p.${n}, (p, x) => { p.${n} = x; });\n";
        } else if (Guide.signalOf(f) != null) { text += "    w.signal<${kind}>(\"${n}\", p => p.${n});\n"; }
    }
    for (let a in guide.actsOf(kind)) {
        text += if (a.type == "") "    w.act<${kind}>(\"${a.name}\", p => p.${a.name}());\n" else "    w.act<${kind}, ${a.type}>(\"${a.name}\", (p, x) => p.${a.name}(x));\n";
    }
    return text;
}

method writeGlue(folder: string) {
    let guide = Guide { };
    guide.readEngine();
    for (let f in sourcesOf(folder)) { if (!(f is "main.gp" or "components.gp")) { guide.read(f, readFile(folder + "/" + f) ?? ""); } }
    let own = guide.parts(false);
    let files: string[] = [];
    var body = "";
    for (let k in own) {
        body += "    w.know<${k.name}>(\"${k.name}\");\n" + tiesOf(guide, k.name);
        // Une classe que ses champs désignent peut être abstraite : elle n'est alors pas dans la liste.
        let named = guide.fieldsOf(k.name).map(f => guide.targetOf(f) ?? "") + guide.actsOf(k.name).map(a => a.type);
        for (let n in [k.name] + named) { if (let t = guide.kinds[n]) { if (!t.isOurs && !files.contains(t.file)) { files.push(t.file); } } }
    }
    files.sort();
    var text = WRITTEN + "import engine;\n";
    for (let f in files) { text += "import ${f.substring(0, f.length - 3).replace("/", ".")};\n"; }
    keep(folder + "/components.gp", text + "\n// Les composants de ce jeu, ce qu'ils désignent, leurs signaux, et ce qu'un signal peut leur demander.\nmethod know(w: World) {\n" + body + "}\n");
    // L'éditeur se construisait autrefois avec le jeu : ce fichier ne sert plus.
    if ((readFile(folder + "/edit.gp") ?? "").startsWith(WRITTEN)) { deleteFile(folder + "/edit.gp"); }
}

// --- Construire et ouvrir ---

// Construit ce jeu. Ce qu'en dit Gallop va dans .engine/build.txt.
method(int) build(folder: string) {
    createFolder(folder + "/.engine");
    let log = folder + "/.engine/build.txt";
    try { writeGlue(folder); } catch (e: EngineError) { writeFile(log, e.message); return 1; }
    // Windows cherche SDL3.dll à côté du programme : elle vient du jeu, ou des sources du moteur.
    let sdl = [folder, readSettings().engine].map(f => f + "/SDL3.dll").find(f => fileExists(f));
    if (onWindows() && sdl != null) { copyFile(sdl, folder + "/.engine/SDL3.dll"); }
    return buildGame(folder);
}

// Ouvre ce jeu dans l'éditeur, jusqu'à ce que l'on ferme la fenêtre.
method(int) launch(folder: string) {
    let f = slashed(folder);
    remember(f);
    let ed = Editor(f + "/", nameOf(f), false);
    openIn(ed);
    ed.run();
    return 0;
}

// Reprend où l'on en était, ou ouvre la première scène.
method openIn(ed: Editor) {
    let session = readFile(ed.folder + ".engine/session.blocks");
    if (session != null) { try { ed.resume(fromBlocks<Session>(session)); } catch (e: BlocksError) { } }
    if (ed.hasScene()) { return; }
    let scenes = (listFolder(ed.folder + "scenes") ?? []).filter(f => f.endsWith(".scene"));
    scenes.sort();
    let first = ed.options.scene;
    if (first != "" && fileExists(ed.folder + first)) { ed.openDoc(first); }
    else if (scenes.length > 0) { ed.openDoc("scenes/" + scenes[0]); }
}
