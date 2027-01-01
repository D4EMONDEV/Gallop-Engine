// Un stand de fête : dix boîtes, quatre balles.
import engine;

// Une boîte. Elle sonne quand on la bouscule, plus ou moins fort.
class Can extends Component {
    var isDown: bool = false;               // elle est tombée par terre

    override method touched(other: Entity) {
        let mine = entity().get<RigidBody>() ?? return;
        let speed = mine.velocity.minus(other.get<RigidBody>()?.velocity ?? vec(0, 0, 0)).length();
        if (speed > 0.6) { playSound("sons/boite.ogg", min(1, speed / 7)); }
    }
}

// Le sol du stand : une zone. Ce qui y entre est tombé.
class Ground extends Component {
    override method touched(other: Entity) { if (let c = other.get<Can>()) { c.isDown = true; } }
}

// Lance les balles : plus on tient la commande, plus elles partent fort.
class Thrower extends Component {
    var balls: int = 4;                     // combien de balles pour toute la partie
    var speed: double = 17;                 // celle de la balle la plus forte, en mètres par seconde
    private var force: double = 0;
    private var isWaiting: bool = false;    // la balle vole encore

    override method update(seconds: double) {
        if (balls == 0 || isWaiting) { return; }
        if (input().isDown("Lancer")) { force = min(1, force + seconds / 1.1); return; }
        if (force == 0) { return; }
        let camera = entity().get<Camera>()!;
        let way = camera.view().front();
        let ball = world().instantiate("objets/balle.prefab", camera.position().plus(way.times(0.7)));
        ball.get<RigidBody>()!.push(way.times(5 + (speed - 5) * force));
        playSound("sons/lancer.ogg", 0.4 + 0.6 * force);
        balls--;
        force = 0;
        isWaiting = true;
        after(1, () => { isWaiting = false; });
    }

    override method paint(hud: Hud) {
        let x = hud.width / 2;
        let y = hud.height / 2;
        hud.box(x - 2, y - 2, 4, 4, 2, rgb(255, 255, 255, 200));
        if (force > 0) {
            hud.box(x - 61, y + 40, 122, 12, 6, rgb(0, 0, 0, 130));
            hud.box(x - 59, y + 42, 118 * force, 8, 4, Color.Gold);
        }
    }
}

// Compte les boîtes tombées, et dit quand c'est fini.
class Score extends Component {
    var thrower: Thrower? = null;           // qui lance les balles
    let won: Signal = Signal { };           // toutes les boîtes sont par terre
    private var isOver: bool = false;
    private var isWon: bool = false;

    override method update(seconds: double) {
        if (input().wasPressed("Recommencer")) { again(); return; }
        if (isOver) { return; }
        let left = world().every<Can>().filter(c => !c.isDown).length;
        if (left == 0) {
            isOver = true;
            isWon = true;
            won.send();
            after(6, () => again());
        } else if (thrower?.balls == 0) {
            // La dernière balle roule peut-être encore.
            isOver = true;
            after(4, () => { if (world().every<Can>().all(c => c.isDown)) { isOver = false; } else { again(); } });
        }
    }
    private method again() { world().loadScene("scenes/stand.scene"); }

    override method paint(hud: Hud) {
        let cans = world().every<Can>();
        hud.box(16, 16, 196, 66, 8, rgb(0, 0, 0, 130));
        hud.text(28, 24, "Boîtes : ${cans.filter(c => c.isDown).length} / ${cans.length}", 18, Color.Gold);
        hud.text(28, 50, "Balles : ${thrower?.balls ?? 0}", 18, Color.White);
        if (isWon) { hud.centered(hud.height / 3, "Chamboulé !", 64, Color.White); }
    }
}
