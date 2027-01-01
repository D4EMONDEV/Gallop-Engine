// Le monde, ses objets et leurs chocs, essayés sans fenêtre ni carte graphique.
import asset.files;
import core;
import maths.space;
import physics;
import platform.input;
import runtime.aim;
import runtime.kinds;
import scene;

private class Spin extends Component {
    var speed: double = 90;
    override method update(seconds: double) { entity().rotation.y += speed * seconds; }
}
private class FastSpin extends Spin { var boost: double = 2; }
private class Counter extends Component {
    var starts: int = 0;
    var steps: int = 0;
    override method start() { starts++; }
    override method update(seconds: double) { steps++; }
}

private class Teller extends Component {
    var count: int = -1;
    override method start() { count = world().every<Counter>().map(c => c.starts).length; }
    override method update(seconds: double) { let e = entity(); e.replace(e.all().indexOf(this)!, null); e.add(Counter { }); }
}

private method(World) emptyWorld() {
    let w = newWorld(Input { });
    w.know<Spin>("Spin");
    w.know<FastSpin>("FastSpin");
    w.know<Counter>("Counter");
    return w;
}

private method(World) ground() {
    let w = emptyWorld();
    let floor = w.add("Sol", vec(0, -0.5, 0));
    floor.scale = vec(20, 1, 20);
    floor.add(Collider { });
    return w;
}

private method(Entity) walker(w: World, place: Vec3) {
    let e = w.add("Joueur", place);
    e.add(CharacterController { });
    e.add(Camera { height: 0.7 });
    return e;
}

private method pass(w: World, seconds: double) { for (let i in 1..round(seconds * 60)) { w.update(1.0 / 60); } }
private method(bool) isNear(a: Vec3, b: Vec3) { return a.minus(b).length() < 1e-9; }

test "tout commence avant le premier pas" {
    let w = emptyWorld();
    let t = Teller { };
    let e = w.add("Score", vec(0, 0, 0));
    e.add(t);
    let c = w.add("Pièce", vec(0, 0, 0)).add(Counter { });
    w.begin();
    check(t.count == 1 && c.starts == 1 && c.steps == 0);
    w.update(0.1);
    check(c.starts == 1 && c.steps == 1);
    check(e.get<Teller>() == null && e.get<Counter>()!.steps == 0);         // retiré et ajouté pendant le pas
    w.update(0.1);
    check(e.get<Counter>()!.starts == 1 && e.get<Counter>()!.steps == 1);
}

test "les calculs de vecteurs" {
    check(vec(1, 2, 3).plus(vec(1, 1, 1)) == vec(2, 3, 4));
    check(vec(1, 0, 0).cross(vec(0, 1, 0)) == vec(0, 0, 1));
    check(vec(3, 4, 0).length() == 5);
    check(vec(0, 0, 0).unit() == vec(0, 0, 0));
    check(isNear(facing(0, 0), vec(0, 0, -1)));
    check(isNear(facing(90, 0), vec(-1, 0, 0)));        // un quart de tour vers la gauche
    check(isNear(facing(0, 90), vec(0, 1, 0)));
}

test "une caméra sait où se voit un point, et retrouve sa direction" {
    let c = Viewpoint { position: vec(1, 2, 3), yaw: 40, pitch: -20 };
    let p = vec(-6, 1, -9);
    let seen = c.onImage(p, 800, 600)!;
    check(isNear(c.toward(seen.x, seen.y, 800, 600), p.minus(c.position).unit()));
    check(c.onImage(c.position.minus(c.front()), 800, 600) == null);
}

test "une pose se défait" {
    let p = posed(vec(1, 2, 3), vec(20, 30, 40), vec(2, 3, 4));
    check(isNear(p.within(p.point(vec(0.5, -1, 2)))!, vec(0.5, -1, 2)));
    check(isNear(turnOf(p.right.unit(), p.up.unit(), p.back.unit()), vec(20, 30, 40)));
    check(posed(vec(0, 0, 0), Vec3 { }, vec(1, 0, 1)).within(vec(1, 1, 1)) == null);
}

test "un objet porté suit celui qui le porte" {
    let w = emptyWorld();
    let a = w.add("Bras", vec(10, 0, 0));
    a.rotation.y = 90;
    a.scale = vec(2, 2, 2);
    let b = a.addChild("Main", vec(1, 0, 0));
    check(isNear(b.worldPosition(), vec(10, 0, -2)));
    b.moveTo(vec(10, 5, 0));
    check(isNear(b.position, vec(0, 2.5, 0)));
    b.rotation = vec(10, 20, 30);
    let before = b.pose();
    w.put(b, null, null);
    b.poseAs(before);
    check(isNear(b.pose().point(vec(1, 2, 3)), before.point(vec(1, 2, 3))));
    w.put(b, a, null);
    b.poseAs(before);
    check(isNear(b.pose().point(vec(1, 2, 3)), before.point(vec(1, 2, 3))));
    check(b.isIn(a) && !a.isIn(b));
    check(w.all().map(e => e.name) == ["Bras", "Main"]);
    w.delete(a);
    check(w.all().length == 0);
}

test "un composant se retrouve par sa classe" {
    let w = emptyWorld();
    let e = w.add("Pièce", vec(0, 0, 0));
    e.add(FastSpin { speed: 180 });
    check(e.get<Spin>()!.speed == 180);
    check(e.get<Shape>() == null);
    check(w.kindOf(e.get<Spin>()!) == "FastSpin");      // sa vraie classe, et non celle dont elle hérite
    w.update(0.5);
    check(e.rotation.y == 90);
}

test "un composant commence une seule fois" {
    let w = emptyWorld();
    let c = w.add("Pièce", vec(0, 0, 0)).add(Counter { });
    pass(w, 0.1);
    check(c.starts == 1 && c.steps == 6);
}

test "un objet retiré disparaît du monde, avec ceux qu'il porte" {
    let w = ground();
    w.find("Sol")!.addChild("Caillou", vec(0, 1, 0));
    w.find("Sol")!.remove();
    w.update(0.01);
    check(w.find("Sol") == null);
    check(w.all().length == 0);
}

test "on tombe sur le sol, et l'on s'y arrête" {
    let w = ground();
    let e = walker(w, vec(0, 5, 0));
    pass(w, 3);
    check(abs(e.position.y - 0.9) < 0.002);
    check(e.get<CharacterController>()!.isOnGround());
}

test "même très rapide, on ne traverse pas le sol" {
    let w = ground();
    let e = walker(w, vec(0, 50, 0));
    e.get<CharacterController>()!.push(vec(0, -5000, 0));
    pass(w, 1);
    check(abs(e.position.y - 0.9) < 0.002);
}

test "un mur arrête, et l'on glisse le long" {
    let w = ground();
    let wall = w.add("Mur", vec(0, 1, -3));
    wall.scale = vec(20, 2, 1);
    wall.add(Collider { });
    let e = walker(w, vec(0, 0.9, 0));
    e.rotation.y = 30;                                  // de biais, vers la gauche
    w.input.setKey(119, 26, true, false);
    pass(w, 2);
    check(abs(e.position.z - (-2.5 + 0.3)) < 0.002);
    check(e.position.x < -1);
}

test "un saut lève d'un mètre, et l'on retombe" {
    let w = ground();
    let e = walker(w, vec(0, 0.9, 0));
    pass(w, 0.1);
    w.input.setKey(32, 44, true, false);
    w.update(1.0 / 60);
    w.input.setKey(32, 44, false, false);
    w.input.forget();                                   // l'image suivante
    var top = 0.0;
    for (let i in 1..60) { w.update(1.0 / 60); top = max(top, e.position.y); }
    check(top - 0.9 > 0.85 && top - 0.9 < 1.05);
    check(abs(e.position.y - 0.9) < 0.002);
}

test "une scène se garde et se relit" {
    let w = ground();
    w.sky.fog = 0.1;
    let e = w.add("Pièce", vec(1, 2, 3));
    e.add(Shape { form: Form.Sphere, color: Color.Gold });
    e.addChild("Reflet", vec(0, 1, 0)).add(Spin { speed: 45 });
    let text = w.toText();
    let other = emptyWorld();
    other.fromText(text);
    check(other.toText() == text);
    check(other.find("Reflet")!.get<Spin>()!.speed == 45);
    check(other.find("Reflet")!.parent()!.name == "Pièce");
    check(other.find("Reflet")!.id == 3 && other.freshId() == 4);
}

private method(string) refusal(text: string) { try { emptyWorld().fromText(text); return "rien"; } catch (e: EngineError) { return e.message; } }

test "une scène ne garde que ce qui a été réglé, et se corrige à la main" {
    let w = emptyWorld();
    let e = w.add("Pièce", vec(1, 2.5, -3));
    e.add(Shape { form: Form.Sphere, color: rgb(255, 200, 0) });
    e.add(Spin { });
    e.addChild("Reflet", vec(0, 0, 0)).rotation = vec(0, 90, 0);
    check(w.toText() == """
        scene 1
        sky { }

        entity 1 "Pièce" {
            position = 1, 2.5, -3

            Shape {
                form = Sphere
                color = #FFC800
            }
            Spin { }

            entity 2 "Reflet" { rotation = 0, 90, 0 }
        }

        """);
    w.fromText("scene 1\n// écrit à la main\nentity 7 \"Cube\" { Shape { tiling = 2 }; Spin { speed = 1.5 } }");
    check(w.find("Cube")!.id == 7 && w.find("Cube")!.get<Shape>()!.tiling == 2 && w.find("Cube")!.get<Spin>()!.speed == 1.5 && w.sky.fog == Sky { }.fog);
}

test "une scène qui ne se lit pas dit où, et pourquoi" {
    check(refusal("") == "cette scène ne se lit pas : il doit commencer par « scene 1 »");
    check(refusal("scene 999").contains("un moteur plus récent"));
    check(refusal("scene 1\nentity 1 \"A\" {\n").contains("ligne 2 : ce bloc n'est pas fermé"));
    check(refusal("scene 1\nentity 1 \"A\" {\n  Shape { tiling = Box }\n}").contains("ligne 3, Shape : « tiling »"));
    check(refusal("scene 1\nentity 1 \"A\" { position = 3 }").contains("ligne 2 : « position » est un point"));
    check(refusal("scene 1\nentity \"A\" { }").contains("il manque le numéro"));
    check(refusal("scene 1\nShape 3 { }").contains("ligne 2 : « Shape » n'est pas un objet"));
    check(refusal("scene 1\nentity 1 \"A\" { Rien { } }").contains("« Rien »"));
    var said = "";
    try { emptyWorld().know<Spin>("entity"); } catch (e: EngineError) { said = e.message; }
    check(said.contains("un mot des scènes"));
}

test "un objet se copie, avec d'autres numéros" {
    let w = emptyWorld();
    let e = w.add("Pièce", vec(1, 2, 3));
    e.addChild("Reflet", vec(0, 1, 0));
    let copy = w.fromText(w.textOf(e), null, null, true);
    check(copy.name == "Pièce" && copy.id != e.id);
    check(w.all().map(x => x.id) == [1, 2, 3, 4]);
}

test "un composant inconnu est nommé, ou gardé tel quel par l'éditeur" {
    let w = emptyWorld();
    w.add("Pièce", vec(0, 0, 0)).add(Spin { });
    let text = w.toText();
    var message = "";
    try { newWorld(Input { }).fromText(text); } catch (e: EngineError) { message = e.message; }
    check(message.contains("« Spin »"));
    let patient = newWorld(Input { });
    patient.foreign = (kind, data) => Unknown(kind, data, null);
    patient.fromText(text);
    check(patient.toText() == text);
}

// Une classe du jeu qui hérite d'une classe du moteur.
private class Gem extends Shape { var worth: int = 5; }

test "un composant inconnu qui hérite d'une forme en montre une" {
    let w = emptyWorld();
    w.know<Gem>("Gem");
    w.add("Rubis", vec(0, 0, -5)).add(Gem { form: Form.Sphere, color: Color.Red, worth: 50 });
    let text = w.toText();
    let other = newWorld(Input { });
    other.foreign = (kind, data) => Unknown(kind, data, fromJson<Shape>(data));
    other.foreignFresh = kind => w.dataOf(Gem { });
    other.fromText(text);
    let e = other.find("Rubis")!;
    check(e.all()[0] is Unknown && e.get<Shape>()!.form == Form.Sphere && other.every<Shape>().length == 1);
    check(abs(hit(e, vec(0, 0, 0), vec(0, 0, -1), Files { })! - 4.5) < 1e-9);
    check(other.toText() == text);
    // Ses données se copient avant de se changer.
    other.dataOf(e.all()[0]).fields()["worth"] = Json.Int(1);
    check(other.toText() == text);
}

test "un rayon touche ce qui est devant lui" {
    let w = newWorld(Input { });
    let v = Files { };
    let e = w.add("Cube", vec(0, 0, -5));
    e.add(Shape { });
    check(abs(hit(e, vec(0, 0, 0), vec(0, 0, -1), v)! - 4.5) < 1e-9);
    check(hit(e, vec(0, 0, 0), vec(0, 0, 1), v) == null);
    check(hit(e, vec(0.6, 0, 0), vec(0, 0, -1), v) == null);
    e.scale = vec(2, 1, 1);
    check(abs(hit(e, vec(0.6, 0, 0), vec(0, 0, -1), v)! - 4.5) < 1e-9);
    e.get<Shape>()!.form = Form.Sphere;
    e.scale = vec(1, 1, 1);
    check(hit(e, vec(0.49, 0.49, 0), vec(0, 0, -1), v) == null);
}

// --- Ce que le monde retient ---

private interface Loud { method(string) noise(); }
private class Bell extends Component implements Loud { var rings: int = 0; method(string) noise() { return "ding"; } override method update(seconds: double) { rings++; } }
private class Maker extends Component {
    override method update(seconds: double) {
        entity().add(Bell { });
        world().add("Né", vec(0, 0, 0)).add(Bell { });
        if (let e = world().find("Vieux")) { e.remove(); }
    }
}

test "le monde sait toujours où il en est, quoi que l'on ajoute, retire ou renomme" {
    let w = newWorld(Input { });
    let a = w.add("A", vec(0, 0, 0));
    let bell = a.add(Bell { });
    check(w.every<Bell>().length == 1 && w.every<Loud>()[0].noise() == "ding" && w.find("A") == a);
    a.name = "B";
    check(w.find("A") == null && w.find("B") == a);
    let old = w.add("Vieux", vec(0, 0, 0));
    old.addChild("Enfant", vec(0, 1, 0)).add(Bell { });
    check(w.every<Bell>().length == 2 && w.find("Enfant") != null);
    let made = w.add("M", vec(0, 0, 0)).add(Maker { });
    w.update(0.01);
    // Ce qui naît pendant un pas attend le suivant, et ce qui s'en va emporte ce qu'il porte.
    check(bell.rings == 1 && w.every<Bell>().length == 3 && w.every<Bell>().map(b => b.rings).sum() == 1);
    check(w.find("Vieux") == null && w.find("Enfant") == null && w.find("Né") != null);
    made.isActive = false;
    w.update(0.01);
    check(bell.rings == 2 && w.every<Bell>().length == 3);
    bell.isActive = false;
    check(w.every<Bell>().length == 2 && w.group<Bell>().length == 3);
    a.replace(0, null);
    check(w.group<Bell>().length == 2);
    w.delete(a);
    check(w.find("B") == null && !w.all().contains(a));
}

test "une pose retenue suit ce qui change" {
    let w = newWorld(Input { });
    let a = w.add("A", vec(1, 2, 3));
    let b = a.addChild("B", vec(0, 0, 1));
    check(b.pose().place == vec(1, 2, 4));
    a.rotation.y = 90;
    check(b.pose().place.minus(vec(2, 2, 3)).length() < 1e-9);
    a.rotation.y = 0;
    a.scale.z = 2;
    a.position.x = 5;
    check(b.pose().place == vec(5, 2, 5));
}

// Compte ce qui lui arrive plus tard.
private class Clock extends Component {
    var told: string = "";
    override method start() {
        after(0.5, () => { told += "b"; after(0, () => { told += "d"; }); });
        after(0.1, () => { told += "a"; });
        after(0.5, () => { told += "c"; });
    }
    method leaveSoon() { after(0.2, () => { entity().remove(); }); after(0.3, () => { told += "!"; }); }
}

test "after fait les choses plus tard, dans l'ordre, et rien si l'objet est parti" {
    let w = World(Input { });
    let e = w.add("Horloge", vec(0, 0, 0));
    let c = e.add(Clock { });
    let play = (seconds: double) => { for (let i in 1..round(seconds * 60)) { w.update(1.0 / 60); } };
    play(0.05);
    check(c.told == "");
    play(0.1);
    check(c.told == "a");
    play(0.3);
    check(c.told == "a");
    play(0.1);
    check(c.told == "abcd");
    c.isActive = false;                                         // il ne joue plus, mais ce qu'il a demandé arrive : de quoi se rallumer
    c.leaveSoon();
    play(0.25);
    check(w.find("Horloge") == null);
    play(0.5);
    check(c.told == "abcd");
}

test "changer de scène oublie ce qui attendait" {
    let w = World(Input { });
    w.know<Clock>("Clock");
    let c = w.add("Horloge", vec(0, 0, 0)).add(Clock { });
    w.begin();
    w.fromText(w.toText());
    w.update(1);
    check(c.told == "");
}

test "une caméra penchée penche ce que l'on voit, où qu'elle regarde" {
    let w = newWorld(Input { });
    let e = w.add("Caméra", vec(0, 2, 0));
    let c = e.add(Camera { });
    let isNear = (a: Vec3, b: Vec3) => a.distance(b) < 1e-6;
    for (let turn in [vec(0, 0, 0), vec(0, 0, 30), vec(0, 0, 90), vec(0, 0, 180), vec(20, 50, -40), vec(-60, 200, 135)]) {
        e.rotation = turn;
        let v = c.view();
        let p = e.pose();
        check(isNear(v.front(), p.back.unit().times(-1)) && isNear(v.up(), p.up.unit()) && isNear(v.right(), p.right.unit()));
    }
    e.rotation = vec(20, 50, 0);
    check(c.view().roll == 0);
}
