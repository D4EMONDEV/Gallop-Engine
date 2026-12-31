// Écrit par Gallop Engine à chaque lancement : inutile de le changer.
import engine;
import stand;

// Les composants de ce jeu.
method know(w: World) {
    w.know<Can>("Can");
    w.know<Ground>("Ground");
    w.know<Score>("Score");
    w.know<Thrower>("Thrower");
}
