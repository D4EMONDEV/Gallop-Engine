// Écrit par Gallop Engine à chaque lancement : inutile de le changer.
import engine;
import pieces;

// Les composants de ce jeu, ce qu'ils désignent, leurs signaux, et ce qu'un signal peut leur demander.
method know(w: World) {
    w.know<Coin>("Coin");
    w.know<Return>("Return");
    w.know<Score>("Score");
    w.know<Spin>("Spin");
}
