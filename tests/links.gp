// Ce qui relie les objets : un composant qui en désigne un autre, les signaux, et une scène dans une scène.
import audio;
import blocks;
import core;
import links;
import maths.space;
import physics;
import platform.input;
import runtime.kinds;
import runtime.link;
import scene;
import signals;

class Door extends Component {
    var speed: double = 2;
    let opened: Signal = Signal { };
    let pushed: SignalOf<int> = SignalOf<int> { };
    var isOpen: bool = false;
    method open() { isOpen = true; opened.send(); }
    method slam() { entity().remove(); opened.send(); }
}
class Alarm extends Component {
    var door: Door? = null;
    var target: Entity? = null;
    let doors: Door[] = [];
    let places: Entity[] = [];
    var rings: int = 0;
    var total: int = 0;
    override method start() { door?.opened.connect(() => ring()); }
    method ring() { rings++; if (entity().name == "") { total = -1; } }
    method add(n: int) { total += n; }
}

private method(World) house(folder: string) {
    let w = newWorld(Input { });
    w.know<Door>("Door");
    w.signal<Door>("opened", p => p.opened);
    w.signal<Door>("pushed", p => p.pushed);
    w.act<Door>("open", p => p.open());
    w.know<Alarm>("Alarm");
    w.link<Alarm, Door>("door", p => p.door, (p, x) => { p.door = x; });
    w.linkEntity<Alarm>("target", p => p.target, (p, x) => { p.target = x; });
    w.links<Alarm, Door>("doors", p => p.doors);
    w.linkEntities<Alarm>("places", p => p.places);
    w.act<Alarm>("ring", p => p.ring());
    w.act<Alarm, int>("add", (p, n) => p.add(n));
    w.folder = folder;
    return w;
}
private method(World) house() { return house(""); }

// L'éditeur, lui, n'a pas ces classes.
private method(World) strange(folder: string) {
    let w = newWorld(Input { });
    w.folder = folder;
    w.foreign = (kind, data) => Unknown(kind, data, null);
    let knows = house();
    w.foreignFresh = kind => { let k = knows.known().find(k => k.name == kind); return if (k == null) null else knows.dataOf(k.make()); };
    return w;
}

private let SCENE = """
    scene 1
    sky { }

    entity 1 "Alarme" {
        Alarm {
            doors = [
                {
                    entity = 2
                },
                {
                    entity = 3
                },
            ]

            door { entity = 2 }
            target { entity = 3 }
        }
    }

    entity 2 "Porte" {
        position = 1, 0, 0
        Door { }
    }

    entity 3 "Porte du fond" {
        position = 2, 0, 0

        Door {
            opened {
                calls = ["1 Alarm.ring", "2 Door.open"]
            }
            pushed {
                calls = ["1 Alarm.add"]
            }
        }
    }

    """;

private method(World) read(text: string) { let w = house(); w.fromText(text); return w; }
private method step(w: World) { w.update(1 / 60.0); }
private method(Alarm) alarm(w: World, name: string) { return w.find(name)!.get<Alarm>()!; }
private method(Door) door(w: World, name: string) { return w.find(name)!.get<Door>()!; }

test "une scène dit quel objet un composant désigne" {
    let w = read(SCENE);
    let a = alarm(w, "Alarme");
    check(a.door == door(w, "Porte") && a.target == w.find("Porte du fond") && a.doors.length == 2 && a.doors[1] == door(w, "Porte du fond") && a.places.length == 0);
    // Elle se réécrit pareille, sans rien dire de ce que contient l'autre objet ; et ces champs n'ont pas été vidés pour cela.
    check(read(w.toText()).toText() == w.toText() && w.toText().contains("door { entity = 2 }") && !w.toText().contains("speed"));
    check(a.door != null && a.doors.length == 2);
    // L'éditeur, qui ne connaît pas ces classes, garde tout.
    let e = strange("");
    e.fromText(w.toText());
    check(e.toText() == w.toText());
}

test "ce que l'on désigne devient null quand il s'en va" {
    let w = read(SCENE);
    let a = alarm(w, "Alarme");
    step(w);
    w.find("Porte")!.remove();
    step(w);
    check(a.door == null && a.doors.length == 1 && a.target != null);
    w.find("Porte du fond")!.remove();
    step(w);
    check(a.target == null && a.doors.length == 0);
}

test "un numéro que personne ne porte n'empêche pas de jouer, et la scène le garde" {
    let w = read("scene 1\nentity 1 \"Alarme\" { Alarm { door { entity = 9 } } }");
    step(w);
    check(alarm(w, "Alarme").door == null && w.toText().contains("door { entity = 9 }"));
    // De même si l'objet n'a pas ce composant.
    let v = read("scene 1\nentity 1 \"Alarme\" { Alarm { door { entity = 1 } } }");
    step(v);
    check(alarm(v, "Alarme").door == null && v.toText().contains("door { entity = 1 }"));
    try { read("scene 1\nentity 1 \"Alarme\" {\n    Alarm { door = 3 }\n}"); check(false); } catch (e: EngineError) { check(e.message.contains("ligne 3, Alarm : « door » désigne un objet")); }
}

test "deux composants qui se désignent l'un l'autre s'écrivent, et s'en vont" {
    let w = read(SCENE);
    w.fromText("scene 1\nentity 1 \"Un\" { Alarm { target { entity = 2 } } }\nentity 2 \"Deux\" { Alarm { target { entity = 1 } } }");
    check(w.toText().contains("target { entity = 1 }") && w.toText().contains("target { entity = 2 }"));
    let one = alarm(w, "Un");
    w.fromText("scene 1");
    check(one.target == null);
}

test "un signal prévient ceux qui s'y sont branchés" {
    let w = read(SCENE);
    let d = door(w, "Porte");
    d.open();
    let a = alarm(w, "Alarme");
    check(a.rings == 0);                        // rien n'a commencé : elle ne s'est pas encore branchée
    step(w);
    d.open();
    d.open();
    check(a.rings == 2);
    d.opened.disconnect(a);
    d.open();
    check(a.rings == 2);
    var heard = "";
    d.pushed.connect(n => { heard += "a${n}"; });
    d.pushed.connect(n => { heard += "b${n}"; if (n == 1) { d.pushed.connect(m => { heard += "c${m}"; }); } });
    d.pushed.send(1);
    check(heard == "a1b1");                     // qui se branche pendant l'envoi attend le suivant
    d.pushed.send(2);
    check(heard == "a1b1a2b2c2");
}

test "qui s'en va ne se fait plus prévenir, et peut prévenir une dernière fois" {
    let w = read(SCENE);
    step(w);
    let a = alarm(w, "Alarme");
    let d = door(w, "Porte");
    d.slam();
    check(a.rings == 1);
    step(w);
    check(a.door == null);
    let v = read(SCENE);
    step(v);
    let b = alarm(v, "Alarme");
    v.find("Alarme")!.remove();
    door(v, "Porte").open();
    step(v);
    door(v, "Porte").open();
    check(b.rings == 0);
}

test "un signal branché dans la scène appelle une méthode, avec ce qu'il apporte" {
    let w = read(SCENE);
    let a = alarm(w, "Alarme");
    let back = door(w, "Porte du fond");
    back.open();
    check(a.rings == 1 && door(w, "Porte").isOpen);
    back.pushed.send(5);
    back.pushed.send(2);
    check(a.total == 7);
    // Une méthode qui n'existe plus se dit une fois, sans rien arrêter.
    let said: string[] = [];
    let v = read("scene 1\nentity 1 \"A\" { Door { opened { calls = [\"1 Door.close\", \"1 Alarm.ring\", \"8 Door.open\", \"n'importe quoi\"] } } }");
    v.hear = s => said.push(s);
    door(v, "A").open();
    door(v, "A").open();
    check(said.length == 2 && said[0].contains("Door n'a pas de méthode close") && said[1].contains("« A » n'a pas de Alarm"));
}

test "un signal fait jouer un son" {
    let w = read("scene 1\nentity 1 \"A\" { Door { opened { calls = [\"2 AudioSource.play\"] } } }\nentity 2 \"Fanfare\" { AudioSource { isOn = false } }");
    door(w, "A").open();
    let a = w.find("Fanfare")!.get<AudioSource>()!;
    check(a.isOn && a.starts() == 1);
}

test "une copie désigne ses propres objets, et garde les autres" {
    for (let isKnown in [true, false]) {
        let w = if (isKnown) house() else strange("");
        w.fromText("""
            scene 1
            entity 1 "Maison" {
                entity 2 "Porte" { Door { opened { calls = ["3 Alarm.ring", "5 Alarm.ring"] } } }
                entity 3 "Alarme" { Alarm { door { entity = 2 }; target { entity = 5 }; places = [{ entity = 2 }, { entity = 5 }] } }
            }
            entity 5 "Dehors" { Alarm { } }
            """);
        let c = w.fromText(w.textOf(w.find("Maison")!), null, null, true);
        check(c.id == 6 && c.children().map(e => e.id) == [7, 8]);
        let data = w.dataOf(c.children()[1].all()[0]);
        check(refIn(data["door"]) == 7 && refIn(data["target"]) == 5 && data["places"].items().map(x => refIn(x)!) == [7, 5]);
        check(w.dataOf(c.children()[0].all()[0])["opened"]["calls"].items().map(x => x.text()!) == ["8 Alarm.ring", "5 Alarm.ring"]);
    }
}

test "chaque exemplaire d'un modèle désigne ses propres objets" {
    for (let isKnown in [true, false]) {
        let folder = createTempFolder()! + "/";
        let w = if (isKnown) house(folder) else strange(folder);
        w.fromText("""
            scene 1
            entity 1 "Maison" {
                entity 2 "Porte" { Door { opened { calls = ["3 Alarm.ring"] } } }
                entity 3 "Alarme" { Alarm { door { entity = 2 }; target { entity = 5 } } }
            }
            entity 5 "Dehors" { Alarm { places = [{ entity = 3 }] } }
            """);
        let e = w.toTemplate(w.find("Maison")!, "objets/maison.prefab");
        // Ses objets gardent leurs numéros : qui les désignait les désigne encore.
        check(e.id == 1 && e.children().map(c => c.id) == [2, 3] && refIn(w.dataOf(w.find("Dehors")!.all()[0])["places"].items()[0]) == 3);
        // Ce qui est hors du modèle reste à l'exemplaire, et n'est pas dans le fichier.
        let file = readFile(folder + "objets/maison.prefab")!;
        check(file.contains("door { entity = 2 }") && !file.contains("target"));
        check(refIn(w.dataOf(e.children()[1].all()[0])["target"]) == 5 && w.toText().contains("change \"Alarm\"") && !w.toText().contains("door"));
        // Un autre exemplaire.
        let b = w.instantiate("objets/maison.prefab", vec(5, 0, 0));
        let data = w.dataOf(b.children()[1].all()[0]);
        check(refIn(data["door"]) == b.children()[0].id && data["target"] is Null && !w.isDifferent(b));
        check(w.dataOf(b.children()[0].all()[0])["opened"]["calls"].items()[0].text() == "${b.children()[1].id} Alarm.ring");
        // La scène se relit pareille ; et dans ce que montre l'éditeur du modèle, rien n'est différent.
        let text = w.toText();
        w.fromText(text);
        check(w.toText() == text);
        check(refIn(w.originalParts(w.find(b.children()[1].id)!)[0].data["door"]) == b.children()[0].id);
        // Une copie d'un exemplaire.
        let c = w.fromText(w.textOf(w.find(1)!), null, null, true);
        let own = w.dataOf(c.children()[1].all()[0]);
        check(refIn(own["door"]) == c.children()[0].id && refIn(own["target"]) == 5 && c.children()[0].id > b.children()[1].id);
    }
}

test "donner au modèle ne perd pas ce que l'exemplaire désigne ailleurs" {
    for (let isKnown in [true, false]) {
        let folder = createTempFolder()! + "/";
        let w = if (isKnown) house(folder) else strange(folder);
        w.fromText("scene 1\nentity 1 \"Maison\" { entity 2 \"Alarme\" { Alarm { } } }\nentity 5 \"Dehors\" { Alarm { target { entity = 2 } } }");
        w.toTemplate(w.find(1)!, "objets/maison.prefab");
        let other = w.instantiate("objets/maison.prefab", vec(5, 0, 0)).id;
        // Une porte de plus, que l'alarme désigne ; et un objet qui n'est pas du modèle.
        w.fromText("entity 20 \"Porte\" { Door { opened { calls = [\"2 Alarm.ring\", \"5 Alarm.ring\"] } } }", w.find(1)!, null, false);
        let a = w.find(2)!;
        a.replace(0, w.read("Alarm", parseBlocks("rings = 4; door { entity = 20 }; target { entity = 5 }").data()));
        w.teach(w.find(1)!);
        let file = readFile(folder + "objets/maison.prefab")!;
        check(file.contains("rings = 4") && file.contains("door { entity = 3 }") && file.contains("calls = [\"2 Alarm.ring\"]") && !file.contains("target"));
        let mine = w.dataOf(w.find(2)!.all()[0]);
        check(refIn(mine["door"]) == 20 && refIn(mine["target"]) == 5 && refIn(w.dataOf(w.find(5)!.all()[0])["target"]) == 2);
        check(w.dataOf(w.find(20)!.all()[0])["opened"]["calls"].items().length == 2);
        let b = w.find(other)!;
        check(b.children().length == 2 && refIn(w.dataOf(b.children()[0].all()[0])["door"]) == b.children()[1].id);
    }
}

test "régler un composant pendant le jeu ne débranche personne" {
    let w = read(SCENE);
    step(w);
    let e = w.find("Porte")!;
    let old = e.get<Door>()!;
    applyChange(w, e, Change { id: e.id, parts: [PartChange.Set(0, PartState { kind: "Door", data: parseJson("{\"speed\": 7}") })] });
    let new = e.get<Door>()!;
    let a = alarm(w, "Alarme");
    check(new != old && new.speed == 7 && a.door == new && a.doors[0] == new);
    new.open();
    check(a.rings == 1);
    // L'alarme elle-même : la nouvelle se branche, et l'ancienne n'écoute plus.
    applyChange(w, w.find("Alarme")!, Change { id: 1, parts: [PartChange.Set(0, PartState { kind: "Alarm", data: w.dataOf(a) })] });
    step(w);
    new.open();
    check(alarm(w, "Alarme").rings == 2 && a.rings == 1);
}

test "ranger un objet pendant le jeu, et qui le désigne le désigne encore" {
    let w = read(SCENE);
    let editor = strange("");
    editor.fromText(SCENE);
    let mine = Follower(editor);
    let game = Follower(w);
    step(w);
    editor.put(editor.find("Porte")!, editor.find("Porte du fond"), null);
    game.apply(mine.look(false));
    let a = alarm(w, "Alarme");
    check(w.find("Porte")!.parent()?.name == "Porte du fond" && a.door == door(w, "Porte") && a.target == w.find("Porte du fond"));
}

test "un nouvel objet ne prend pas le numéro d'un absent que l'on désigne encore" {
    for (let text in ["Alarm { door { entity = 40 } }", "Alarm { doors = [{ entity = 3 }, { entity = 40 }] }", "Door { opened { calls = [\"40 Alarm.ring\", \"3 Alarm.ring\"] } }"]) {
        check(read("scene 1\nentity 1 \"A\" { ${text} }").add("Neuf", vec(0, 0, 0)).id == 41);
    }
}

test "ce que l'on demande pour plus tard s'en va avec l'objet qui le porte" {
    let w = read("scene 1\nentity 1 \"Maison\" { entity 2 \"Alarme\" { Alarm { } } }");
    let a = alarm(w, "Alarme");
    a.after(0.1, () => a.ring());
    w.find("Maison")!.remove();
    for (let i in 1..20) { step(w); }
    check(a.rings == 0 && !a.isThere());
}

test "une zone dit qui y entre et qui en sort" {
    let w = read("""
        scene 1
        entity 1 "Zone" { scale = 2, 2, 2; Trigger { entered { calls = ["2 Alarm.ring"] }; exited { calls = ["2 Alarm.ring"] } } }
        entity 2 "Alarme" { Alarm { } }
        entity 3 "Balle" { position = 0, 3, 0; Shape { form = Sphere }; RigidBody { } }
        """);
    let names: string[] = [];
    w.find("Zone")!.get<Trigger>()!.entered.connect(e => names.push(e.name));
    for (let i in 1..40) { step(w); }
    check(names == ["Balle"] && alarm(w, "Alarme").rings == 1);
    for (let i in 1..60) { step(w); }
    check(alarm(w, "Alarme").rings == 2);
}

// --- Une scène dans une scène ---

private method(string) town() {
    let folder = createTempFolder()! + "/";
    createFolder(folder + "scenes");
    writeFile(folder + "scenes/rue.scene", """
        scene 1
        sky { sunHeight = 5 }
        entity 1 "Porte" { position = 1, 0, 0; Door { opened { calls = ["2 Alarm.ring"] } } }
        entity 2 "Alarme" { position = 2, 0, 0; Alarm { door { entity = 1 } } }
        """);
    return folder;
}

test "une scène se pose dans une autre, autant de fois que l'on veut" {
    let w = house(town());
    let a = w.instantiate("scenes/rue.scene", vec(10, 0, 0));
    let b = w.instantiate("scenes/rue.scene", vec(20, 0, 0));
    check(a.name == "rue" && a.children().map(e => e.name) == ["Porte", "Alarme"] && a.children()[1].worldPosition() == vec(12, 0, 0));
    check(w.sky == Sky { });                    // son ciel ne compte pas
    step(w);
    b.children()[0].get<Door>()!.open();
    check(b.children()[1].get<Alarm>()!.rings == 2 && a.children()[1].get<Alarm>()!.rings == 0);       // par le code et par la scène
    b.children()[1].get<Alarm>()!.rings = 0;
    // Un seul bloc par exemplaire, et il se relit.
    let text = w.toText();
    check(text.contains("\"scenes/rue.scene\"") && !text.contains("Alarm") && parseBlocks(text).every("copy").length == 2);
    let v = house(w.folder);
    v.fromText(text);
    check(v.toText() == text && v.all().length == 6);
}

test "une scène posée se règle à part, et peut apprendre ses réglages à l'originale" {
    let w = house(town());
    w.instantiate("scenes/rue.scene", vec(10, 0, 0));
    let b = w.instantiate("scenes/rue.scene", vec(20, 0, 0));
    b.children()[0].get<Door>()!.speed = 9;
    b.children()[0].position = vec(0, 0, 4);
    check(w.isDifferent(b) && w.toText().contains("speed = 9"));
    let n = w.teach(b);
    let file = readFile(w.folder + "scenes/rue.scene")!;
    check(file.startsWith("scene 1") && file.contains("sunHeight = 5") && file.contains("speed = 9") && !file.contains("rue"));
    check(!w.isDifferent(n) && w.tops()[0].children()[0].get<Door>()!.speed == 9 && w.tops()[0].children()[0].position == vec(0, 0, 4));
    n.scale = vec(2, 2, 2);
    try { w.teach(n); check(false); } catch (e: EngineError) { check(e.message.contains("une scène n'a pas de taille")); }
}

// --- Les composants d'une scène ---

// Les règles d'une partie : ce qui n'est à aucun objet.
class Rules extends Component {
    var goal: int = 3;
    var door: Door? = null;
    var order: string = "";
    var steps: int = 0;
    var heard: string = "";
    override method start() { for (let d in world().every<Door>()) { order += d.entity().name; } door?.opened.connect(() => win()); }
    override method update(seconds: double) { steps++; }
    method win() { heard += "gagné "; }
}
private method(World) game(folder: string) {
    let w = house(folder);
    w.know<Rules>("Rules");
    w.link<Rules, Door>("door", p => p.door, (p, x) => { p.door = x; });
    w.act<Rules>("win", p => p.win());
    return w;
}
private let MATCH = """
    scene 1
    sky { }

    Rules {
        goal = 5

        door { entity = 1 }
    }

    entity 1 "Porte" {
        Door {
            pushed {
                calls = ["0 Rules.win"]
            }
        }
    }

    """;

test "une scène a ses propres composants, qui jouent avant ceux de ses objets et s'enregistrent avec elle" {
    let w = game("");
    w.fromText(MATCH);
    check(w.toText() == MATCH && w.all().length == 1 && w.tops().length == 1 && w.find("Scène") == null);
    let r = w.scene().get<Rules>()!;
    check(w.components()[0] == r && w.every<Rules>() == [r] && w.find(0) == w.scene() && r.entity().isScene() && !w.all()[0].isScene());
    step(w);
    let d = w.find("Porte")!.get<Door>()!;
    check(r.goal == 5 && r.steps == 1 && r.order == "Porte" && r.door == d);
    d.open();                                   // par le code,
    d.pushed.send(1);                           // et par ce que dit la scène
    check(r.heard == "gagné gagné ");
    // Ce qu'un de ses composants ajoute est un objet comme les autres, que personne ne porte.
    let e = r.entity().addChild("Neuf", vec(1, 0, 0));
    check(w.all().length == 2 && e.parent() == null && e.pose().place == vec(1, 0, 0));
    try { r.entity().remove(); check(false); } catch (e: EngineError) { check(e.message.contains("loadScene")); }
    d.entity().remove();
    step(w);
    check(r.door == null && r.isPlaying());
    // Une autre scène a les siens, ou n'en a pas.
    w.fromText("scene 1");
    check(w.scene().all().length == 0 && !r.isThere() && w.components().length == 0);
}

test "une faute dans une scène se dit, même là où pourrait être un de ses composants" {
    let w = game("");
    for (let text in ["scene 1\nentitty 4 \"Porte\" { }", "scene 1\npiece 4 { }"]) {
        try { w.fromText(text); check(false); } catch (e: EngineError) { check(e.message.contains("n'est pas un objet")); }
    }
    try { w.fromText("scene 1\nRulez { }"); check(false); } catch (e: EngineError) { check(e.message.contains("un composant « Rulez » inconnu")); }
    let folder = createTempFolder()! + "/";
    writeFile(folder + "a.prefab", "prefab 1\nRules { }\nentity 1 \"A\" { }");
    try { game(folder).instantiate("a.prefab", vec(0, 0, 0)); check(false); } catch (e: EngineError) { check(e.message.contains("« Rules » n'est pas un objet")); }
}

test "une scène posée dans une autre y vient avec ses composants" {
    let folder = createTempFolder()! + "/";
    createFolder(folder + "scenes");
    writeFile(folder + "scenes/match.scene", MATCH);
    let w = game(folder);
    w.add("Ici", vec(0, 0, 0));
    let a = w.instantiate("scenes/match.scene", vec(10, 0, 0));
    check(w.scene().all().length == 0 && a.all().length == 1 && !a.isScene());
    step(w);
    let d = a.children()[0].get<Door>()!;
    let r = a.get<Rules>()!;
    check(r.goal == 5 && r.door == d);
    d.pushed.send(1);
    check(r.heard == "gagné ");
    r.goal = 8;
    r.heard = "";
    r.order = "";
    r.steps = 0;
    let n = w.teach(a);
    let text = readFile(folder + "scenes/match.scene")!;
    check(text == MATCH.replace("goal = 5", "goal = 8") && !w.isDifferent(n));
}

test "une scène ne se contient pas elle-même" {
    let folder = town();
    writeFile(folder + "scenes/a.scene", "scene 1\ncopy 1 \"scenes/b.scene\" { name = \"b\" }");
    writeFile(folder + "scenes/b.scene", "scene 1\ncopy 1 \"scenes/a.scene\" { name = \"a\" }");
    let w = house(folder);
    w.load(folder + "scenes/a.scene");
    check(w.problems.length == 1 && w.problems[0] == "« scenes/b.scene » se contient lui-même" && w.toText().contains("scenes/b.scene"));
    check(w.isMadeOf("scenes/rue.scene", "scenes/rue.scene") && !w.isMadeOf("scenes/rue.scene", "scenes/a.scene"));
    try { w.instantiate("scenes/rien.scene", vec(0, 0, 0)); check(false); } catch (e: EngineError) { check(e.message == "la scène « scenes/rien.scene » manque"); }
}
