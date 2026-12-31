// L'éditeur : une scène que l'on assemble, que l'on règle et que l'on essaie sur-le-champ.
//
// Il ne connaît pas les classes du jeu : les sources lui en donnent les noms, les champs et les commentaires (guide.gp), et le jeu lui-même, une fois construit,
// ce que contient un composant neuf. Le jeu que l'on essaie tourne dans son propre programme (play.gp) ; une faute n'arrête que lui.
import core;
import editor.guide;
import editor.inspector;
import editor.panels;
import editor.play;
import editor.project;
import editor.stage;
import maths.space;
import platform.input;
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

private struct Note { text: string; isBad: bool; time: string; }

// Ce que l'éditeur garde d'une fois à l'autre.
struct Session {
    scene: string = "";                     // le chemin de la scène
    content: string = "";                   // ce qu'elle contenait, si elle n'est pas enregistrée ; vide si elle l'est
    camera: Camera = Camera { place: vec(9, 7, 13), yaw: 35, pitch: -22 };
    chosen: int[] = [];
    left: double = 250;
    right: double = 320;
    bottom: double = 170;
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
    private let inspector: Inspector = Inspector { };
    private var edited: World;              // la scène
    private var isPaused: bool = false;
    private var path: string = "";
    private var isChanged: bool = false;
    private var chosenIds: int[] = [];
    private let undo: Before[] = [];
    private let redo: Before[] = [];
    private let notes: Note[] = [];
    private var tab: int = 0;               // en bas : 0 pour les fichiers, 1 pour le journal
    private var left: double = 250;         // la largeur des panneaux
    private var right: double = 320;
    private var bottom: double = 170;
    private let folded: bool[int] = [];     // les objets repliés
    private var dropAt: Drop? = null;
    private var files: string[] = [];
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
    private var times: double[] = [];       // les dernières images, pour les compter
    private var renaming: int? = null;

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
        for (let line in text.split("\n")) { notes.push(Note { text: line, isBad: isBad, time: string(now()).substring(11, 19) }); }
        while (notes.length > 1000) { notes.removeAt(0); }
        if (isBad) { tab = 1; }
        ui.reveal("notes", notes.length * 19.0, 19, bottom - 40);
    }

    // Tout ce qu'il contient, sauf ce qu'il dit à chaque scène ouverte.
    method(string) journal() { return notes.map(n => n.text).filter(t => !t.endsWith(" objets")).join("\n"); }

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
        var p = e.parent();
        while (p != null) { folded[p.id] = false; p = p.parent(); }
    }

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
    private method askObject(x: double, y: double, parent: Entity?) {
        let names = ["Cube", "Boule", "Cylindre", "Cône", "Sol", "", "Modèle...", "Lampe", "Projecteur", "", "Joueur", "Caméra", "Vide"];
        ui.menu(x, y, 170, names, -1, i => {
            if (names[i] == "Modèle...") { askFile(area(x, y, 200, ROW), false, f => change("Ajouter un modèle", "", () => { added(baseOf(f), parent, vec(1, 1, 1), ["Figure"]).get<Figure>()!.file = f; })); return; }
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

    private method askNewPart() {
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
        stage.isGame = world.every<Eye>().length > 0;
        if (!stage.isGame) { note("Aucun objet n'a d'œil (Eye) : le jeu se voit par la caméra de l'éditeur", false); }
        screen.hold(stage.isGame);
    }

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
            chosen: chosenIds, left: left, right: right, bottom: bottom }));
        rescued = edits;
        rescueAt = clock() + RESCUE;
    }

    // De temps en temps, quand rien ne bouge : si l'éditeur s'arrête sans prévenir, une panne de courant par exemple, il ne manquera que quelques secondes.
    private method rescue() {
        if (isChanged && edits != rescued && clock() > rescueAt && !ui.input.isMouseDown(MouseButton.Left) && !isRunning()) { keep(true); }
    }

    method(bool) hasScene() { return path != ""; }

    method resume(s: Session) {
        left = s.left;
        right = s.right;
        bottom = s.bottom;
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

    private method build() {
        isBuilt = false;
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
            if (!isDone) { isWaiting = false; note(readFile(folder + ".engine/build.txt") ?? "Le jeu ne se construit pas", true); return; }
            isBuilt = true;
            edited.fromText(edited.copyText());         // ses composants ont peut-être d'autres champs
            if (isWaiting) { launch(); } else if (hasChanged) { note(if (isRunning()) "Le jeu est prêt : relance-le pour voir ce qui a changé" else "Le jeu est prêt", false); }
            return;
        }
        if (clock() < filesAt) { return; }
        filesAt = clock() + CHECK;
        files = filesOf(folder);
        let now = datesNow();
        if (now == dates) { return; }
        if (dates == "" && isLazy) { dates = now; return; }
        hasChanged = dates != "";           // à l'ouverture, le jeu se construit sans que l'on en parle
        if (hasChanged) { note("Une source a changé : le jeu se reconstruit", false); }
        build();
    }
    private var hasChanged: bool = false;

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
        let middle = all.belowTop(42).aboveBottom(24);
        left = max(160, min(left, ui.width / 3));
        right = max(240, min(right, ui.width / 2.5));
        bottom = max(60, min(bottom, ui.height / 2));
        let centre = middle.afterLeft(left).beforeRight(right);
        stage.draw(this, centre.aboveBottom(bottom));
        objects(middle.atLeft(left));
        inspector.draw(this, middle.atRight(right));
        below(centre.atBottom(bottom));
        bar(all.atTop(42));
        status(all.atBottom(24));
        borders(middle, centre);
        if (let p = play) { p.read(until); }
        ui.end();
    }

    // Les bords des panneaux se déplacent.
    private method borders(middle: Area, centre: Area) {
        let move = (id: string, a: Area, p: Pointer) => {
            ui.rect(if (p == Pointer.Across) area(a.x + 3, a.y, 1, a.height) else area(a.x, a.y + 3, a.width, 1), Ink.Line.color());
            let isMine = ui.hold(id, a);
            if (isMine || ui.isOver(a) && !ui.isBusy()) { ui.show(p); ui.rect(if (p == Pointer.Across) area(a.x + 2, a.y, 2, a.height) else area(a.x, a.y + 2, a.width, 2), Ink.Hot.color()); }
            return isMine;
        };
        if (move("border left", area(centre.x - 3, middle.y, 6, middle.height), Pointer.Across)) { left += ui.movedX; }
        if (move("border right", area(centre.right() - 3, middle.y, 6, middle.height), Pointer.Across)) { right -= ui.movedX; }
        if (move("border bottom", area(centre.x + 3, centre.bottom() - bottom - 3, centre.width - 6, 6), Pointer.Down)) { bottom -= ui.movedY; }
    }

    private method keys() {
        let input = ui.input;
        if (input.wasPressed(Key.F12)) {
            createFolder(folder + "captures");
            let file = "captures/${string(now()).replace(" ", "-").replace(":", "-")}.png";
            ui.front.photo(folder + file);
            note("${file} montre cette fenêtre", false);
        }
        if (input.wasPressed(Key.F5)) { if (isRunning()) { stop(); } else { launch(); } return; }
        if (isRunning() && stage.isGame) { if (input.wasPressed(Key.Escape)) { if (screen.isHolding()) { screen.hold(false); } else { stop(); } } return; }
        if (ui.isWriting() || input.isMouseDown(MouseButton.Right)) { return; }
        if (input.isDown(Key.Control)) {
            if (input.wasPressed(Key.S)) { save(); }
            if (input.wasPressed(Key.D)) { duplicate(); }
            if (input.wasTyped(Key.Y) || input.wasTyped(Key.Z) && input.isDown(Key.Shift)) { goBack(redo, undo, "Refait"); }
            else if (input.wasTyped(Key.Z)) { goBack(undo, redo, "Annulé"); }
            return;
        }
        if (input.wasPressed(Key.Escape)) { if (isRunning()) { stop(); } else { chosenIds = []; } }
        if (input.wasPressed(Key.D)) { stage.tool = Tool.Move; }
        if (input.wasPressed(Key.T)) { stage.tool = Tool.Turn; }
        if (input.wasPressed(Key.G)) { stage.tool = Tool.Size; }
        if (input.wasPressed(Key.F)) { stage.focus(this); }
        if (input.wasPressed(Key.Delete)) { delete(); }
        if (input.wasPressed(Key.F2) && chosenIds.length > 0) { renaming = chosenIds.last(); }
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

    // --- En haut ---

    private method bar(a: Area) {
        ui.rect(a, Ink.Panel.color());
        ui.rect(a.atBottom(1), Ink.Line.color());
        ui.shoe(a.x + 22, a.y + 20, 9);
        ui.label(area(a.x + 42, a.y, left - 60, a.height), name, 14, Ink.Text.color());
        var x = a.x + left + 10;
        let y = a.y + 7;
        for (let i, t in [Tool.Move, Tool.Turn, Tool.Size]) {
            let b = area(x, y, 84, 28);
            if (ui.button(b, ["Déplacer", "Tourner", "Agrandir"][i], stage.tool == t, true)) { stage.tool = t; }
            ui.explain(b, ["Touche D. Avec Ctrl, par demi-mètres", "Touche T. Avec Ctrl, par quarts d'angle droit de 15 degrés", "Touche G. Avec Ctrl, par dixièmes"][i]);
            x += 88;
        }
        let s = area(x + 4, y, 74, 28);
        if (ui.button(s, "Par pas", isStepped, true)) { isStepped = !isStepped; }
        ui.explain(s, "Les poignées avancent d'un demi-mètre, de 15 degrés ou d'un dixième. Ctrl fait l'inverse");

        let middle = a.x + a.width / 2 + 40;
        if (!isRunning()) {
            let p = area(middle - 50, y, 100, 28);
            if (ui.button(p, "▶  Jouer")) { launch(); }
            ui.explain(p, "F5. La scène revient telle quelle quand le jeu s'arrête");
        } else {
            if (ui.button(area(middle - 104, y, 100, 28), "■  Arrêter", true, true)) { stop(); }
            if (ui.button(area(middle, y, 90, 28), if (isPaused) "Reprendre" else "Pause", isPaused, true)) { isPaused = !isPaused; }
            if (ui.button(area(middle + 94, y, 104, 28), "Vue du joueur", stage.isGame, true)) { stage.isGame = !stage.isGame; screen.hold(false); }
        }

        let e = a.right() - 12;
        if (ui.button(area(e - 104, y, 104, 28), "Enregistrer", false, isChanged && !isRunning())) { save(); }
        if (ui.button(area(e - 142, y, 32, 28), "↷", false, redo.length > 0 && !isRunning())) { goBack(redo, undo, "Refait"); }
        if (ui.button(area(e - 178, y, 32, 28), "↶", false, undo.length > 0 && !isRunning())) { goBack(undo, redo, "Annulé"); }
        if (undo.length > 0) { ui.explain(area(e - 178, y, 32, 28), "Annuler : ${undo.last().what.toLower()}") ; }
    }

    private method status(a: Area) {
        ui.rect(a, Ink.Panel.color());
        ui.rect(a.atTop(1), Ink.Line.color());
        times.push(clock());
        while (times.length > 0 && times.last() - times[0] > 1) { times.removeAt(0); }
        ui.label(area(a.x + 12, a.y, a.width - 300, a.height), if (building != null) (if (isWaiting) "Le jeu se construit, puis se lance..." else "Le jeu se construit...") else if (isRunning()) "Le jeu tourne : ce que tu règles maintenant ne sera pas gardé" else "Clic droit pour voler, F pour se rapprocher, Ctrl + D pour dupliquer, Suppr pour effacer",
            SMALL, (if (isRunning()) Ink.Hot else Ink.Faint).color());
        let speed = if (let p = play) "Une image du jeu : ${shortTime(p.played + p.drawn)} ms    " else "";
        let count = "${speed}${world.all().length} objets    ${times.length} images par seconde";
        let wide = ui.textWidth(count, SMALL) + 12;
        ui.label(area(a.right() - wide, a.y, wide, a.height), count, SMALL, Ink.Faint.color());
    }

    // --- À gauche : les objets ---

    private method objects(a: Area) {
        ui.rect(a, Ink.Panel.color());
        let head = a.atTop(34);
        ui.label(head.inner(12), "Objets", NORMAL, Ink.Pale.color());
        let plus = area(head.right() - 34, head.y + 5, 24, 24);
        if (ui.mark(plus, "+", Ink.Text.color())) { askObject(plus.x, plus.bottom() + 2, null); }
        ui.explain(plus, "Ajouter un objet à la scène");
        let rows: Row[] = [];
        for (let e in world.tops()) { unfold(e, 0, rows); }
        dropAt = null;
        let list = a.belowTop(34).aboveBottom(6);
        ui.scroll("objects", list, rows.length * ROW + 30, (offset, inside) => {
            for (let i, r in rows) {
                let place = area(inside.x, inside.y + i * ROW - offset, inside.width, ROW);
                if (place.bottom() < inside.y || place.y > inside.bottom()) { continue; }
                row(r, place);
            }
            let rest = area(inside.x, inside.y + rows.length * ROW - offset, inside.width, max(30, inside.height - rows.length * ROW + offset));
            if (ui.wasClicked(rest)) { chosenIds = []; }
            if (ui.wasRightClicked(rest)) { askObject(ui.x, ui.y, null); }
            if (isMoving() && rest.has(ui.x, ui.y)) { dropAt = Drop { parent: null, rank: world.tops().length }; ui.rect(rest.atTop(2), Ink.Hot.color()); }
        });
        if (let d = dropAt) { if (ui.wasDropped() && isMoving()) { move(d); } }
        if (isMoving()) {
            let text = if (chosenIds.length == 1) chosen()[0].name else "${chosenIds.length} objets";
            ui.box(area(ui.x + 12, ui.y + 6, ui.textWidth(text, SMALL) + 16, 22), Ink.Hover.color(), 4);
            ui.text(ui.x + 20, ui.y + 9, text, SMALL, Ink.Text.color());
        }
    }

    private method(bool) isMoving() { return ui.isDragging() && ui.heldId().startsWith("object ") && !isRunning() && chosenIds.length > 0; }

    private method unfold(e: Entity, depth: int, rows: Row[]) {
        if (e.isGone) { return; }
        rows.push(Row { entity: e, depth: depth });
        if (folded[e.id] ?? false) { return; }
        for (let c in e.children()) { unfold(c, depth + 1, rows); }
    }

    private method row(r: Row, a: Area) {
        let e = r.entity;
        let isMine = isChosen(e);
        let place = area(a.x + 4, a.y, a.width - 8, a.height);
        if (isMine) { ui.box(place, Ink.HotDark.color(), 4); } else if (ui.isOver(a) && !ui.isBusy()) { ui.box(place, Ink.Raised.color(), 4); }
        let inside = place.afterLeft(6 + r.depth * 15);
        let arrow = inside.atLeft(16);
        if (e.children().length > 0) {
            ui.label(arrow, if (folded[e.id] ?? false) "▸" else "▾", SMALL, Ink.Pale.color());
            if (ui.wasClicked(arrow)) { folded[e.id] = !(folded[e.id] ?? false); return; }
        }
        badge(e, inside.x + 23, inside.y + inside.height / 2);
        let words = inside.afterLeft(36);
        if (renaming == e.id) {
            ui.field("rename", words, e.name, "", s => change("Renommer", "", () => { e.name = s; }));
            if (ui.isWriting()) { return; }
            ui.focus("rename");
            renaming = null;
            isNaming = true;
            return;
        }
        if (isNaming && isMine) {
            ui.field("rename", words, e.name, "", s => change("Renommer", "", () => { e.name = s; }));
            if (!ui.isWriting()) { isNaming = false; }
            return;
        }
        ui.label(words, e.name, NORMAL, (if (isMine) Ink.Text else Ink.Text).color());
        if (ui.wasDoubleClicked(place)) { stage.focus(this); return; }
        if (ui.wasRightClicked(place)) {
            if (!isMine) { choose(e, false); }
            let names = ["Renommer", "Dupliquer", "Ajouter dedans...", "", "Se rapprocher", "", "Effacer"];
            let x = ui.x;
            let y = ui.y;
            ui.menu(x, y, 160, names, -1, i => {
                match (names[i]) {
                    "Renommer" => { renaming = e.id; }
                    "Dupliquer" => duplicate();
                    "Ajouter dedans..." => askObject(x, y, e);
                    "Se rapprocher" => stage.focus(this);
                    else => delete();
                }
            });
            return;
        }
        let isMore = ui.input.isDown(Key.Control);
        if (ui.wasClicked(place)) {
            if (ui.input.isDown(Key.Shift) && chosenIds.length > 0) { range(e); } else if (isMore || !isMine) { choose(e, isMore); }
        }
        ui.hold("object ${e.id}", place);
        if (isMoving() && a.has(ui.x, ui.y) && !chosen().any(c => c == e || e.isIn(c))) {
            // Dans l'objet, ou entre deux.
            let part = (ui.y - a.y) / a.height;
            if (part < 0.28) { dropAt = Drop { parent: e.parent(), rank: world.rankOf(e) }; ui.rect(area(inside.x, a.y - 1, inside.width, 2), Ink.Hot.color()); }
            else if (part > 0.72 && e.children().length == 0) { dropAt = Drop { parent: e.parent(), rank: world.rankOf(e) + 1 }; ui.rect(area(inside.x, a.bottom() - 1, inside.width, 2), Ink.Hot.color()); }
            else { dropAt = Drop { parent: e, rank: e.children().length }; ui.frame(place, Ink.Hot.color(), 4); }
        }
    }
    private var isNaming: bool = false;

    // Du dernier choisi jusqu'à celui-ci.
    private method range(e: Entity) {
        let all = world.all().map(x => x.id);
        let a = all.indexOf(chosenIds.last()) ?? 0;
        let b = all.indexOf(e.id) ?? 0;
        for (let i in min(a, b)..max(a, b)) { if (!chosenIds.contains(all[i])) { chosenIds.push(all[i]); } }
    }

    // Une pastille à la couleur de l'objet.
    private method badge(e: Entity, x: double, y: double) {
        if (let s = e.get<Shape>()) {
            match (s.form) {
                Ball => ui.circle(x, y, 5, s.color);
                Cone => ui.triangle(x, y - 6, x - 5.5, y + 5, x + 5.5, y + 5, s.color);
                Plane => ui.box(area(x - 6, y - 2, 12, 5), s.color, 1);
                Tube => ui.box(area(x - 4, y - 5.5, 8, 11), s.color, 3);
                Box => ui.box(area(x - 5, y - 5, 10, 10), s.color, 1.5);
            }
            return;
        }
        let mark = if (e.get<Lamp>() != null) "☀" else if (e.get<Eye>() != null) "◉" else if (e.get<Figure>() != null) "◆" else "◇";
        ui.centered(area(x - 8, y - 8, 16, 16), mark, SMALL, if (let l = e.get<Lamp>()) l.color else Ink.Pale.color());
    }

    // Donne les objets choisis à porter à un autre, sans qu'ils bougent.
    private method move(d: Drop) {
        let all = tops();
        change("Ranger", "", () => {
            var rank = d.rank;
            for (let e in all) {
                let pose = e.pose();
                if (e.parent() == d.parent && world.rankOf(e) < rank) { rank--; }
                world.put(e, d.parent, rank);
                e.poseAs(pose);
                rank++;
            }
        });
    }

    // --- En bas : les fichiers et le journal ---

    private method below(a: Area) {
        ui.rect(a, Ink.Panel.color());
        for (let i, name in ["Fichiers", "Journal"]) {
            let t = area(a.x + 10 + i * 82, a.y + 4, 78, 24);
            if (ui.isOver(t)) { ui.show(Pointer.Hand); }
            ui.centered(t, name, NORMAL, (if (tab == i) Ink.Text else Ink.Faint).color());
            if (tab == i) { ui.rect(area(t.x + 8, t.bottom() - 1, t.width - 16, 2), Ink.Hot.color()); }
            if (ui.wasClicked(t)) { tab = i; }
        }
        let inside = a.belowTop(32);
        if (tab == 1) {
            if (ui.button(area(a.right() - 84, a.y + 5, 74, 22), "Vider")) { notes.clear(); }
            ui.scroll("notes", inside, notes.length * 19.0 + 6, (offset, b) => {
                for (let i, n in notes) {
                    let y = b.y + i * 19 - offset;
                    if (y < b.y - 19 || y > b.bottom()) { continue; }
                    let line = area(b.x, y, b.width, 19);
                    let at = if (n.isBad) sourceIn(n.text) else null;
                    if (at != null && ui.isOver(line) && !ui.isBusy()) { ui.rect(line, Ink.Raised.color()); ui.show(Pointer.Hand); }
                    ui.text(b.x + 12, y + 2, n.time, SMALL, Ink.Faint.color());
                    ui.typed(b.x + 76, y + 2, n.text, SMALL, (if (n.isBad) Ink.Bad else Ink.Text).color());
                    if (at != null && ui.wasClicked(line)) { edit(folder + at.file, at.line); }
                }
            });
            return;
        }
        if (ui.button(area(a.right() - 276, a.y + 5, 118, 22), "Nouvelle scène")) { unlessLost(() => newScene()); }
        if (ui.button(area(a.right() - 152, a.y + 5, 142, 22), "Nouveau composant")) { askNewPart(); }
        let shown = files.filter(f => isScene(f) || isImage(f) || isModel(f) || f.endsWith(".gp") && f != "components.gp");
        let columns = max(1, int((inside.width - 16) / 210));
        ui.scroll("files", inside, ceil(double(shown.length) / columns) * 28.0 + 8, (offset, b) => {
            for (let i, f in shown) { file(f, area(b.x + 10 + i % columns * 210, b.y + 4 + i / columns * 28 - offset, 204, 25)); }
        });
    }

    private method file(f: string, a: Area) {
        let isHot = ui.isOver(a) && !ui.isBusy();
        ui.box(a, (if (f == path) Ink.HotDark else if (isHot) Ink.Hover else Ink.Raised).color(), 4);
        let mark = if (isScene(f)) "▣" else if (isImage(f)) "▨" else if (isModel(f)) "◆" else "≡";
        ui.centered(a.atLeft(26), mark, NORMAL, (if (isScene(f)) Ink.Hot else Ink.Pale).color());
        ui.label(a.afterLeft(26).beforeRight(6), f, SMALL, Ink.Text.color());
        ui.explain(a, if (isScene(f)) "Un clic ouvre cette scène" else if (isImage(f)) "Un clic la colle sur la forme choisie" else if (isModel(f)) "Un clic l'ajoute à la scène" else "Un clic l'ouvre dans ton éditeur de texte");
        if (isHot) { ui.show(Pointer.Hand); }
        if (!ui.wasClicked(a)) { return; }
        if (isScene(f)) { if (f != path) { unlessLost(() => load(f)); } }
        else if (isModel(f)) { change("Ajouter un modèle", "", () => { added(baseOf(f), null, vec(1, 1, 1), ["Figure"]).get<Figure>()!.file = f; }); }
        else if (isImage(f)) { change("Coller une image", "", () => { for (let e in chosen()) { paste(e, f); } }); }
        else { edit(folder + f, 1); }
    }

    // Colle cette image sur la forme d'un objet, que sa classe soit du moteur ou du jeu.
    private method paste(e: Entity, picture: string) {
        for (let i, p in e.all().copy()) {
            if (!(shown(p) is Shape)) { continue; }
            let data = world.dataOf(p);
            data.fields()["picture"] = Json.Text(picture);
            e.replace(i, world.read(world.kindOf(p), data));
        }
    }

    method newScene() {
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

// Une ligne de la liste des objets, et où poser ceux que l'on déplace.
private struct Row { entity: Entity; depth: int; }
private struct Drop { parent: Entity?; rank: int; }

private method(bool) isScene(f: string) { return f.startsWith("scenes/") && f.endsWith(".json"); }
private method(bool) isImage(f: string) { let l = f.toLower(); return l.endsWith(".png") || l.endsWith(".jpg") || l.endsWith(".jpeg"); }
private method(bool) isModel(f: string) { let l = f.toLower(); return l.endsWith(".glb") || l.endsWith(".gltf") || l.endsWith(".obj"); }
private method(bool) isLetter(c: char) { return c >= 'a' && c <= 'z' || c >= 'A' && c <= 'Z' || c >= '0' && c <= '9'; }

// Où mène une ligne du journal comme « ╭─ Erreur ── spin.gp:9:13 ».
private struct Source { file: string; line: int; }
private method(Source?) sourceIn(text: string) {
    let from = (text.lastIndexOf("── ") ?? return null) + 3;
    let parts = text.substring(from, text.length).split(":");
    if (parts.length < 2 || !parts[0].endsWith(".gp")) { return null; }
    return Source { file: parts[0], line: parts[1].trim().toInt() ?? return null };
}

// « 3.14159 » devient « 3.1 ».
private method(string) shortTime(x: double) { return "${round(x * 10) / 10.0}"; }

// À part, pour ne pas figer l'éditeur.
private method openSource(path: string, line: int) { start(() => { openAt(path, line); }); }

// « modeles/robot.glb » devient « robot ».
private method(string) baseOf(f: string) {
    let from = (f.lastIndexOf("/") ?? -1) + 1;
    return f.substring(from, f.lastIndexOf(".") ?? f.length);
}
