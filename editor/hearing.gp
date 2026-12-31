// Écouter un son du projet sans lancer le jeu : un double clic sur le fichier, ou le bouton à côté de son nom.
import asset.files;
import core;
import platform.sound;

class Hearing {
    var isSilent: bool = false;             // ne fait aucun bruit : pour les essais
    private var output: Output? = null;
    private var voice: Voice? = null;
    private var file: string = "";

    destructor() { voice = null; output = null; }

    method(bool) isPlaying(f: string) { return file == f && f != ""; }

    // Le fait entendre depuis le début ; ou le fait taire, si on l'écoutait déjà.
    method toggle(files: Files, f: string) {
        let isStopping = file == f;
        stop();
        if (isStopping) { return; }
        let reel = files.sound(f, false) ?? return;
        file = f;
        if (isSilent) { return; }
        try {
            if (output == null) { output = Output(); }
            let v = Voice(reel, false, false);
            output!.hear(v);
            voice = v;
        } catch (e: EngineError) { file = ""; files.problems.push(e.message); }
    }
    method stop() { voice = null; file = ""; }

    // À chaque image.
    method step() {
        let v = voice ?? return;
        v.feed();
        if (v.isDone()) { stop(); }
    }
}
