// Un monde suivi depuis un autre programme : le reflet dit toujours la même chose que lui.
import audio;
import core;
import maths.space;
import platform.input;
import runtime.kinds;
import runtime.link;
import scene;

private method(World) shadowOf(w: World) {
    let s = newWorld(Input { });
    s.isShadow = true;
    s.fromText(w.toText());
    return s;
}

// Ce message, passé par du texte comme entre deux programmes.
private method(News) sent(n: News) { return fromJson<News>(toJson(n)); }

test "le reflet suit les objets qui arrivent, s'en vont et changent de porteur" {
    let w = newWorld(Input { });
    let a = w.add("A", vec(0, 0, 0));
    let b = w.add("B", vec(1, 0, 0));
    b.addChild("Enfant", vec(0, 1, 0)).add(Shape { form: Form.Sphere });
    let s = shadowOf(w);
    let there = Follower(w);
    let here = Follower(s);
    check(there.look(true).isEmpty());
    let same = () => { here.apply(sent(there.look(true))); return s.toText() == w.toText(); };
    w.add("C", vec(2, 0, 0)).addChild("Petit", vec(0, 0, 1));
    check(same());
    w.delete(b);
    check(same() && s.all().length == 3);
    w.put(w.find("Petit")!, a, null);
    check(same() && s.find("Petit")!.parent()?.name == "A");
    a.add(Light { });                               // un composant de plus, pendant le jeu
    check(same() && s.find("A")!.get<Light>() != null);
    w.sky.fog = 0.5;
    check(same() && s.sky.fog == 0.5);
    w.put(a, w.find("C"), 0);                       // il emporte ceux qu'il porte
    check(same());
    check(there.look(true).isEmpty());
}

test "le reflet suit aussi les composants de la scène elle-même" {
    let w = newWorld(Input { });
    w.add("A", vec(0, 0, 0));
    w.scene().add(AudioSource { volume: 0.5 });
    let s = shadowOf(w);
    let there = Follower(w);
    let here = Follower(s);
    let same = () => { here.apply(sent(there.look(true))); return s.toText() == w.toText(); };
    check(there.look(true).isEmpty() && s.scene().get<AudioSource>()!.volume == 0.5);
    w.scene().add(AudioSource { pitch: 2 });
    check(same() && s.scene().all().length == 2);
    w.scene().replace(0, null);
    check(same() && s.scene().get<AudioSource>()!.pitch == 2);
    // Ce que l'éditeur y règle arrive dans le jeu.
    let before = stateOf(s, s.scene(), true);
    s.scene().get<AudioSource>()!.pitch = 3;
    applyChange(w, there.find(0)!, changeOf(before, stateOf(s, s.scene(), true))!);
    check(w.scene().get<AudioSource>()!.pitch == 3);
    w.fromText("scene 1");
    check(same() && s.scene().all().length == 0 && s.all().length == 0);
}

test "une autre scène remplace tout, même avec les mêmes numéros" {
    let w = newWorld(Input { });
    w.add("A", vec(0, 0, 0));
    let s = shadowOf(w);
    let there = Follower(w);
    let here = Follower(s);
    let other = newWorld(Input { });
    other.add("Autre", vec(5, 0, 0)).add(Camera { });
    w.fromText(other.toText());
    here.apply(sent(there.look(true)));
    check(s.toText() == other.toText());
}

test "ce que l'éditeur ajoute au reflet arrive dans le jeu, sans confondre leurs numéros" {
    let w = newWorld(Input { });
    let a = w.add("A", vec(0, 0, 0));
    let s = shadowOf(w);
    let there = Follower(w);
    let here = Follower(s);
    s.find("A")!.addChild("De l'éditeur", vec(1, 0, 0));
    w.add("Du jeu", vec(3, 0, 0));                  // en même temps
    there.apply(sent(here.look(false)));
    check(a.children().map(e => e.name) == ["De l'éditeur"] && a.children()[0].id < 0);
    check(w.find("Du jeu") != null);
    // there.apply croit l'autre au courant de tout : ce que le jeu ajoute se demande donc avant.
}

test "un réglage ne change que ce qu'il touche" {
    let w = newWorld(Input { });
    let e = w.add("A", vec(0, 0, 0));
    e.add(Shape { });
    let light = e.add(Light { });
    e.add(Camera { });
    let s = shadowOf(w);
    let mine = s.find("A")!;
    let step = (act: () => void) => {
        let before = stateOf(s, mine, true);
        act();
        let c = changeOf(before, stateOf(s, mine, true));
        if (c != null) { applyChange(w, e, fromJson<Change>(toJson(c))); }
        return c;
    };
    check(step(() => { }) == null);
    e.position = vec(7, 0, 0);                      // le jeu le déplace pendant que l'on règle sa couleur
    step(() => { let d = s.dataOf(mine.all()[0]); d.fields()["tiling"] = Json.Double(4); mine.replace(0, s.read("Shape", d)); });
    check(e.get<Shape>()!.tiling == 4 && e.position.x == 7);
    check(e.get<Light>()! == light);                // les autres composants n'ont pas été refaits
    step(() => mine.replace(1, null));
    check(e.get<Light>() == null && e.all().length == 2);
    step(() => { mine.add(Model { file: "robot.glb" }); });
    check(e.get<Model>()!.file == "robot.glb");
    step(() => { mine.name = "B"; mine.scale = vec(2, 2, 2); });
    check(e.name == "B" && e.scale == vec(2, 2, 2) && e.position.x == 7);
    // Et l'état du jeu revient dans le reflet.
    setState(s, mine, fromJson<State>(toJson(stateOf(w, e, true))));
    check(s.toText() == w.toText());
}
