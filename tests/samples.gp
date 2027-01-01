// Les jeux d'exemple, essayés dans l'éditeur comme par quelqu'un.
import asset.sound;
import links;
import tests.robot;

test "au chamboule-tout, une balle bien lancée fait tomber les boîtes" {
    sample("chamboule-tout", r => {
        let top = r.ed.world.all().filter(e => e.name == "Boîte").last();
        let from = top.worldPosition();
        check(from.y > 2.4 && r.ed.world.all().filter(e => e.name == "Boîte").length == 10);
        r.ed.choose(top, false);
        check(r.launch());
        check(r.follow(20));
        check(top.id == r.ed.chosen()[0].id && r.ed.chosen()[0].worldPosition().distance(from) < 0.02);  // la pile tient toute seule
        r.press(1, 1);
        check(r.follow(90));
        r.release(1);
        check(r.until(() => r.ed.chosen()[0].worldPosition().distance(from) > 0.5));
        check(r.until(() => r.ed.chosen()[0].worldPosition().y < 1));
        check(r.ed.isRunning() && r.journal() == "");
        let score = r.ed.world.dataOf(r.named("Score").all()[0]);
        check(refIn(score["thrower"]) == r.named("Joueur").id && score["won"]["calls"].items().length == 1);
    });
}

test "la première salle se joue" {
    sample("premiere-salle", r => {
        check(r.launch() && r.follow(20));
        check(r.ed.isRunning() && r.journal() == "");
    });
}

test "les sons des exemples se lisent tous" {
    for (let f in ["boite", "gagne", "lancer", "orgue"]) { check(readSound("samples/chamboule-tout/sons/${f}.ogg", true).strip(0)!.size > 1000); }
}
