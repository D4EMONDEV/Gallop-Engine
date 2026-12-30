// Les composants de ce jeu.
import engine.core;
import engine.physics;
import engine.scene;
import engine.ui;

// Tourne sur lui-même.
class Spin extends Component {
    var speed: double = 90;                 // en degrés par seconde
    override method update(seconds: double) { entity().turn.y += speed * seconds; }
}

// Une pièce : elle disparaît quand le joueur la touche.
class Coin extends Component {
    override method update(seconds: double) {
        let player = world().find("Joueur") ?? return;
        if (player.worldPlace().minus(entity().worldPlace()).length() < 1.1) { entity().remove(); }
    }
}

// Qui tombe dans le vide revient d'où il est parti.
class Return extends Component {
    var depth: double = -20;                // jusqu'où il tombe
    private var from: Vec3 = Vec3 { };
    override method start() { from = entity().place; }
    override method update(seconds: double) {
        let me = entity();
        if (me.place.y > depth) { return; }
        me.place = from;
        me.get<Walker>()?.push(Vec3 { });
    }
}

// Compte les pièces trouvées.
class Score extends Component {
    private var total: int = 0;
    override method start() { total = world().every<Coin>().length; }
    override method paint(hud: Hud) {
        let left = world().every<Coin>().length;
        hud.box(16, 16, 150, 38, 8, rgb(0, 0, 0, 120));
        hud.text(28, 24, "Pièces : ${total - left} / ${total}", 18, Color.Gold);
        if (total > 0 && left == 0) { hud.centered(hud.height / 3, "Gagné !", 64, Color.White); }
    }
}
