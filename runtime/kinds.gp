// Un monde qui connaît tous les composants du moteur.
import asset.files;
import audio;
import particles;
import physics;
import platform.input;
import scene;
import widgets;

method(World) newWorld(input: Input) { return newWorld(input, Files { }); }

// `files` : là où les modèles sont déjà lus, pour ne pas les lire deux fois.
method(World) newWorld(input: Input, files: Files) {
    let w = World(input);
    knowPhysics(w, files);
    knowSounds(w, files);
    knowParticles(w);
    knowWidgets(w);
    return w;
}
