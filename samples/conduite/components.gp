// Écrit par Gallop Engine à chaque lancement : inutile de le changer.
import engine;
import conduite;

// Les composants de ce jeu, ce qu'ils désignent, leurs signaux, et ce qu'un signal peut leur demander.
method know(w: World) {
    w.know<EngineSound>("EngineSound");
    w.link<EngineSound, VehicleController>("car", p => p.car, (p, x) => { p.car = x; });
    w.know<Flash>("Flash");
    w.know<Follow>("Follow");
    w.link<Follow, VehicleController>("car", p => p.car, (p, x) => { p.car = x; });
    w.act<Follow, double>("moveBack", (p, x) => p.moveBack(x));
    w.know<Goal>("Goal");
    w.linkEntity<Goal>("ball", p => p.ball, (p, x) => { p.ball = x; });
    w.signal<Goal>("scored", p => p.scored);
    w.know<Record>("Record");
    w.link<Record, Counter>("goals", p => p.goals, (p, x) => { p.goals = x; });
    w.link<Record, Label>("news", p => p.news, (p, x) => { p.news = x; });
    w.act<Record>("keep", p => p.keep());
    w.know<Skid>("Skid");
    w.link<Skid, VehicleController>("car", p => p.car, (p, x) => { p.car = x; });
    w.know<Speedometer>("Speedometer");
    w.link<Speedometer, VehicleController>("car", p => p.car, (p, x) => { p.car = x; });
    w.know<Thud>("Thud");
    w.know<Turbo>("Turbo");
    w.link<Turbo, ParticleSystem>("flames", p => p.flames, (p, x) => { p.flames = x; });
    w.link<Turbo, AudioSource>("sound", p => p.sound, (p, x) => { p.sound = x; });
    w.know<TurboGauge>("TurboGauge");
    w.link<TurboGauge, Turbo>("turbo", p => p.turbo, (p, x) => { p.turbo = x; });
}
