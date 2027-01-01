// Les images, les modèles et les sons d'un projet. Chacun n'est lu qu'une fois, et relu quand son fichier change.
import asset.gltf;
import asset.model;
import asset.objects;
import asset.sound;
import core;
import platform.sound;
import platform.system;

private let PATIENCE = 1;                   // combien de secondes avant de regarder si un fichier a changé

class Files {
    var folder: string = "";                // celui du projet, d'où partent les chemins
    let problems: string[] = [];            // ce qui n'a pas pu se lire
    private let images: Kept<Image>[string] = [];
    private let models: Kept<ModelData>[string] = [];
    private let sounds: Kept<Reel>[string] = [];
    private let flats: Kept<Reel>[string] = [];
    private let fonts: Kept<string>[string] = [];

    // null si ce fichier n'a pas pu se lire : `problems` dit pourquoi.
    method(Image?) image(path: string) { return known(images, path, whole => loadImage(whole)); }
    method(ModelData?) model(path: string) { return known(models, path, whole => loadModel(whole)); }

    // `isFlat` : le même dans les deux oreilles, pour le placer dans l'espace.
    method(Reel?) sound(path: string, isFlat: bool) { return known(if (isFlat) flats else sounds, path, whole => readSound(whole, isFlat)); }

    // Où est vraiment ce fichier .ttf ; null s'il manque.
    method(string?) font(path: string) { return known(fonts, path, whole => whole); }

    private method(T?) known<T>(all: Kept<T>[string], path: string, load: (string) => T) {
        let k = all[path] ?? Kept<T> { };
        all[path] = k;
        if (clock() < k.next) { return k.value; }
        k.next = clock() + PATIENCE;
        let whole = if (isWholePath(path)) path else folder + path;
        let date = if (let d = fileDate(whole)) string(d) else "";
        if (date == k.date) { return k.value; }
        k.date = date;
        k.value = null;
        try {
            if (date == "") { throw EngineError { message: "« ${path} » n'existe pas" }; }
            k.value = load(whole);
        } catch (e: MediaError) { problems.push(e.message);
        } catch (e: EngineError) { problems.push(e.message); }
        return k.value;
    }
}

// Ce qui vient d'un fichier, et quand on l'a lu.
private class Kept<T> {
    var value: T? = null;
    var date: string = "-";
    var next: double = 0;                   // quand regarder s'il a changé
}

// L'objet de ce fichier : .glb ou .gltf, avec ses matières, ses os et ses mouvements ; ou .obj, avec les couleurs et les images de son fichier .mtl.
method(ModelData) loadModel(path: string) {
    let name = path.toLower();
    return if (name.endsWith(".glb") || name.endsWith(".gltf")) readGltf(path) else readObject(path);
}
