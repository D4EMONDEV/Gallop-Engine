// Écrit par Gallop Engine à chaque lancement : inutile de le changer.
import engine;
import conduite;

// Les composants de ce jeu, ce qu'ils désignent, leurs signaux, et ce qu'un signal peut leur demander.
method know(w: World) {
    w.know<Follow>("Follow");
    w.link<Follow, VehicleController>("car", p => p.car, (p, x) => { p.car = x; });
    w.know<Goal>("Goal");
    w.linkEntity<Goal>("ball", p => p.ball, (p, x) => { p.ball = x; });
    w.signal<Goal>("scored", p => p.scored);
    w.know<Speedometer>("Speedometer");
    w.link<Speedometer, VehicleController>("car", p => p.car, (p, x) => { p.car = x; });
}
