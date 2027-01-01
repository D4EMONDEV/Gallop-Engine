// Un pas de jeu après l'autre : runtime/play.gp.
import maths.space;
import platform.input;
import runtime;
import runtime.kinds;
import runtime.play;
import scene;

// Ferme le jeu au bout d'un moment, comme le bouton « Quitter ».
private class Leaver extends Component { override method start() { after(0.1, () => world().quit()); } }

private class Presses extends Component {
    var count: int = 0;
    var held: int = 0;
    override method update(seconds: double) {
        if (input().wasPressed("Sauter")) { count++; }
        if (input().isDown("Sauter")) { held++; }
    }
}

test "une touche ne compte qu'une fois, même quand une image dure plusieurs pas de jeu" {
    let i = Input { };
    let w = newWorld(i);
    let p = w.add("Joueur", vec(0, 0, 0)).add(Presses { });
    i.setKey(32, 44, true, false);                  // Espace
    advance(w, 0.05);
    check(p.count == 1 && p.held == 3);
    i.forget();
    advance(w, 0.05);
    check(p.count == 1 && p.held == 6);
    // Enfoncée puis relâchée pendant la même image : elle compte encore, et une seule fois.
    i.setKey(32, 44, false, false);
    i.setKey(32, 44, true, false);
    i.setKey(32, 44, false, false);
    advance(w, 0.05);
    check(p.count == 2 && p.held == 7);
}

test "un jeu se ferme quand il le demande" {
    let g = Game("Essai", 64, 64, true);
    g.world.add("Fin", vec(0, 0, 0)).add(Leaver { });
    g.run();
    check(g.world.isOver);
}

test "ce que la souris fait pendant la pause ne fait pas tourner la tête ensuite" {
    let i = Input { };
    let w = newWorld(i);
    w.isPaused = true;
    i.moveMouse(50, 20);
    advance(w, 0.02);
    w.isPaused = false;
    check(i.look() == [0, 0]);
}
