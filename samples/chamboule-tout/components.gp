// Écrit par Gallop Engine à chaque lancement : inutile de le changer.
import engine;
import stand;

// Les composants de ce jeu, ce qu'ils désignent, leurs signaux, et ce qu'un signal peut leur demander.
method know(w: World) {
    w.know<Can>("Can");
    w.know<Ground>("Ground");
    w.know<Score>("Score");
    w.link<Score, Thrower>("thrower", p => p.thrower, (p, x) => { p.thrower = x; });
    w.signal<Score>("won", p => p.won);
    w.know<Thrower>("Thrower");
}
