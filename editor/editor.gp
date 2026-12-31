// L'éditeur : une scène que l'on assemble, que l'on règle et que l'on essaie sur-le-champ.
//
// Il ne connaît pas les classes du jeu : les sources lui en donnent les noms, les champs et les commentaires (guide.gp), et le jeu lui-même, une fois construit,
// ce que contient un composant neuf. Le jeu que l'on essaie tourne dans son propre programme (play.gp) ; une faute n'arrête que lui.
import core;
import editor.bar;
import editor.docks;
import editor.files;
import editor.guide;
import editor.inspector;
import editor.journal;
import editor.look;
import editor.panels;
import editor.play;
import editor.project;
import editor.stage;
import editor.things;
import maths.space;
import platform.screen;
import platform.system;
import runtime.kinds;
import scene;

private let MOST_UNDO = 200;                // combien de changements s'annulent,
private let MOST_TEXT = 200000000;          // et la place que prennent toutes leurs copies de la scène, en lettres
private let CHECK = 0.5;                    // tous les combien regarder si une source a changé, en secondes
private let RESCUE = 20;                    // et mettre à l'abri une scène qui n'est pas enregistrée
private let WAIT = 0.009;                   // combien de temps une image attend celle du jeu, avant de montrer celle d'avant

// Comment était la scène avant un changement.
private struct Before { what: string; key: string; scene: string; time: double; }

// Ce que l'éditeur garde d'une fois à l'autre.
struct Session {
    scene: string = "";                     // le chemin de la scène
    content: string = "";                   // ce qu'elle contenait, si elle n'est pas enregistrée ; vide si elle l'est
    camera: Camera = Camera { place: vec(9, 7, 13), yaw: 35, pitch: -22 };
    chosen: int[] = [];
    docks: Dock[] = [];                     // où sont les panneaux ; vide : à leur place habituelle
}

class Editor {
    let screen: Screen;
    let ui: Ui;
    var guide: Guide = Guide { };
    let stage: Stage;
    let folder: string;                     // le dossier du projet, avec un / à la fin
    let name: string;
    var world: World;                       // celui que l'on voit : la scène, ou le reflet du jeu en cours
    var play: Play? = null;                 // le jeu en cours
    var elapsed: double = 0;
    var isStepped: bool = false;            // les poignées avancent par pas ; Ctrl fait l'inverse
    var isLazy: bool = false;               // ne construit le jeu que pour jouer, et non dès l'ouverture : pour les essais
    var edit: (string, int) => void = (path, line) => openSource(path, line);       // comment ouvrir une source, à cette ligne
    let docks: Docks = Docks { };
    var files: string[] = [];               // ceux du projet
    var isPaused: bool = false;
    var faults: int = 0;                    // les erreurs de la dernière construction, ou de la dernière partie
    private let bar: Bar = Bar { };
    private let things: Things = Things { };
    private let inspector: Inspector = Inspector { };
    private let fileList: Files = Files { };
    private let notes: Journal = Journal { };
    private var edited: World;              // la scène
    private var path: string = "";
    private var isChanged: bool = false;
    private var chosenIds: int[] = [];
    private let undo: Before[] = [];
    private let redo: Before[] = [];
    private var filesAt: double = 0;        // quand les relire
    private var dates: string = "";         // celles des sources
    private var building: Task<int>? = null;
    private var isBuilt: bool = false;      // le jeu construit est celui des sources d'aujourd'hui
    private var isWaiting: bool = false;    // on veut jouer dès qu'il le sera
    private var parts: Json[string] = [];   // ce que contient un composant neuf de chaque classe du jeu
    private var edits: int = 0;             // combien de fois la scène a changé
    private var rescued: int = 0;           // où elle en était la dernière fois qu'elle a été mise à l'abri
    private var rescueAt: double = 0;
    private var isQuitting: bool = false;

    constructor(folder: string, name: string, isHidden: bool) {
        this.folder = folder;
        this.name = name;
        let s = Screen("${name} - Gallop Engine", 1440, 860, isHidden);
        screen = s;
        let u = Ui(s);
        ui = u;
        stage = Stage(u.front);
        let w = newWorld(s.input);
        world = w;
        edited = w;
        prepare(w);
        stage.view.files.folder = folder;
        learn();
    }

    // Apprend à ce monde à lire les composants du jeu.
    private method prepare(w: World) { w.foreign = (kind, data) => strange(kind, data); }

    private method(Component) strange(kind: string, data: Json) {
        let whole = complete(kind, data);
        let ours = guide.oursOf(kind);
        var twin: Component? = null;
        if (ours != null) { try { twin = world.read(ours, whole); } catch (e: JsonError) { } }
        return Unknown(kind, whole, twin);
    }

    // Les champs de cette classe tels qu'ils sont aujourd'hui, avec les valeurs gardées dans la scène.
    private method(Json) complete(kind: string, data: Json) {
        let fresh = parts[kind] ?? return data;
        if (!(fresh is Object) || !(data is Object)) { return data; }
        let whole = parseJson(toJson(fresh));
        let fields = whole.fields();
        for (let name, value in data.fields()) { if (fields[name] != null) { fields[name] = value; } }
        return whole;
    }

    // Relit ce que les sources, et le jeu construit, disent des composants.
    private method learn() {
        let g = Guide { };
        g.readEngine();
        for (let f in sources()) { g.read(f, readFile(folder + f) ?? ""); }
        guide = g;
        try { parts = parseJson(readFile(folder + ".engine/parts.json") ?? "{}").fields(); } catch (e: JsonError) { parts = []; }
    }

    // --- Les fichiers du projet ---

    private method(string[]) sources() { return filesOf(folder).filter(f => f.endsWith(".gp")); }
    private method(string) datesNow() {
        var text = "";
        for (let f in sources()) { if (f != "components.gp") { text += "${f} ${string(fileDate(folder + f) ?? now())}\n"; } }
        return text;
    }

    // --- Le journal ---

    method note(text: string, isBad: bool) {
        notes.add(text, isBad);
        if (isBad) { docks.show(Panel.Journal); }
    }
    method(string) journal() { return notes.text(); }

    // --- Ce qui est choisi ---

    method(bool) isChosen(e: Entity) { return chosenIds.contains(e.id); }
    method(Entity[]) chosen() {
        let all: Entity[] = [];
        for (let id in chosenIds) { if (let e = world.find(id)) { if (!e.isGone) { all.push(e); } } }
        return all;
    }

    // Les mêmes, sans ceux que porte un autre objet choisi.
    method(Entity[]) tops() {
        let all = chosen();
        return all.filter(e => !all.any(o => e.isIn(o)));
    }

    // `isMore` l'ajoute aux autres, ou l'en retire.
    method choose(e: Entity?, isMore: bool) {
        if (e == null) { if (!isMore) { chosenIds = []; } return; }
        if (!isMore) { chosenIds = [e.id]; }
        else if (let i = chosenIds.indexOf(e.id)) { chosenIds.removeAt(i); }
        else { chosenIds.push(e.id); }
        things.unfold(e);
    }
    method chooseAll() { chosenIds = world.all().map(e => e.id); }

    // Du dernier choisi jusqu'à celui-ci.
    method chooseTo(e: Entity) {
        let all = world.all().map(x => x.id);
        let a = all.indexOf(chosenIds.last()) ?? 0;
        let b = all.indexOf(e.id) ?? 0;
        for (let i in min(a, b)..max(a, b)) { if (!chosenIds.contains(all[i])) { chosenIds.push(all[i]); } }
    }

    method rename() { let all = chosen(); if (all.length > 0) { docks.show(Panel.Things); things.rename(all.last()); } }

    // --- Changer la scène ---

    method(bool) isRunning() { return world != edited; }

    // Fait un changement, que l'on pourra annuler. Deux changements de suite avec la même clé n'en font qu'un : un nombre que l'on fait glisser.
    method change(what: string, key: string, action: () => void) {
        let last = if (undo.length > 0) undo.last() else null;
        let isSame = key != "" && last != null && last.key == key && clock() - last.time < 1.5;
        if (isRunning()) { attempt(() => nudge(action)); return; }          // pendant le jeu, un réglage n'est qu'un essai
        if (isSame) { undo[undo.length - 1].time = clock(); } else { touch(what, key); }
        attempt(action);
    }

    // Change les objets choisis, sans le retenir : le changement a déjà commencé.
    method nudge(action: () => void) {
        edits++;
        if (let p = play) { p.change(chosen(), action); } else { action(); }
    }

    // Retient la scène telle qu'elle est : un changement commence.
    method touch(what: string) { touch(what, ""); }
    method touch(what: string, key: string) {
        if (isRunning()) { return; }
        undo.push(Before { what: what, key: key, scene: world.copyText(), time: clock() });
        var size = undo.map(b => b.scene.length).sum();
        while (undo.length > MOST_UNDO || undo.length > 1 && size > MOST_TEXT) { size -= undo[0].scene.length; undo.removeAt(0); }
        redo.clear();
        edits++;
        isChanged = true;
        title();
    }

    private method attempt(action: () => void) {
        try { action(); } catch (e: JsonError) { note(e.message, true); } catch (e: EngineError) { note(e.message, true); }
    }

    private method goBack(from: Before[], to: Before[], verb: string) {
        if (isRunning() || from.length == 0) { return; }
        let b = from.pop();
        to.push(Before { what: b.what, key: "", scene: world.copyText(), time: 0 });
        world.fromText(b.scene);
        edits++;
        isChanged = true;
        title();
        note("${verb} : ${b.what.toLower()}", false);
    }

    method undoLast() { goBack(undo, redo, "Annulé"); }
    method redoLast() { goBack(redo, undo, "Refait"); }
    method(string?) undoName() { return if (undo.length == 0) null else undo.last().what; }
    method(string?) redoName() { return if (redo.length == 0) null else redo.last().what; }
    method(bool) hasChanged() { return isChanged; }

    private method title() { screen.rename("${if (isChanged) "• " else ""}${path} - ${name} - Gallop Engine"); }

    // --- Des objets ---

    method(Component) newPart(kind: string) { return world.read(kind, parseJson("{}")); }

    private method(Entity) added(name: string, parent: Entity?, size: Vec3, kinds: string[]) {
        let at = if (parent == null) stage.spot() else vec(0, 0, 0);
        let e = world.add(name, at, parent);
        e.size = size;
        if (kinds.contains("Shape") && parent == null) { e.place.y += size.y / 2; }
        for (let k in kinds) { e.add(newPart(k)); }
        choose(e, false);
        return e;
    }

    // Le menu des nouveaux objets.
    method askObject(x: double, y: double, parent: Entity?) {
        let names = ["Cube", "Boule", "Cylindre", "Cône", "Sol", "", "Modèle...", "Lampe", "Projecteur", "", "Joueur", "Caméra", "Vide"];
        ui.menu(x, y, 170, names, -1, i => {
            if (names[i] == "Modèle...") { askFile(area(x, y, 200, ROW), false, f => addModel(f, parent)); return; }
            change("Ajouter « ${names[i]} »", "", () => {
                match (names[i]) {
                    "Cube" => { added("Cube", parent, vec(1, 1, 1), ["Shape", "Solid"]); }
                    "Boule" => { added("Boule", parent, vec(1, 1, 1), ["Shape", "Solid"]).get<Shape>()!.form = Form.Ball; }
                    "Cylindre" => { added("Cylindre", parent, vec(1, 1, 1), ["Shape", "Solid"]).get<Shape>()!.form = Form.Tube; }
                    "Cône" => { added("Cône", parent, vec(1, 1, 1), ["Shape", "Solid"]).get<Shape>()!.form = Form.Cone; }
                    "Sol" => {
                        let e = added("Sol", parent, vec(20, 1, 20), ["Shape", "Solid"]);
                        e.place.y -= 1;
                        e.get<Shape>()!.hasGrid = true;
                    }
                    "Lampe" => { let e = added("Lampe", parent, vec(1, 1, 1), ["Lamp"]); if (parent == null) { e.place.y += 3; } }
                    "Projecteur" => {
                        let e = added("Projecteur", parent, vec(1, 1, 1), ["Lamp"]);
                        let l = e.get<Lamp>()!;
                        l.beam = 45;
                        l.power = 20;
                        if (parent == null) { e.place.y += 4; }
                    }
                    "Joueur" => {
                        let e = added("Joueur", parent, vec(1, 1, 1), ["Walker", "Eye"]);
                        e.place.y += 0.9;
                        e.get<Eye>()!.height = 0.7;
                    }
                    "Caméra" => { let e = added("Caméra", parent, vec(1, 1, 1), ["Eye"]); if (parent == null) { e.poseAs(posed(stage.camera.place, vec(stage.camera.pitch, stage.camera.yaw, 0), vec(1, 1, 1))); } }
                    else => { added("Objet", parent, vec(1, 1, 1), []); }
                }
            });
        });
    }

    private method addModel(file: string, parent: Entity?) {
        change("Ajouter un modèle", "", () => { added(baseOf(file), parent, vec(1, 1, 1), ["Figure"]).get<Figure>()!.file = file; });
    }

    // Ce que l'on peut faire de cet objet.
    method askAbout(e: Entity, x: double, y: double) {
        let items = [Item { name: "Ajouter dedans...", sign: Sign.Plus }, Item { name: "" }, Item { name: "Dupliquer", keys: "Ctrl D" }, Item { name: "Renommer", keys: "F2" },
            Item { name: "Effacer", keys: "Suppr" }, Item { name: "" }, Item { name: "Se rapprocher", sign: Sign.Search, keys: "F" }];
        ui.menu(x, y, 190, items, i => {
            match (i) {
                0 => askObject(x, y, e);
                2 => duplicate();
                3 => rename();
                4 => delete();
                else => stage.focus(this);
            }
        });
    }

    method duplicate() {
        let all = tops();
        if (all.length == 0) { return; }
        change("Dupliquer", "", () => {
            chosenIds = all.map(e => world.fromText(world.textOf(e), e.parent(), world.rankOf(e) + 1, true).id);
        });
    }

    method delete() {
        let all = tops();
        if (all.length == 0) { return; }
        change("Effacer", "", () => { for (let e in all) { world.delete(e); } });
        chosenIds = [];
    }

    // --- Demander ---

    // Un composant à ajouter : ceux du jeu d'abord.
    method askPart(a: Area, pick: (string) => void) {
        let own = guide.parts(false).map(k => k.name);
        let ours = guide.parts(true).map(k => k.name);
        let all = own + (if (own.length > 0) [""] else []) + ours + ["", "Nouveau composant..."];
        ui.menu(a.x, a.bottom() + 2, a.width, all.map(k => if (k == "" || k.endsWith("...")) k else titleOf(k)), -1, i => {
            if (all[i].endsWith("...")) { askNewPart(); } else { pick(all[i]); }
        });
    }

    // Un fichier du projet : une image, ou un modèle.
    method askFile(a: Area, isPicture: bool, pick: (string) => void) {
        let all = filesOf(folder).filter(f => if (isPicture) isImage(f) else isModel(f));
        if (all.length == 0) { note(if (isPicture) "Le projet n'a aucune image : dépose un .png ou un .jpg dans la fenêtre" else "Le projet n'a aucun modèle : dépose un .glb, un .gltf ou un .obj dans la fenêtre", true); return; }
        ui.menu(a.x, a.bottom() + 2, a.width, all, -1, i => pick(all[i]));
    }

    private method askName(title: string, hint: string, done: (string) => void) {
        var name = "";
        ui.open(area(ui.width / 2 - 200, ui.height / 2 - 70, 400, 128), true, a => {
            ui.label(a.inner(16).atTop(ROW), title, NORMAL, Ink.Text.color());
            ui.field("ask", area(a.x + 16, a.y + 46, a.width - 32, 26), name, hint, s => { name = s; });
            let now = ui.valueOf("ask", name).trim();
            let row = area(a.right() - 212, a.y + 86, 196, 28);
            if (ui.button(row.share(1, 2, 8), "Annuler") || ui.input.wasPressed(Key.Escape)) { ui.close(); return; }
            if (ui.button(row.share(0, 2, 8), "Créer", true, now != "") || now != "" && ui.input.wasPressed(Key.Enter)) { ui.close(); done(now); }
        });
        ui.focus("ask");
    }

    method askNewPart() {
        askName("Un nouveau composant : une classe, dans un fichier à elle", "Door, Enemy...", s => {
            var name = "";
            for (let word in s.split(" ")) { for (let i, c in word) { if (isLetter(c)) { name += if (i == 0) c.toUpper() else c; } } }
            let file = name.toLower() + ".gp";
            if (name == "" || fileExists(folder + file) || guide.kinds[name] != null) { note("« ${s} » existe déjà, ou ne peut pas nommer une classe", true); return; }
            writeFile(folder + file, """
                import engine;

                // Ce que fait ce composant : l'éditeur montre ce commentaire.
                class ${name} extends Component {
                    var speed: double = 90;                 // en degrés par seconde

                    override method update(seconds: double) {
                        entity().turn.y += speed * seconds;
                    }
                }

                """);
            note("${file} est prêt. Le jeu se reconstruit dès que tu l'enregistres.", false);
            edit(folder + file, 1);
        });
    }

    // --- Jouer ---

    // Joue, dès que le jeu est construit tel que le disent les sources.
    method launch() {
        if (isRunning()) { return; }
        filesAt = 0;
        watch();                            // une source vient peut-être de changer
        if (!isBuilt) {
            isWaiting = true;
            if (building == null) { build(); }
            return;
        }
        isWaiting = false;
        let text = edited.copyText();
        writeFile(folder + ".engine/play.json", text);
        try { play = Play(gameOf(root()), root(), ".engine/play.json", text, ui.front, w => prepare(w)); } catch (e: EngineError) { note(e.message, true); return; }
        world = play!.world;
        isPaused = false;
        faults = 0;
        stage.isGame = world.every<Eye>().length > 0;
        if (!stage.isGame) { note("Aucun objet n'a d'œil (Eye) : le jeu se voit par la caméra de l'éditeur", false); }
        screen.hold(stage.isGame);
    }

    method(bool) isWaitingToPlay() { return isWaiting; }
    method(bool) isBuilding() { return building != null; }

    method stop() {
        isWaiting = false;
        if (!isRunning()) { return; }
        play = null;
        world = edited;
        screen.hold(false);
    }

    // Demande au jeu son image pour ce cadre, et montre la dernière. `eye` : la caméra de l'éditeur, ou null pour l'œil du joueur.
    method show(p: Play, a: Area, eye: Camera?) {
        let k = screen.scale();
        if (eye == null && !ui.isWriting()) { p.hear(ui.input, (ui.x - a.x) * k, (ui.y - a.y) * k); } else { p.hearNothing(); }
        p.ask(round(a.width * k), round(a.height * k), k, if (isPaused) 0 else elapsed, eye, chosenIds);
        p.draw(round(a.x * k), round(a.y * k));
        if (let t = p.silence()) { Stage.hint(ui, a.aboveBottom(34), "Le jeu ne répond pas depuis ${floor(t)} secondes. F5 l'arrête."); }
    }

    private var wrongAt: double = -10;      // quand le jeu s'est plaint pour la dernière fois

    // Ce que le jeu écrit va dans le journal ; et s'il s'arrête, on revient à la scène.
    private method listen() {
        let p = play ?? return;
        let isOver = !p.isRunning();
        p.read(0);
        for (let s in p.said) { note(s, false); }
        p.said.clear();
        let wrong = p.complaints();
        if (wrong.length > 0) { note(wrong.join("\n"), true); wrongAt = clock(); }
        if (!isOver) { return; }
        // La faute s'écrit un peu avant que le programme ne finisse : elle a pu arriver à l'image d'avant.
        let isWrong = clock() - wrongAt < 1;
        if (isWrong) { faults = 1; }
        note(if (isWrong) "Le jeu s'est arrêté sur cette faute. La scène n'a pas changé." else "Le jeu s'est arrêté.", isWrong);
        stop();
    }

    private method(string) root() { return folder.substring(0, folder.length - 1); }

    // --- Les scènes ---

    method load(file: string) {
        stop();
        try { edited.load(folder + file); } catch (e: EngineError) { note(e.message, true); return; }
        path = file;
        isChanged = false;
        chosenIds = [];
        undo.clear();
        redo.clear();
        title();
        note("${file} : ${edited.all().length} objets", false);
    }

    method save() {
        if (isRunning()) { note("Arrête le jeu pour enregistrer la scène", true); return; }
        if (path == "") { path = "scenes/depart.json"; }
        createFolder(folder + "scenes");
        try { edited.save(folder + path); } catch (e: EngineError) { note(e.message, true); return; }
        isChanged = false;
        filesAt = 0;
        title();
        note("${path} est enregistrée", false);
    }

    // Avant de perdre la scène, demande s'il faut l'enregistrer.
    private method unlessLost(then: () => void) {
        if (!isChanged) { then(); return; }
        ui.open(area(ui.width / 2 - 210, ui.height / 2 - 60, 420, 112), true, a => {
            ui.label(a.inner(16).atTop(ROW), "« ${path} » a changé. L'enregistrer ?", NORMAL, Ink.Text.color());
            let row = area(a.x + 16, a.bottom() - 42, a.width - 32, 28);
            if (ui.button(row.share(0, 3, 8), "Enregistrer", true, true)) { ui.close(); save(); then(); return; }
            if (ui.button(row.share(1, 3, 8), "Ne pas enregistrer")) { ui.close(); then(); return; }
            if (ui.button(row.share(2, 3, 8), "Annuler") || ui.input.wasPressed(Key.Escape)) { ui.close(); }
        });
    }

    // --- Reprendre où l'on en était ---

    // Garde de quoi reprendre exactement ici. Une scène qui n'est pas enregistrée est gardée elle aussi, si on le demande.
    method keep(hasScene: bool) {
        createFolder(folder + ".engine");
        writeFile(folder + ".engine/session.json", toJson(Session { scene: path, content: if (hasScene && isChanged) edited.copyText() else "", camera: stage.camera,
            chosen: chosenIds, docks: docks.state() }));
        rescued = edits;
        rescueAt = clock() + RESCUE;
    }

    // De temps en temps, quand rien ne bouge : si l'éditeur s'arrête sans prévenir, une panne de courant par exemple, il ne manquera que quelques secondes.
    private method rescue() {
        if (isChanged && edits != rescued && clock() > rescueAt && !ui.input.isMouseDown(MouseButton.Left) && !isRunning()) { keep(true); }
    }

    method(bool) hasScene() { return path != ""; }
    method(string) scenePath() { return path; }

    method resume(s: Session) {
        docks.restore(s.docks);
        stage.camera = s.camera;
        if (s.content != "") {
            path = s.scene;
            try { edited.fromText(s.content); } catch (e: EngineError) { note(e.message, true); return; }
            isChanged = true;
            title();
            note("L'éditeur s'était arrêté sans enregistrer « ${path} » : la voici telle qu'elle était", true);
        } else if (s.scene != "" && fileExists(folder + s.scene)) { load(s.scene); }
        chosenIds = s.chosen;
    }

    // --- Construire le jeu ---

    method build() {
        if (building != null) { return; }
        isBuilt = false;
        faults = 0;
        dates = datesNow();
        let here = root();
        building = start(() => project.build(here));
    }

    private method watch() {
        if (let b = building) {
            if (!b.isDone()) { return; }
            building = null;
            let isDone = b.wait() == 0;
            learn();
            if (!isDone) {
                isWaiting = false;
                let said = readFile(folder + ".engine/build.txt") ?? "Le jeu ne se construit pas";
                faults = max(1, said.split("╭─ Erreur").length - 1);
                note(said, true);
                return;
            }
            isBuilt = true;
            edited.fromText(edited.copyText());         // ses composants ont peut-être d'autres champs
            if (isWaiting) { launch(); } else if (hasNews) { note(if (isRunning()) "Le jeu est prêt : relance-le pour voir ce qui a changé" else "Le jeu est prêt", false); }
            return;
        }
        if (clock() < filesAt) { return; }
        filesAt = clock() + CHECK;
        files = filesOf(folder);
        let now = datesNow();
        if (now == dates) { return; }
        if (dates == "" && isLazy) { dates = now; return; }
        hasNews = dates != "";           // à l'ouverture, le jeu se construit sans que l'on en parle
        if (hasNews) { note("Une source a changé : le jeu se reconstruit", false); }
        build();
    }
    private var hasNews: bool = false;       // une source vient de changer

    // --- Une image ---

    method run() {
        var last = clock();
        while (screen.isOpen || isQuitting) {
            screen.read();
            let now = clock();
            elapsed = min(now - last, 0.1);
            last = now;
            frame();
            if (!screen.isOpen && !isQuitting) {
                if (!isChanged) { break; }
                screen.isOpen = true;
                stop();
                unlessLost(() => { isQuitting = false; isChanged = false; screen.isOpen = false; });
            }
        }
        stop();
        keep(false);
    }

    method frame() {
        let until = clock() + WAIT;
        watch();
        listen();
        rescue();
        for (let p in stage.view.files.problems) { note(p, true); }
        stage.view.files.problems.clear();
        drops();
        ui.begin();
        keys();
        let all = area(0, 0, ui.width, ui.height);
        docks.arrange(area(6, 44, all.width - 12, all.height - 44 - 26));
        middle(docks.centre);
        docks.draw(ui, (p, a, head) => {
            match (p) {
                Things => things.draw(this, a);
                Settings => inspector.draw(this, a);
                Files => fileList.draw(this, a);
                Journal => notes.draw(this, a, head);
            }
        });
        bar.draw(this, all.atTop(44));
        bar.low(this, all.atBottom(26));
        things.drag(this);
        docks.drag(ui);
        if (let p = play) { p.read(until); }
        ui.end();
    }

    // La scène, sous son onglet.
    private method middle(a: Area) {
        ui.box(a, Ink.Panel.color(), 9);
        docks.tab(ui, a.x + 6, a.y + 5, "${if (path == "") "Sans nom" else baseOf(path)}${if (isChanged) " •" else ""}", Sign.Scene, true);
        stage.draw(this, area(a.x + 4, a.y + HEAD, a.width - 8, a.height - HEAD - 4));
    }

    // Une image de toute la fenêtre.
    method photo() {
        createFolder(folder + "captures");
        let file = "captures/${string(now()).replace(" ", "-").replace(":", "-")}.png";
        ui.front.photo(folder + file);
        note("${file} montre cette fenêtre", false);
    }

    private method keys() {
        let input = ui.input;
        if (input.wasPressed(Key.F12)) { photo(); }
        if (input.wasPressed(Key.F5)) { if (isRunning()) { stop(); } else { launch(); } return; }
        if (isRunning() && stage.isGame) { if (input.wasPressed(Key.Escape)) { if (screen.isHolding()) { screen.hold(false); } else { stop(); } } return; }
        if (ui.isWriting() || input.isMouseDown(MouseButton.Right)) { return; }
        if (input.isDown(Key.Control)) {
            if (input.wasPressed(Key.S)) { save(); }
            if (input.wasPressed(Key.D)) { duplicate(); }
            if (input.wasTyped(Key.Y) || input.wasTyped(Key.Z) && input.isDown(Key.Shift)) { redoLast(); }
            else if (input.wasTyped(Key.Z)) { undoLast(); }
            if (input.wasPressed(Key.A)) { chooseAll(); }
            return;
        }
        if (input.wasPressed(Key.Escape)) { if (isRunning()) { stop(); } else { chosenIds = []; } }
        if (input.wasPressed(Key.D)) { stage.tool = Tool.Move; }
        if (input.wasPressed(Key.T)) { stage.tool = Tool.Turn; }
        if (input.wasPressed(Key.G)) { stage.tool = Tool.Size; }
        if (input.wasPressed(Key.F)) { stage.focus(this); }
        if (input.wasPressed(Key.Delete)) { delete(); }
        if (input.wasPressed(Key.F2)) { rename(); }
    }

    // Un fichier déposé dans la fenêtre rejoint le projet.
    private method drops() {
        for (let f in screen.dropped) {
            let to = if (isImage(f)) "images/" else if (isModel(f)) "modeles/" else if (f.toLower().endsWith(".wav")) "sons/" else "";
            if (to == "") { note("Je ne sais pas quoi faire de « ${f} »", true); continue; }
            createFolder(folder + to);
            let name = f.substring((f.lastIndexOf("/") ?? -1) + 1, f.length);
            if (fileExists(folder + to + name)) { note("Le projet a déjà « ${to}${name} »", true); continue; }
            if (copyFile(f, folder + to + name)) { note("${to}${name} rejoint le projet", false); } else { note("Impossible de copier « ${f} »", true); }
            filesAt = 0;
        }
    }

    // --- Les fichiers ---

    // Ce que fait un clic sur ce fichier.
    method openFile(f: string) {
        if (isScene(f)) { if (f != path && !isRunning()) { unlessLost(() => load(f)); } }
        else if (isModel(f)) { addModel(f, null); }
        else if (isImage(f)) { change("Coller une image", "", () => { for (let e in chosen()) { paste(e, f); } }); }
        else { edit(folder + f, 1); }
    }

    method openFolder() { let f = root(); start(() => { open(f); }); }

    // Colle cette image sur la forme d'un objet, que sa classe soit du moteur ou du jeu.
    private method paste(e: Entity, picture: string) {
        for (let i, p in e.all().copy()) {
            if (!(shown(p) is Shape)) { continue; }
            let data = world.dataOf(p);
            data.fields()["picture"] = Json.Text(picture);
            e.replace(i, world.read(world.kindOf(p), data));
        }
    }

    method newScene() { unlessLost(() => makeScene()); }
    private method makeScene() {
        askName("Une nouvelle scène", "niveau 1", s => {
            let file = "scenes/${s}.json";
            if (fileExists(folder + file)) { note("« ${file} » existe déjà", true); return; }
            edited.fromText("{\"sky\": ${toJson(Sky { })}, \"entities\": []}");
            path = file;
            chosenIds = [];
            undo.clear();
            redo.clear();
            save();
        });
    }
}

private method(bool) isLetter(c: char) { return c >= 'a' && c <= 'z' || c >= 'A' && c <= 'Z' || c >= '0' && c <= '9'; }

// À part, pour ne pas figer l'éditeur.
private method openSource(path: string, line: int) { start(() => { openAt(path, line); }); }
