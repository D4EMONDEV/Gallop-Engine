// Écrit par Gallop Engine à chaque lancement : inutile de le changer.
import engine;
import conduite;

// Les composants de ce jeu, ce qu'ils désignent, leurs signaux, et ce qu'un signal peut leur demander.
method know(w: World) {
    w.know<Dashboard>("Dashboard");
    w.link<Dashboard, VehicleController>("car", p => p.car, (p, x) => { p.car = x; });
    w.know<Follow>("Follow");
    w.link<Follow, VehicleController>("car", p => p.car, (p, x) => { p.car = x; });
}
