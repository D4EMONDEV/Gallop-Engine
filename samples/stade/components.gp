// Écrit par Gallop Engine à chaque lancement : inutile de le changer.
import engine;
import ballon;
import camera;
import partie;
import voiture;

// Les composants de ce jeu, ce qu'ils désignent, leurs signaux, et ce qu'un signal peut leur demander.
method know(w: World) {
    w.know<Ball>("Ball");
    w.link<Ball, RigidBody>("car", p => p.car, (p, x) => { p.car = x; });
    w.know<ChaseCamera>("ChaseCamera");
    w.link<ChaseCamera, VehicleController>("car", p => p.car, (p, x) => { p.car = x; });
    w.linkEntity<ChaseCamera>("ball", p => p.ball, (p, x) => { p.ball = x; });
    w.act<ChaseCamera, double>("moveBack", (p, x) => p.moveBack(x));
    w.know<EngineSound>("EngineSound");
    w.link<EngineSound, VehicleController>("car", p => p.car, (p, x) => { p.car = x; });
    w.know<Flash>("Flash");
    w.know<Goal>("Goal");
    w.linkEntity<Goal>("ball", p => p.ball, (p, x) => { p.ball = x; });
    w.signal<Goal>("scored", p => p.scored);
    w.know<GroundMark>("GroundMark");
    w.linkEntity<GroundMark>("target", p => p.target, (p, x) => { p.target = x; });
    w.know<Match>("Match");
    w.link<Match, RigidBody>("ball", p => p.ball, (p, x) => { p.ball = x; });
    w.link<Match, RigidBody>("car", p => p.car, (p, x) => { p.car = x; });
    w.link<Match, Timer>("timer", p => p.timer, (p, x) => { p.timer = x; });
    w.act<Match>("kickOff", p => p.kickOff());
    w.know<Result>("Result");
    w.link<Result, Counter>("ours", p => p.ours, (p, x) => { p.ours = x; });
    w.link<Result, Counter>("theirs", p => p.theirs, (p, x) => { p.theirs = x; });
    w.link<Result, Label>("score", p => p.score, (p, x) => { p.score = x; });
    w.link<Result, Label>("news", p => p.news, (p, x) => { p.news = x; });
    w.act<Result>("keep", p => p.keep());
    w.know<Skid>("Skid");
    w.link<Skid, VehicleController>("car", p => p.car, (p, x) => { p.car = x; });
    w.know<Speedometer>("Speedometer");
    w.link<Speedometer, RigidBody>("car", p => p.car, (p, x) => { p.car = x; });
    w.know<Thud>("Thud");
    w.know<Turbo>("Turbo");
    w.link<Turbo, ParticleSystem>("flames", p => p.flames, (p, x) => { p.flames = x; });
    w.link<Turbo, AudioSource>("sound", p => p.sound, (p, x) => { p.sound = x; });
    w.act<Turbo>("fill", p => p.fill());
    w.know<TurboGauge>("TurboGauge");
    w.link<TurboGauge, Turbo>("turbo", p => p.turbo, (p, x) => { p.turbo = x; });
    w.know<Upright>("Upright");
}
