// L'ordre des dossiers, tel que docs/plan.md le donne : chacun ne se sert que de ceux d'avant.

private let ORDER = ["core", "platform", "animation", "asset", "render", "ui", "settings", "saves", "scene", "physics", "audio", "particles", "widgets", "engine", "runtime", "editor", "main"];
// template.gp, links.gp, signals.gp et scene.gp ne vont pas les uns sans les autres : une scène contient des modèles et des signaux, et un modèle est un bout de scène.
// De même, les roues de vehicle.gp sont calculées par physics.
private method(int?) rankOf(module: string) { return ORDER.indexOf(if (module is "template" or "links" or "signals") "scene" else if (module == "vehicle") "physics" else module); }
private let ASIDE = ["packages", "samples", "tests", "benchmarks"];

private method(string) start(path: string, mark: string) { return path.substring(0, path.indexOf(mark) ?? path.length); }

// Ce que ce fichier importe et ne devrait pas.
private method(string[]) faults(file: string, text: string) {
    let own = rankOf(start(start(file, "/"), ".gp")) ?? return ["${file} n'est dans aucun dossier connu"];
    let found: string[] = [];
    for (let line in text.split("\n")) {
        if (!line.startsWith("import ")) { continue; }
        let name = start(line.substring(7), ";");
        let module = start(name, ".");
        // Seuls la fenêtre et le dessin parlent à l'ordinateur ; runtime.gp ne fait qu'attraper les refus de Vulkan.
        if (module == "native") {
            let isRight = if (name == "native") file.startsWith("platform/") || file.startsWith("render/vulkan/")
                else if (name == "native.sdl") file.startsWith("platform/") else file.startsWith("render/vulkan/") || file is "render/front.gp" or "runtime.gp";
            if (!isRight) { found.push("${file} se sert de ${name}"); }
            continue;
        }
        if (module is "maths" or "blocks") { continue; }     // des calculs et des fichiers, dont tous se servent
        if (module == "zip") { if (!file.startsWith("editor/")) { found.push("${file} se sert de ${name}"); } continue; }    // un jeu livré n'en emporte rien
        if ((rankOf(module) ?? ORDER.length) > own) { found.push("${file} se sert de ${name}, qui vient après"); }
        if (file == "render/frame.gp" && name.startsWith("render.")) { found.push("${file} ne doit rien savoir du dessin"); }
    }
    return found;
}

test "chaque dossier ne se sert que de ceux d'avant" {
    let from = fullPath(".")! + "/";
    let files = (listAllFiles(from) ?? []).map(f => if (f.startsWith(from)) f.substring(from.length) else f).filter(f => f.endsWith(".gp") && !ASIDE.contains(start(f, "/")));
    check(files.contains("render/vulkan/painter.gp") && files.contains("scene.gp"));
    let all: string[] = [];
    for (let f in files) { all.pushAll(faults(f, readFile(f)!)); }
    if (all.length > 0) { println(all.join("\n")); }
    check(all.length == 0);
}

test "une entorse à cet ordre se voit" {
    check(faults("physics.gp", "import scene;\nimport editor.panels;\n") == ["physics.gp se sert de editor.panels, qui vient après"]);
    check(faults("scene.gp", "import native.vulkan;\n") == ["scene.gp se sert de native.vulkan"]);
    check(faults("runtime.gp", "import zip;\n") == ["runtime.gp se sert de zip"] && faults("editor/export.gp", "import zip;\n") == []);
    check(faults("divers/x.gp", "") == ["divers/x.gp n'est dans aucun dossier connu"]);
}
