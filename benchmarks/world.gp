// Le monde sans aucune image : ce que coûtent les objets, les composants et les recherches.
//
//     gallop run benchmarks/world.gp
import maths.space;
import physics;
import platform.input;
import runtime.kinds;
import scene;

class Spin extends Component {
    var speed: double = 90;
    override method update(seconds: double) { entity().rotation.y += speed * seconds; }
}
class Drift extends Component {
    var way: Vec3 = Vec3 { x: 1, y: 0.5, z: 0.25 };
    override method update(seconds: double) { let e = entity(); e.position = e.position.plus(way.times(seconds)); if (e.position.x > 100) { e.position.x = 0; } }
}
class Coin extends Component {
    override method update(seconds: double) {
        let player = world().find("Joueur") ?? return;
        if (player.worldPosition().minus(entity().worldPosition()).length() < 0.001) { entity().remove(); }
    }
}

method(double) best(times: int, what: () => void) {
    var b = 1e9;
    for (let i in 1..times) { let t = clock(); what(); b = min(b, (clock() - t) * 1000); }
    return b;
}
method say(name: string, n: int, ms: double) { println("${name.alignLeft(34)} ${string(n).alignRight(7)}  ${round(ms * 1000) / 1000.0} ms"); }

method filled(w: World, n: int, make: (Entity) => void) {
    for (let i in 0..<n) { let e = w.add("Objet ${i}", vec(i % 100, 0, i / 100)); make(e); }
}

method main() {
    for (let n in [1000, 10000, 100000]) {
        let w = newWorld(Input { });
        let before = clock();
        filled(w, n, e => { e.add(Shape { }); e.add(Spin { }); e.add(Drift { }); });
        say("créer", n, (clock() - before) * 1000);
        w.update(0.01);
        say("un pas, Spin et Drift", n, best(20, () => w.update(0.01)));
        say("every<Shape>()", n, best(20, () => { if (w.every<Shape>().length != n) { println("?"); } }));
        say("find du dernier nom", n, best(20, () => { if (w.find("Objet ${n - 1}") == null) { println("?"); } }));
        w.know<Shape>("Shape"); w.know<Spin>("Spin"); w.know<Drift>("Drift");
        let text = w.toText();
        say("relire la scène", n, best(3, () => w.fromText(text)));
        let turns = [0.0; n]; let xs = [0.0; n]; let ys = [0.0; n]; let zs = [0.0; n];
        say("la même chose en tableaux", n, best(20, () => {
            let s = 0.01;
            for (let i in 0..<n) { turns[i] += 90 * s; }
            for (let i in 0..<n) { xs[i] += 1 * s; if (xs[i] > 100) { xs[i] = 0; } }
            for (let i in 0..<n) { ys[i] += 0.5 * s; }
            for (let i in 0..<n) { zs[i] += 0.25 * s; }
        }));
    }
    for (let n in [100, 1000, 3000]) {
        let w = newWorld(Input { });
        filled(w, n, e => { e.add(Coin { }); });
        w.add("Joueur", vec(0, 5, 0));
        w.update(0.01);
        say("pièces qui cherchent le joueur", n, best(5, () => w.update(0.01)));
    }
    for (let n in [100, 1000]) {
        let w = newWorld(Input { });
        filled(w, n, e => { e.add(Collider { }); });
        for (let i in 0..<n / 10) { let e = w.add("M", vec(i, 3, 0)); e.add(CharacterController { }); }
        w.update(0.01);
        say("marcheurs : un dixième, solides", n, best(5, () => w.update(0.01)));
    }
}
