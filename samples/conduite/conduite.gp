// Un terrain pour conduire : un tremplin, un pont, des bosses, des caisses et un gros ballon.
import engine;

// Une caméra qui suit une voiture, derrière elle et un peu plus haut.
class Follow extends Component {
    var car: VehicleController? = null;     // celle qu'elle suit
    var distance: double = 7;               // en mètres, derrière elle
    var height: double = 2.6;               // en mètres, au-dessus d'elle
    var speed: double = 5;                  // de 1 à 20 : plus c'est fort, plus vite elle se remet derrière
    private var yaw: double? = null;

    override method update(seconds: double) {
        let e = car?.entity() ?? return;
        let back = e.pose().back;
        let want = degrees(atan2(back.x, back.z));
        let from = yaw ?? want;
        let now = from + shortAngle(want - from) * (1 - exp(-speed * seconds));
        yaw = now;
        let above = e.worldPosition().plus(vec(0, height, 0));
        let way = facing(now, 0).times(-1);
        // Un mur derrière la voiture : elle se rapproche.
        let far = max(1, (world().ray(above, way, distance + 0.5)?.distance ?? distance + 0.5) - 0.5);
        entity().position = above.plus(way.times(far));
        entity().rotation = vec(-degrees(atan2(height - 1, far)), now, 0);
    }
}

// La vitesse, en bas de l'écran ; et de quoi tout recommencer.
class Dashboard extends Component {
    var car: VehicleController? = null;     // celle que l'on conduit

    override method update(seconds: double) {
        if (input().wasPressed("Recommencer")) { world().loadScene("scenes/terrain.scene"); }
    }

    override method paint(hud: Hud) {
        let speed = round(abs(car?.speed() ?? 0) * 3.6);
        hud.box(hud.width - 156, hud.height - 76, 140, 60, 8, rgb(0, 0, 0, 130));
        hud.text(hud.width - 142, hud.height - 66, "${speed}", 34, Color.White);
        hud.text(hud.width - 66, hud.height - 52, "km/h", 16, Color.Gold);
    }
}
