// Les objets modèles et leurs exemplaires.
import maths.space;
import physics;
import platform.input;
import runtime.kinds;
import runtime.link;
import scene;

class Coin extends Component {
    var speed: double = 90;
    var value: int = 1;
}

private method(World) worldIn(folder: string) {
    let w = newWorld(Input { });
    w.know<Coin>("Coin");
    w.folder = folder;
    return w;
}

// Une pièce faite de deux objets, gardée comme modèle, et la scène où elle a été faite.
private method(World) coins(folder: string) {
    let w = worldIn(folder);
    w.add("Sol", vec(0, 0, 0)).add(Shape { });
    let e = w.add("Pièce", vec(1, 2, 3));
    e.scale = vec(1, 0.1, 1);
    e.add(Shape { form: Form.Cylinder });
    e.add(Coin { });
    e.addChild("Reflet", vec(0, 1, 0)).add(Light { });
    w.toTemplate(e, "objets/pièce.prefab");
    return w;
}

private method(World) again(w: World) {
    let other = worldIn(w.folder);
    other.fromText(w.toText());
    return other;
}

test "un objet devient un modèle, et son premier exemplaire" {
    let w = coins(createTempFolder()! + "/");
    let e = w.find("Pièce")!;
    check(e.template == "objets/pièce.prefab" && e.head() == e && !e.isPiece());
    check(e.position == vec(1, 2, 3) && e.scale == vec(1, 0.1, 1) && w.rankOf(e) == 1 && e.id == 2);
    check(e.children()[0].isPiece() && e.children()[0].head() == e);
    // La scène ne retient que son nom, sa place et son modèle.
    let text = w.toText();
    check(text.contains("objets/pièce.prefab") && !text.contains("Coin") && !text.contains("Light") && !text.contains("change") && !w.isDifferent(e));
}

test "un exemplaire réglé à part garde ses différences, et suit son modèle pour le reste" {
    let w = coins(createTempFolder()! + "/");
    let a = w.find("Pièce")!;
    let b = w.instantiate("objets/pièce.prefab", vec(5, 0, 0));
    b.name = "Riche";
    b.get<Coin>()!.value = 50;
    b.children()[0].position = vec(0, 2, 0);
    b.add(Collider { });
    b.addChild("Étiquette", vec(0, 3, 0)).add(Shape { });
    let text = w.toText();
    let ids = w.all().map(e => e.id);

    // On change le modèle, comme le ferait l'éditeur dans son onglet.
    let m = worldIn(w.folder);
    m.loadTemplate("objets/pièce.prefab");
    check(m.tops().length == 1 && m.all().length == 2 && m.find("Pièce")!.position == vec(0, 0, 0));
    let c = m.find("Pièce")!.get<Coin>()!;
    c.speed = 180;
    c.value = 2;
    m.find("Pièce")!.scale = vec(2, 0.2, 2);
    m.find("Reflet")!.position = vec(0, 9, 0);
    m.find("Reflet")!.name = "Lueur";
    m.find("Pièce")!.addChild("Ombre", vec(0, -1, 0));
    m.writeTemplate("objets/pièce.prefab");
    w.refresh();

    let x = w.find("Pièce")!;
    let y = w.find("Riche")!;
    check(x.get<Coin>()!.speed == 180 && x.get<Coin>()!.value == 2 && x.scale == vec(2, 0.2, 2));
    check(y.get<Coin>()!.speed == 180 && y.get<Coin>()!.value == 50 && y.scale == vec(2, 0.2, 2) && y.get<Collider>() != null);
    check(x.children().map(e => e.name) == ["Lueur", "Ombre"] && y.children().map(e => e.name) == ["Lueur", "Ombre", "Étiquette"]);
    check(x.children()[0].position.y == 9 && y.children()[0].position.y == 2);
    // Les objets d'avant ont toujours le même numéro.
    check(ids.all(id => w.find(id) != null) && x.id == a.id && y.id == b.id);
    // Et la scène relue ailleurs est la même.
    check(again(w).toText() == w.toText());
    check(again(w).all().map(e => e.id) == w.all().map(e => e.id));
    // Elle ne dit que ce qui est différent.
    check(text.contains("value = 50") && !text.contains("speed") && !text.contains("Light"));
}

test "effacer une pièce d'un exemplaire, ou en retirer un composant, est une différence" {
    let w = coins(createTempFolder()! + "/");
    let e = w.find("Pièce")!;
    w.delete(e.children()[0]);
    e.replace(0, null);
    let n = again(w).find("Pièce")!;
    check(n.children().length == 0 && n.all().length == 1 && n.get<Coin>() != null);
    let r = w.renew(e);
    check(r.children().length == 1 && r.all().length == 2 && r.id == e.id && r.position == vec(1, 2, 3) && w.rankOf(r) == 1);
}

test "un exemplaire apprend ses différences à son modèle" {
    let w = coins(createTempFolder()! + "/");
    let b = w.instantiate("objets/pièce.prefab", vec(5, 0, 0));
    b.name = "Riche";
    b.get<Coin>()!.value = 50;
    b.addChild("Étiquette", vec(0, 3, 0)).add(Shape { });
    w.delete(b.children()[0]);
    let taught = w.teach(b);
    check(taught.name == "Riche" && taught.id == b.id && taught.children().map(e => e.name) == ["Étiquette"]);
    let a = w.find("Pièce")!;
    check(a.get<Coin>()!.value == 50 && a.children().map(e => e.name) == ["Étiquette"] && a.position == vec(1, 2, 3));
    check(!w.toText().contains("change") && !w.toText().contains("gone"));
    // Détaché, il ne suit plus rien.
    w.detach(taught);
    check(taught.head() == null && taught.children()[0].head() == null && w.toText().contains("Coin"));
}

test "ce qu'un exemplaire a de différent se lit dans la scène" {
    let w = coins(createTempFolder()! + "/");
    let b = w.instantiate("objets/pièce.prefab", vec(5, 0, 0));
    b.get<Coin>()!.value = 50;
    b.scale = vec(2, 2, 2);
    b.add(Shape { tiling: 3 });                                         // une deuxième forme
    b.children()[0].get<Light>()!.intensity = 12;
    check(w.isDifferent(b) && w.textOf(b) == """
        copy ${b.id} "objets/pièce.prefab" {
            name = "Pièce"
            position = 5, 0, 0
            scale = 2, 2, 2
            ids = "3:${b.children()[0].id}"

            change "Coin" { value = 50 }
            Shape { tiling = 3 }

            piece 3 {
                change "Light" { intensity = 12 }
            }
        }

        """.replace("3:", "${b.children()[0].origin}:").replace("piece 3", "piece ${b.children()[0].origin}"));
    // Le modèle gagne un composant avant les autres : les changements retrouvent le leur.
    writeFile(w.folder + "objets/pièce.prefab", readFile(w.folder + "objets/pièce.prefab")!.replaceFirst("    Shape", "    Collider { }\n    Shape"));
    let c = again(w).find(b.id)!;
    check(c.get<Coin>()!.value == 50 && c.get<Collider>() != null && c.all().filter(p => p is Shape).length == 2);
}

test "un modèle se sert d'un autre, et jamais de lui-même" {
    let w = coins(createTempFolder()! + "/");
    let chest = w.add("Coffre", vec(9, 0, 0));
    chest.add(Shape { });
    let inside = w.copyOf("objets/pièce.prefab", vec(0, 1, 0), chest);
    inside.get<Coin>()!.value = 7;
    w.toTemplate(chest, "objets/coffre.prefab");
    let c = w.find("Coffre")!;
    let p = c.children()[0];
    check(p.template == "objets/pièce.prefab" && p.head() == c && p.isPiece() && p.children()[0].head() == c);
    check(readFile(w.folder + "objets/coffre.prefab")!.contains("objets/pièce.prefab"));
    p.children()[0].get<Light>()!.intensity = 12;
    check(again(w).find("Coffre")!.children()[0].children()[0].get<Light>()!.intensity == 12);

    // Changer la pièce change celle du coffre, sauf sa valeur.
    let m = worldIn(w.folder);
    m.loadTemplate("objets/pièce.prefab");
    m.find("Pièce")!.get<Coin>()!.speed = 5;
    m.find("Pièce")!.get<Coin>()!.value = 3;
    m.writeTemplate("objets/pièce.prefab");
    w.refresh();
    let k = w.find("Coffre")!.children()[0].get<Coin>()!;
    check(k.speed == 5 && k.value == 7);
    check(w.isMadeOf("objets/coffre.prefab", "objets/pièce.prefab") && !w.isMadeOf("objets/pièce.prefab", "objets/coffre.prefab") && w.isMadeOf("objets/pièce.prefab", "objets/pièce.prefab"));

    // Un modèle qui se contiendrait lui-même se dit, sans tourner en rond.
    let bad = worldIn(w.folder);
    writeFile(w.folder + "objets/pièce.prefab", readFile(w.folder + "objets/coffre.prefab")!.replace("objets/pièce.prefab", "objets/coffre.prefab"));
    bad.fromText(w.toText());
    check(bad.problems.any(p => p.contains("se contient lui-même")));
}

test "sans son modèle, un exemplaire ne perd rien" {
    let w = coins(createTempFolder()! + "/");
    w.find("Pièce")!.get<Coin>()!.value = 50;
    let text = w.toText();
    moveFile(w.folder + "objets/pièce.prefab", w.folder + "ailleurs.prefab");
    let other = worldIn(w.folder);
    other.fromText(text);
    check(other.problems == ["le modèle « objets/pièce.prefab » manque"]);
    let e = other.find("Pièce")!;
    check(e.lost != null && e.all().length == 0);
    e.position = vec(7, 7, 7);
    let kept = other.toText();
    moveFile(w.folder + "ailleurs.prefab", w.folder + "objets/pièce.prefab");
    let back = worldIn(w.folder);
    back.fromText(kept);
    check(back.find("Pièce")!.get<Coin>()!.value == 50 && back.find("Pièce")!.position == vec(7, 7, 7) && back.find("Reflet") != null);
    // Le modèle n'est pas lisible.
    writeFile(w.folder + "objets/pièce.prefab", "prefab 1\nentity 1 { rien");
    let last = worldIn(w.folder);
    last.fromText(text);
    check(last.problems.length == 1 && last.problems[0].contains("ne se lit pas"));
}

test "l'éditeur reçoit entiers les exemplaires qu'un jeu crée" {
    let w = coins(createTempFolder()! + "/");
    let mirror = worldIn("/nulle/part/");
    mirror.fromText("scene 1");
    let mine = Follower(w);
    let theirs = Follower(mirror);
    w.instantiate("objets/pièce.prefab", vec(5, 0, 0)).name = "Riche";
    theirs.apply(mine.look(true));
    check(mirror.find("Riche")!.get<Coin>() != null && mirror.find("Riche")!.children().length == 1 && mirror.problems.length == 0);
}

// Compte ceux qui existent encore.
class Mark {
    static var left: int = 0;
    constructor() { Mark.left++; }
    destructor() { Mark.left--; }
}
class Counted extends Component { private var mark: Mark = Mark(); }

test "un monde qui s'en va emporte ses modèles, même l'un dans l'autre" {
    let folder = createTempFolder()! + "/";
    let make = () => {
        let w = worldIn(folder);
        w.know<Counted>("Counted");
        let e = w.add("Petit", vec(0, 0, 0));
        e.add(Counted { });
        let big = w.add("Grand", vec(0, 0, 0));
        w.put(w.toTemplate(e, "objets/petit.prefab"), big, null);
        w.toTemplate(big, "objets/grand.prefab");
        let other = worldIn(folder);
        other.know<Counted>("Counted");
        other.fromText(w.toText());
        check(other.every<Counted>().length == 1 && other.instantiate("objets/grand.prefab", vec(1, 0, 0)).children().length == 1);
    };
    make();
    check(Mark.left == 0);
}
