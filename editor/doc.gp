// Ce que l'on a ouvert au milieu de l'éditeur : une scène, ou un objet modèle. Chacun a son monde, sa caméra et ses annulations.
import core;
import editor.files;
import editor.look;
import maths.space;
import scene;

private let MOST_UNDO = 200;                // combien de changements s'annulent,
private let MOST_TEXT = 200000000;          // et la place que prennent toutes leurs copies, en lettres

// Comment était ce monde avant un changement, et ce que l'on y avait choisi.
private struct Before { what: string; key: string; scene: string; chosen: int[]; time: double; }

// Ce que l'on garde d'un onglet d'une fois à l'autre.
struct SavedDoc {
    path: string = "";
    content: string = "";                   // ce qu'il contenait, s'il n'est pas enregistré ; vide s'il l'est
    camera: Viewpoint = Viewpoint { position: vec(9, 7, 13), yaw: 35, pitch: -22 };
    chosen: int[] = [];
}

class Doc {
    let world: World;
    var path: string;                       // scenes/depart.scene, objets/pièce.prefab ; vide pour une scène qui n'a pas encore de nom
    var camera: Viewpoint = Viewpoint { position: vec(9, 7, 13), yaw: 35, pitch: -22 };
    var chosen: int[] = [];                 // les objets choisis
    var isChanged: bool = false;            // depuis qu'il a été enregistré
    var edits: int = 0;                     // combien de fois il a changé
    private let undo: Before[] = [];
    private let redo: Before[] = [];

    constructor(world: World, path: string) { this.world = world; this.path = path; }

    method(bool) isTemplate() { return editor.files.isTemplate(path); }
    method(string) title() { return if (path == "") "Sans nom" else baseOf(path); }
    method(Sign) sign() { return if (isTemplate()) Sign.Template else Sign.Scene; }

    // Retient ce monde tel qu'il est : un changement commence. Deux changements de suite de même nom et de même clé n'en font qu'un : un nombre que l'on fait glisser.
    method touch(what: string, key: string) {
        let last = if (undo.length > 0) undo.last() else null;
        if (key != "" && last != null && last.key == key && last.what == what && clock() - last.time < 1.5) { undo[undo.length - 1].time = clock(); return; }
        undo.push(Before { what: what, key: key, scene: world.toText(), chosen: chosen.copy(), time: clock() });
        var size = undo.map(b => b.scene.length).sum();
        while (undo.length > MOST_UNDO || undo.length > 1 && size > MOST_TEXT) { size -= undo[0].scene.length; undo.removeAt(0); }
        redo.clear();
        edits++;
        isChanged = true;
    }

    // Défait, puis refait, le dernier changement ; rend ce que c'était, ou null s'il n'y en a pas.
    method(string?) undoLast() { return goBack(undo, redo); }
    method(string?) redoLast() { return goBack(redo, undo); }
    private method(string?) goBack(from: Before[], to: Before[]) {
        if (from.length == 0) { return null; }
        let b = from.pop();
        to.push(Before { what: b.what, key: "", scene: world.toText(), chosen: chosen.copy(), time: 0 });
        restore(b);
        edits++;
        isChanged = true;
        return b.what;
    }

    // Le dernier changement ne se peut pas : comme s'il n'avait pas eu lieu.
    method refuse() { if (undo.length > 0) { restore(undo.pop()); } }
    private method restore(b: Before) {
        world.fromText(b.scene);
        chosen = b.chosen.filter(id => world.find(id) != null);
    }

    // Un fichier a changé de nom : ce monde le suit, et ses annulations aussi.
    method follow(from: string, to: string) {
        if (path == from) { path = to; }
        let old = "\"${from}\"";
        let new = "\"${to}\"";
        let text = world.toText();
        if (text.contains(old)) { world.reload(text.replace(old, new)); }
        for (let all in [undo, redo]) { for (let i, b in all) { all[i].scene = b.scene.replace(old, new); } }
    }

    method(string?) undoName() { return if (undo.length == 0) null else undo.last().what; }
    method(string?) redoName() { return if (redo.length == 0) null else redo.last().what; }

    method(SavedDoc) saved(hasContent: bool) {
        return SavedDoc { path: path, content: if (hasContent && isChanged) world.toText() else "", camera: camera, chosen: chosen };
    }
}
