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

    // Les champs de cette classe tels qu'ils sont aujourd'hui, avec les valeurs gardées dans la scène.
    private method(Json) complete(kind: string, data: Json) {
        let fresh = parts[kind] ?? return data;
        if (!(fresh is Object) || !(data is Object)) { return data; }
        let whole = parseJson(toJson(fresh));
        let fields = whole.fields();
        for (let name, value in data.fields()) { if (fields[name] != null) { fields[name] = value; } }
        return whole;
    }
}
