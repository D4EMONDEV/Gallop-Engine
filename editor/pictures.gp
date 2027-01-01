// Les petites images des fichiers d'un projet : ses modèles, ses scènes et ses images, tels qu'on les verra. Elles se font à part, avec leur propre lien vers
// la carte graphique, pour ne jamais faire attendre l'éditeur ; et sont gardées dans .engine/pictures.
import core;
import editor.files;
import editor.known;
import maths.space;
import particles;
import platform.input;
import render.front;
import runtime.aim;
import runtime.kinds;
import runtime.view;
import scene;

let PICTURE = 192;                          // leur côté, en pixels
private let CHECK = 2.0;                    // tous les combien regarder si un fichier a changé, en secondes

private method(bool) hasPicture(f: string) { return isTemplate(f) || isScene(f) || isModel(f) || isImage(f); }

private method(string) placeOf(folder: string, f: string) { return "${folder}.engine/pictures/${f.replace("/", "+")}.png"; }

class Pictures {
    private let folder: string;
    private var taking: Task<int>? = null;
    private var stamp: string = "";         // les fichiers et leurs dates, la dernière fois
    private var next: double = 0;
    private let known: Image?[string] = [];

    constructor(folder: string) { this.folder = folder; }

    // Refait ce qui n'est plus à jour. À appeler à chaque image : cela ne prend presque jamais de temps.
    method watch(files: string[]) {
        if (let t = taking) {
            if (!t.isDone()) { return; }
            taking = null;
            if (t.wait() > 0) { known.clear(); }
        }
        if (clock() < next) { return; }
        next = clock() + CHECK;
        let mine = files.copy();                // la tâche a les siens
        let now = files.filter(f => hasPicture(f)).map(f => "${f} ${dateOf(folder + f)}").join("\n");
        if (now == stamp) { return; }
        stamp = now;
        let where = folder;
        taking = start(() => takePictures(where, mine));
    }
    method(bool) isDone() { return taking == null && stamp != ""; }

    // Celle de ce fichier ; null si elle n'est pas encore faite.
    method(Image?) of(f: string) {
        if (known.contains(f)) { return known[f]; }
        var image: Image? = null;
        let path = placeOf(folder, f);
        if (fileExists(path)) { try { image = loadImage(path); } catch (e: MediaError) { } }
        known[f] = image;
        return image;
    }
}

private method(string) dateOf(path: string) { return if (let d = fileDate(path)) string(d) else ""; }

// Fait celles qui manquent, et celles dont le fichier, ou l'un de ceux dont il se sert, a changé depuis. Rend combien.
method(int) takePictures(folder: string, files: string[]) {
    let texts: string[string] = [];
    for (let f in files) { if (isScene(f) || isTemplate(f)) { texts[f] = readFile(folder + f) ?? ""; } }
    let old = files.filter(f => hasPicture(f)).filter(f => {
        let date = fileDate(placeOf(folder, f)) ?? return true;
        return usedBy(f, files, texts).any(u => (fileDate(folder + u) ?? date) > date);
    });
    if (old.length == 0) { return 0; }
    createFolder(folder + ".engine");
    createFolder(folder + ".engine/pictures");
    var studio: Studio? = null;             // la carte graphique ne sert que s'il y a de quoi
    var count = 0;
    for (let f in old) {
        let to = placeOf(folder, f);
        try {
            if (isImage(f)) {
                let small = loadImage(folder + f, PICTURE, PICTURE);
                let c = Canvas(small.width, small.height);
                c.image(small, 0, 0);
                c.save(to);
            } else {
                let s = studio ?? Studio(folder);
                studio = s;
                s.take(f, to);
            }
            count++;
        } catch (e: EngineError) { } catch (e: MediaError) { }        // ce fichier se montrera par un signe
    }
    return count;
}

// Ce fichier, et tous ceux dont son image dépend.
private method(string[]) usedBy(f: string, files: string[], texts: string[string]) {
    let all = [f];
    var i = 0;
    while (i < all.length) {
        let text = texts[all[i]] ?? "";
        i++;
        if (text == "") { continue; }
        for (let other in files) { if (!all.contains(other) && text.contains("\"${other}\"")) { all.push(other); } }
    }
    return all;
}

// De quoi photographier un modèle ou une scène, sans fenêtre.
private class Studio {
    private let front: Front;
    private let view: View;
    private let known: Known = Known { };
    private let folder: string;

    constructor(folder: string) {
        this.folder = folder;
        let f = Front(null);
        front = f;
        let v = View(f);
        view = v;
        v.files.folder = folder;
        known.learn(folder);
    }

    method take(f: string, to: string) {
        let w = newWorld(Input { });
        known.prepare(w, folder);
        var camera: Viewpoint? = null;
        if (isScene(f)) {
            w.load(folder + f);
            let eyes = w.every<Camera>();
            if (eyes.length > 0) { camera = eyes[0].view(); }
        } else {
            if (isTemplate(f)) { w.loadTemplate(f); } else {
                if (view.files.model(f) == null) { return; }
                w.add("Modèle", vec(0, 0, 0)).add(Model { file: f });
            }
            // Un fond uni, et assez de lumière pour tout voir. Un métal n'aurait ici rien à refléter : il serait noir.
            for (let s in w.group<Shape>()) { if (s.material == Material.Metal) { s.material = Material.Polished; } }
            w.sky = Sky { isReal: false, color: rgb(40, 47, 57), ambient: 0.55, hasShadows: false, sunHeight: 50, sunTurn: 60 };
        }
        for (let p in w.group<ParticleSystem>()) { p.warmed(); }
        front.begin(PICTURE, PICTURE);
        view.draw(w, camera ?? wholeView(w, view.files, 30), 0, 0, PICTURE, PICTURE);
        front.keep(to);
    }
}
