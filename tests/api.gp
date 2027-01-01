// Ce qu'un jeu voit du moteur, par son seul import.
import engine;
import runtime.kinds;                   // pour créer un monde, ce que le moteur fait lui-même dans un jeu

class Bob extends Component {
    var high: double = 2;                   // en mètres
    var place: Vec3 = vec(0, 1, 0);

    override method start() { entity().rotation = vec(0, 90, 0); }
    override method update(seconds: double) { entity().position = entity().position.mix(place.times(high), mix(0, 1, 0.5)); }
    override method paint(hud: Hud) { }
}

test "import engine suffit à écrire un jeu" {
    let w = newWorld(Input { });
    let e = w.add("Bouée", vec(0, 0, 0));
    e.add(Bob { });
    e.add(Shape { color: Color.Orange });
    e.add(Collider { });
    w.know<Bob>("Bob");
    for (let i in 1..40) { w.update(1.0 / 60); }
    check(abs(e.position.y - 2) < 1e-6 && e.rotation.y == 90);
    check(Noise(3).at(0.5, 0.5) == Noise(3).at(0.5, 0.5));
}
