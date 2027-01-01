// Ce que l'éditeur sait des composants d'un jeu, dont il n'a pas les classes : leurs noms, leurs champs et leurs commentaires par les sources (guide.gp), et
// ce que contient un composant neuf par le jeu lui-même, une fois construit.
import blocks;
import editor.guide;
import platform.input;
import platform.system;
import runtime.kinds;
import scene;

class Known {
    var guide: Guide = Guide { };
    private var parts: Json[string] = [];
    private let bench: World = newWorld(Input { });         // pour lire un composant du moteur

    // Relit les sources du jeu, et ce qu'il a dit de lui la dernière fois qu'il a été construit. `folder` finit par un /.
    method learn(folder: string) {
        let g = Guide { };
        g.readEngine();
        for (let f in filesOf(folder)) { if (f.endsWith(".gp")) { g.read(f, readFile(folder + f) ?? ""); } }
        guide = g;
        parts = [];
        try { for (let b in parseBlocks(readFile(folder + PARTS_FILE) ?? "").blocks) { parts[b.kind] = b.data(); } } catch (e: BlocksError) { }
    }

    // Apprend à ce monde à lire les composants du jeu qui est dans ce dossier.
    method prepare(w: World, folder: string) {
        w.folder = folder;
        w.foreign = (kind, data) => strange(kind, data);
        w.foreignFresh = kind => parts[kind];
    }

    private method(Component) strange(kind: string, data: Json) {
        let whole = complete(kind, data);
        let ours = guide.oursOf(kind);
        var twin: Component? = null;
        if (ours != null) { try { twin = bench.read(ours, whole); } catch (e: JsonError) { } }
        return Unknown(kind, whole, twin);
    }

    // Les champs de cette classe tels qu'ils sont aujourd'hui, avec les valeurs gardées dans la scène. Un champ que les sources ont, mais pas encore le
    // jeu construit la dernière fois, garde la sienne : elle se perdrait à l'enregistrement.
    private method(Json) complete(kind: string, data: Json) {
        let fresh = parts[kind] ?? return data;
        if (!(fresh is Object) || !(data is Object)) { return data; }
        let whole = parseJson(toJson(fresh));
        let fields = whole.fields();
        for (let name, value in data.fields()) { if (fields[name] != null || guide.field(kind, name) != null) { fields[name] = value; } }
        return whole;
    }
}

test "un réglage que le jeu construit ne connaît pas encore reste dans la scène, et un champ effacé s'en va" {
    let folder = createTempFolder()! + "/";
    createFolder(folder + ".engine");
    writeFile(folder + "but.gp", "import engine;\nclass Goal extends Component {\n    var width: double = 3;\n    var explosion: string = \"\";\n}\n");
    writeFile(folder + PARTS_FILE, "Goal {\n    isActive = true\n    width = 3\n}\n");        // d'avant « explosion »
    let known = Known { };
    known.learn(folder);
    let w = newWorld(Input { });
    known.prepare(w, folder);
    w.fromText("scene 1\n\nentity 1 \"But\" {\n    Goal {\n        width = 5\n        explosion = \"objets/but.prefab\"\n        old = 4\n    }\n}\n");
    let text = w.toText();
    check(text.contains("width = 5") && text.contains("explosion = \"objets/but.prefab\"") && !text.contains("old"));
}
