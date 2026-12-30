// Écrit par Gallop Engine à chaque lancement : inutile de le changer.
import engine.scene;
import pieces;

// Les composants de ce jeu.
method know(w: World) {
    w.know<Coin>("Coin");
    w.know<Return>("Return");
    w.know<Score>("Score");
    w.know<Spin>("Spin");
}
