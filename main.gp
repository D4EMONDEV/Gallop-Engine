// La première salle : un parcours de sauts, avec des pièces à ramasser.
//
//     gallop run                       jouer
//     gallop run -- --photo vue.png    une image, sans ouvrir de fenêtre
//     gallop run -- --mesure 10000     la vitesse, avec autant de cubes en plus
//     gallop run -- --garde salle.json écrire la scène dans un fichier
import engine;
import screen;
import world;
import vectors;

// Tourne sur lui-même.
class Spin extends Component {
    var speed: double = 90;                 // en degrés par seconde
    override method(string) kind() { return "Spin"; }
    override method update(seconds: double) { entity().turn.y += speed * seconds; }
}

// Une pièce : elle disparaît quand le joueur la touche.
class Coin extends Component {
    override method(string) kind() { return "Coin"; }
    override method update(seconds: double) {
        let player = world().find("Joueur") ?? return;
        if (player.place.minus(entity().place).length() < 1.1) { entity().remove(); }
    }
}

// Qui tombe dans le vide revient au départ.
class Return extends Component {
    var from: Vec3 = Vec3 { };
    override method(string) kind() { return "Return"; }
    override method update(seconds: double) {
        let me = entity();
        if (me.place.y > -20) { return; }
        me.place = from;
        if (let w = me.get<Walker>()) { w.velocity = Vec3 { }; }
    }
}

method block(w: World, name: string, place: Vec3, size: Vec3, color: Color, grid: double) {
    let e = w.add(name, place);
    e.add(Shape { size: size, color: color, grid: grid });
    e.add(Solid { size: size });
}

method coin(w: World, place: Vec3) {
    let e = w.add("Pièce", place);
    e.turn.z = 45;
    e.add(Shape { size: vec(0.35, 0.35, 0.35), color: Color.Gold });
    e.add(Spin { speed: 140 });
    e.add(Coin { });
}

method firstRoom(w: World) {
    let stone = rgb(206, 200, 188);
    let brick = rgb(186, 108, 82);
    let wood = rgb(160, 118, 76);
    block(w, "Sol", vec(0, -0.5, 0), vec(30, 1, 30), stone, 0.35);
    block(w, "Mur du fond", vec(0, 1.5, -15.25), vec(31, 5, 0.5), brick, 0.25);
    block(w, "Mur de gauche", vec(-15.25, 1.5, 0), vec(0.5, 5, 30), brick, 0.25);
    block(w, "Mur de droite", vec(15.25, 1.5, 0), vec(0.5, 5, 30), brick, 0.25);
    for (let i in 0..5) {                                   // les marches, de plus en plus hautes
        let y = 0.7 * (i + 1);
        block(w, "Marche ${i + 1}", vec(-8 + i * 2.6, y / 2, -6 - (i % 2) * 2), vec(1.8, y, 1.8), wood, 0.2);
        coin(w, vec(-8 + i * 2.6, y + 0.7, -6 - (i % 2) * 2));
    }
    block(w, "Balcon", vec(10, 3.9, -10), vec(6, 0.4, 6), rgb(120, 150, 130), 0.3);
    for (let x in [8.0, 10.0, 12.0]) { coin(w, vec(x, 4.8, -11)); }
    for (let i in 0..2) {
        let ball = w.add("Boule", vec(-9 + i * 2.2, 0.8, 1 - i));
        ball.add(Shape { form: Form.Ball, size: vec(1.6, 1.6, 1.6), color: [Color.Red, Color.LightBlue, Color.White][i] });
        ball.add(Solid { size: vec(1.2, 1.6, 1.2) });
    }
    let start = vec(0, 1, 9);
    let me = w.add("Joueur", start);
    me.add(Walker { });
    me.add(Eye { height: 0.7 });
    me.add(Return { from: start });
}

method know(w: World) {
    w.know("Spin", d => fromJson<Spin>(d));
    w.know("Coin", d => fromJson<Coin>(d));
    w.know("Return", d => fromJson<Return>(d));
}

method(int) main(args: string[]) {
    let option = if (args.length > 0) args[0] else "";
    let value = if (args.length > 1) args[1] else "";
    try {
        let game = Game("Première salle", 1280, 720, option != "");
        let w = game.world;
        know(w);
        firstRoom(w);
        match (option) {
            "" => play(game);
            "--photo" => { game.advance(0.5); game.photo(if (value == "") "apercu.png" else value); }
            "--garde" => w.save(if (value == "") "salle.json" else value);
            "--mesure" => {
                let more = value.toInt() ?? 0;
                for (let i in 0..<more) {
                    let e = w.add("Cube", vec(i % 100 * 0.3 - 15, 6 + i / 10000 * 0.5, i / 100 % 100 * 0.3 - 15));
                    e.add(Shape { size: vec(0.2, 0.2, 0.2), color: rgb(i % 256, 120, 200) });
                    e.add(Spin { });
                }
                println("${game.cardName()}, ${more} cubes de plus : ${game.measure(200)} ms par image");
            }
            else => { eprintln("Je ne connais que --photo, --mesure et --garde."); return 1; }
        }
    } catch (e: EngineError) {
        eprintln(e.message);
        return 1;
    }
    return 0;
}

method play(game: Game) {
    let w = game.world;
    let total = w.every<Coin>().length;
    var last = -1;
    game.run(() => {
        let found = total - w.every<Coin>().length;
        if (found != last) {
            last = found;
            game.rename(if (found == total) "Première salle : gagné !" else "Première salle : ${found} pièces sur ${total}");
        }
    });
}

test "la première salle se garde et se relit" {
    let w = World(Input { });
    know(w);
    firstRoom(w);
    let other = World(Input { });
    know(other);
    other.fromText(w.toText());
    check(other.toText() == w.toText());
    check(other.every<Coin>().length == 9);
}

test "marcher sur une pièce la ramasse" {
    let w = World(Input { });
    know(w);
    firstRoom(w);
    w.find("Joueur")!.place = w.find("Pièce")!.place;
    w.update(1.0 / 60);
    check(w.every<Coin>().length == 8);
}

test "tomber dans le vide ramène au départ" {
    let w = World(Input { });
    know(w);
    firstRoom(w);
    let me = w.find("Joueur")!;
    me.place = vec(0, -30, 60);
    w.update(1.0 / 60);
    check(me.place.y > 0 && me.place.z == 9);
}
