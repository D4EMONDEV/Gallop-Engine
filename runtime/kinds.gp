// Un monde qui connaît tous les composants du moteur.
import physics;
import platform.input;
import scene;

method(World) newWorld(input: Input) {
    let w = World(input);
    knowPhysics(w);
    return w;
}
