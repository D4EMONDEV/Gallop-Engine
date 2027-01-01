// L'éditeur : une scène que l'on assemble, que l'on règle et que l'on essaie sur-le-champ.
//
// Il ne connaît pas les classes du jeu : les sources lui en donnent les noms, les champs et les commentaires (guide.gp), et le jeu lui-même, une fois construit,
// ce que contient un composant neuf. Le jeu que l'on essaie tourne dans son propre programme (play.gp) ; une faute n'arrête que lui.
import blocks;
import audio;
import core;
import editor.bar;
import editor.code.codes;
import editor.code.page;
import editor.code.tracker;
import editor.controls;
import editor.doc;
import editor.docks;
import editor.effects;
import editor.export;
import editor.faults;
import editor.files;
import editor.guide;
import editor.hearing;
import editor.inspector;
import editor.journal;
import editor.known;
import editor.look;
import editor.meter;
import editor.options;
import editor.panels;
import editor.play;
import editor.project;
import editor.search;
import editor.shipping;
import editor.stage;
import editor.steps;
import editor.things;
import links;
import maths.space;
import physics;
import platform.controls;
import platform.screen;
import platform.system;
import platform.wire;
import runtime.aim;
import runtime.kinds;
import saves;
import scene;
import settings;
import vehicle;
import widgets;

let NEW_SCRIPT = "Nouveau script...";

// « règles du jeu » devient ReglesDuJeu : une classe, et un fichier, sans accent ni espace.
private method(string) classNameOf(text: string) {
    var name = "";
    for (let word in text.split(" ")) {
        var isFirst = true;
        for (let c in word) {
            let p = plain("${c}");
            if (!p.all(x => isLetter(x)) || name == "" && c >= '0' && c <= '9') { continue; }
            name += if (isFirst || "${c}" != "${c}".toLower()) p.toUpper() else p;
            isFirst = false;
        }
    }
    return name;
}

test "un nom de script se lit comme une classe" {
    check(classNameOf("door") == "Door" && classNameOf("règles du jeu") == "ReglesDuJeu" && classNameOf("GoalKeeper") == "GoalKeeper" && classNameOf("2 niveau 3 !") == "Niveau3");
}

private let CHECK = 0.5;                    // tous les combien regarder si une source a changé, en secondes
private let RESCUE = 20;                    // et mettre à l'abri ce qui n'est pas enregistré
private let MOST_LEAVING = 2;               // combien à la fois
private let GRACE = 2.0;                    // combien de temps gallop a pour ranger après un jeu suivi pas à pas
private let WAIT = 0.009;                   // combien de temps une image attend celle du jeu, avant de montrer celle d'avant

// Ce que l'éditeur garde d'une fois à l'autre.
struct Session {
    docs: SavedDoc[] = [];                  // les onglets du milieu
    shown: int = 0;                         // et celui que l'on voyait
    docks: Dock[] = [];                     // où sont les panneaux ; vide : à leur place habituelle
    panels: int = 4;                        // et combien l'éditeur en connaissait
    codes: SavedPage[] = [];                // les onglets de code,
    code: string = "";                      // celui que l'on voyait, s'il était devant la scène,
    letters: double = 13;                   // et la taille de leurs lettres
    stops: SavedStop[] = [];                // les points d'arrêt,
    watched: string[] = [];                 // et ce que l'on surveille quand le jeu y est
}

// Un jeu suivi pas à pas que l'on vient d'arrêter : gallop efface encore ce qu'il avait construit.
private struct Leaving { play: Play; wire: Wire; until: double; }

class Editor {
    let screen: Screen;
    let ui: Ui;
    var guide: Guide = Guide { };
    let stage: Stage;
    let folder: string;                     // le dossier du projet, avec un / à la fin
    let name: string;
    var world: World;                       // celui que l'on voit : la scène, l'objet modèle, ou le reflet du jeu en cours
    var docs: Doc[] = [];                   // les onglets du milieu,
    var doc: Doc;                           // et celui de devant
    let codes: Codes;                       // ceux de code : l'un d'eux peut être devant la scène
    var play: Play? = null;                 // le jeu en cours
    var elapsed: double = 0;
    var isStepped: bool = false;            // les poignées avancent par pas ; Ctrl fait l'inverse
    var isLazy: bool = false;               // ne construit le jeu que pour jouer, et non dès l'ouverture : pour les essais
    let hearing: Hearing;                   // un son que l'on écoute sans jouer
    var isMuted: bool;                      // le jeu se joue en silence
    var isHelped: bool = true;              // Gallop suit ce que l'on écrit : « gallop lsp » tourne à côté
    var elsewhere: (string) => void = path => openSource(path);                     // comment ouvrir une source dans un autre éditeur,
    var reach: (string) => void = path => { start(() => { open(path); }); };         // montrer un fichier ou un dossier hors d'ici,
    var discard: (string) => bool = path => moveToTrash(path);                      // et mettre un fichier à la corbeille
    let docks: Docks = Docks { };
    var files: string[] = [];               // ceux du projet
    var options: ProjectSettings = ProjectSettings { };     // ses réglages : projet.blocks
    private var optionsText: string? = null;                // tel qu'on l'a lu
    var isPaused: bool = false;
    let faults: Faults = Faults { };        // les erreurs de la dernière construction, ou de la dernière partie
    private let meter: Meter = Meter { };
    private let steps: Steps = Steps { };
    let bar: Bar = Bar { };
    private let things: Things = Things { };
    private let inspector: Inspector = Inspector { };
    let fileList: Files;
    private let notes: Journal = Journal { };
    private let known: Known = Known { };   // les composants du jeu
    private var copied: string[] = [];      // les objets que l'on a copiés
    private var before: Doc? = null;        // l'onglet d'où l'on a lancé le jeu, si ce n'était pas une scène
    private var beforeCode: Page? = null;   // ou si c'était du code
    private var filesAt: double = 0;        // quand les relire
    private var dates: string = "";         // celles des sources
    private var building: Task<int>? = null;
    private var exporting: Task<Shipment>? = null;
    private var isBuilt: bool = false;      // le jeu construit est celui des sources d'aujourd'hui
    private var isWaiting: bool = false;    // on veut jouer dès qu'il le sera,
    private var wantsSteps: bool = false;   // et pas à pas, même sans point d'arrêt
    private var haltedPage: Page? = null;   // le code où le jeu s'est arrêté, quand on regardait le jeu : on y revient ensuite
    private var leaving: Leaving[] = [];
    private var rescued: int = 0;           // combien de changements étaient déjà à l'abri
    private var rescueAt: double = 0;
    private var isQuitting: bool = false;

    constructor(folder: string, name: string, isHidden: bool) {
        this.folder = folder;
        this.name = name;
        let h = Hearing { };
        h.isSilent = isHidden;
        hearing = h;
        isMuted = isHidden;
        fileList = Files(folder, f => h.isPlaying(f));
        codes = Codes(folder);
        let s = Screen("${name} - Gallop Engine", 1440, 860, isHidden);
        screen = s;
        let u = Ui(s);
        ui = u;
        stage = Stage(u.front);
        let w = newWorld(s.input);
        world = w;
        let d = Doc(w, "");
        doc = d;
        docs = [d];
        stage.view.files.folder = folder;
        learn();
        known.prepare(w, folder);
        takeOptions();
    }

    // Relit projet.blocks : les scènes se montrent comme le jeu les montrera.
    private method takeOptions() {
        optionsText = readFile(folder + PROJECT_FILE);
        try { options = optionsOf(folder); } catch (e: EngineError) { note(e.message, true); }
        for (let d in docs) { d.world.graphics = options.graphics; }
    }
    method keepOptions(s: ProjectSettings) {
        try { saveProject(folder + PROJECT_FILE, s); } catch (e: EngineError) { note(e.message, true); return; }
        takeOptions();
    }

    // Relit ce que les sources, et le jeu construit, disent des composants.
    private method learn() {
        known.learn(folder);
        guide = known.guide;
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
        if (isBad) { docks.show(Pane.Journal); }
    }
    method(string) journal() { return notes.text(); }

    // --- Ce qui est choisi ---

    method(bool) isChosen(e: Entity) { return doc.chosen.contains(e.id); }
    method(Entity[]) chosen() {
        let all: Entity[] = [];
        for (let id in doc.chosen) { if (let e = world.find(id)) { if (!e.isGone && !e.isScene()) { all.push(e); } } }
        return all;
    }

    // Les mêmes, sans ceux que porte un autre objet choisi.
    method(Entity[]) tops() {
        let all = chosen();
        return all.filter(e => !all.any(o => e.isIn(o)));
    }

    // `isMore` l'ajoute aux autres, ou l'en retire.
    method choose(e: Entity?, isMore: bool) {
        inspector.isSun = false;
        if (e == null) { if (!isMore) { doc.chosen = []; } return; }
        if (e.isScene()) { chooseScene(); return; }
        if (isSceneChosen()) { doc.chosen = []; }               // la scène ne se choisit que seule
        if (!isMore) { doc.chosen = [e.id]; }
        else if (let i = doc.chosen.indexOf(e.id)) { doc.chosen.removeAt(i); }
        else { doc.chosen.push(e.id); }
        things.unfold(e);
    }
    method chooseAll() { doc.chosen = world.all().map(e => e.id); }

    // La scène elle-même, pour ses scripts : ce n'est pas un objet, et rien ne la déplace, ne la copie ni ne l'efface.
    method chooseScene() { inspector.isSun = false; doc.chosen = [0]; }
    method(bool) isSceneChosen() { return doc.chosen == [0]; }

    // Ce que montrent les réglages : les objets choisis, ou la scène.
    method(Entity[]) edited() { return if (isSceneChosen()) [world.scene()] else chosen(); }

    // Ni un objet, ni le ciel : le soleil.
    method chooseSun() { doc.chosen = []; inspector.isSun = true; }
    method(bool) isSunChosen() { return doc.chosen.length == 0 && inspector.isSun; }

    // Montre ce composant de l'objet choisi dans les réglages.
    method reveal(kind: string) { docks.show(Pane.Settings); inspector.reveal(kind); }

    // Du dernier choisi jusqu'à celui-ci.
    method chooseTo(e: Entity) {
        let all = world.all().map(x => x.id);
        let a = all.indexOf(doc.chosen.last()) ?? 0;
        let b = all.indexOf(e.id) ?? 0;
        for (let i in min(a, b)..max(a, b)) { if (!doc.chosen.contains(all[i])) { doc.chosen.push(all[i]); } }
    }

    method rename() { let all = chosen(); if (all.length > 0) { docks.show(Pane.Things); things.rename(all.last()); } }

    // --- Changer la scène ---

    method(bool) isRunning() { return play != null; }

    // Fait un changement, que l'on pourra annuler. Deux changements de suite avec la même clé n'en font qu'un : un nombre que l'on fait glisser.
    method change(what: string, key: string, action: () => void) {
        if (isRunning()) { attempt(() => nudge(action)); return; }          // pendant le jeu, un réglage n'est qu'un essai
        doc.touch(what, key);
        attempt(action);
        if (doc.isTemplate()) { keepWhole(); }
        keepApart();
    }

    // Change les objets choisis, sans le retenir : le changement a déjà commencé.
    method nudge(action: () => void) {
        doc.edits++;
        if (let p = play) { p.change(edited(), action); } else { action(); }
    }

    // Retient la scène telle qu'elle est : un changement commence.
    method touch(what: string) { if (!isRunning()) { doc.touch(what, ""); } }

    private method attempt(action: () => void) {
        try { action(); } catch (e: JsonError) { note(e.message, true); } catch (e: BlocksError) { note(e.message, true); } catch (e: EngineError) { note(e.message, true); }
    }

    // Un modèle est un seul objet, qui porte les autres.
    private method keepWhole() {
        let tops = world.tops().copy();
        if (tops.length == 0) { doc.refuse(); note("« ${doc.title()} » est cet objet : il ne s'efface pas d'ici", true); return; }
        for (let e in tops.slice(1, tops.length)) {
            let pose = e.pose();
            world.put(e, tops[0], null);
            e.poseAs(pose);
        }
    }

    // Ni un modèle ni une scène ne peuvent se contenir eux-mêmes.
    private method keepApart() {
        if (doc.path == "") { return; }
        let isSafe: bool[string] = [];
        for (let e in world.all()) {
            if (e.template == "" || e.lost != null || (isSafe[e.template] ?? false)) { continue; }
            if (world.isMadeOf(e.template, doc.path)) {
                doc.refuse();
                note("${if (isScene(doc.path)) "Une scène" else "Un modèle"} ne peut pas se contenir ${if (isScene(doc.path)) "elle" else "lui"}-même : « ${doc.title()} » y serait dans « ${doc.title()} »", true);
                return;
            }
            isSafe[e.template] = true;
        }
    }

    // Dans un code, ce que l'on y a tapé ; ailleurs, ce que l'on a fait à la scène.
    method undoLast() {
        if (let p = codeInHand()) { p.text.undoLast(); return; }
        if (!isRunning()) { if (let what = doc.undoLast()) { note("Annulé : ${what.toLower()}", false); } }
    }
    method redoLast() {
        if (let p = codeInHand()) { p.text.redoLast(); return; }
        if (!isRunning()) { if (let what = doc.redoLast()) { note("Refait : ${what.toLower()}", false); } }
    }
    method(string?) undoName() { return if (let p = codeInHand()) (if (p.text.canUndo()) "la frappe" else null) else if (isRunning()) null else doc.undoName(); }
    method(string?) redoName() { return if (let p = codeInHand()) (if (p.text.canRedo()) "la frappe" else null) else if (isRunning()) null else doc.redoName(); }
    method(bool) hasChanged() { return (codes.front?.isChanged ?? false) || doc.isChanged && !isRunning(); }

    // Le code de devant, si c'est lui qui reçoit le clavier.
    method(Page?) codeInHand() { return if (codes.front?.isFocused ?? false) codes.front else null; }

    // Le titre de la fenêtre dit ce que l'on a devant soi, et si cela a changé.
    private method title() {
        let isChanged = if (let p = codes.front) p.isChanged else doc.isChanged;
        let what = if (let p = codes.front) p.path else if (doc.path == "") "Sans nom" else doc.path;
        let new = "${if (isChanged) "• " else ""}${what} - ${name} - Gallop Engine";
        if (new != titled) { titled = new; screen.rename(new); }
    }
    private var titled: string = "";

    // --- Des objets ---

    method(Component) newPart(kind: string) { return world.read(kind, parseJson("{}")); }

    method(Entity) added(name: string, parent: Entity?, size: Vec3, kinds: string[]) {
        let e = world.add(name, if (parent == null) stage.spot() else vec(0, 0, 0), parent);
        e.scale = size;
        if (kinds.contains("Shape") && parent == null) { e.position.y += size.y / 2; }
        for (let k in kinds) { e.add(newPart(k)); }
        choose(e, false);
        return e;
    }

    // Le menu des nouveaux objets.
    method askObject(x: double, y: double, parent: Entity?) {
        let names = ["Cube", "Boule", "Cylindre", "Cône", "Sol", "Caisse qui tombe", "Zone", "Son", "", "Élément d'écran...", "Particules...", "", "Objet modèle...", "Scène...", "Fichier 3D...", "", "Lampe", "Projecteur", "", "Joueur", "Voiture", "Caméra", "Vide"];
        ui.menu(x, y, 170, names, -1, i => {
            if (names[i] == "Élément d'écran...") { askWidget(x, y, parent); return; }
            if (names[i] == "Particules...") { askEffect(x, y, parent); return; }
            if (names[i] == "Objet modèle...") {
                let all = files.filter(f => isTemplate(f));
                if (all.length == 0) { note("Le projet n'a aucun objet modèle : un clic droit sur un objet de la scène en fait un", true); return; }
                ui.menu(x, y, 200, all.map(f => baseOf(f)), -1, k => addCopy(all[k], parent, null));
                return;
            }
            if (names[i] == "Scène...") {
                let all = files.filter(f => isScene(f) && f != doc.path);
                if (all.length == 0) { note("Le projet n'a pas d'autre scène que celle-ci", true); return; }
                ui.menu(x, y, 200, all.map(f => baseOf(f)), -1, k => addCopy(all[k], parent, null));
                return;
            }
            if (names[i] == "Fichier 3D...") { chooseFile(area(x, y, 200, ROW), Sort.Model, f => addModel(f, parent, null)); return; }
            change("Ajouter « ${names[i]} »", "", () => {
                match (names[i]) {
                    "Cube" => { added("Cube", parent, vec(1, 1, 1), ["Shape", "Collider"]); }
                    "Boule" => { added("Boule", parent, vec(1, 1, 1), ["Shape", "Collider"]).get<Shape>()!.form = Form.Sphere; }
                    "Cylindre" => { added("Cylindre", parent, vec(1, 1, 1), ["Shape", "Collider"]).get<Shape>()!.form = Form.Cylinder; }
                    "Cône" => { added("Cône", parent, vec(1, 1, 1), ["Shape", "Collider"]).get<Shape>()!.form = Form.Cone; }
                    "Sol" => {
                        let e = added("Sol", parent, vec(20, 1, 20), ["Shape", "Collider"]);
                        e.position.y -= 1;
                        e.get<Shape>()!.hasGrid = true;
                    }
                    "Caisse qui tombe" => {
                        let s = added("Caisse", parent, vec(1, 1, 1), ["Shape", "RigidBody"]).get<Shape>()!;
                        s.color = rgb(196, 140, 84);
                        s.roughness = 0.8;
                    }
                    "Zone" => { let e = added("Zone", parent, vec(2, 2, 2), ["Trigger"]); if (parent == null) { e.position.y += 1; } }
                    "Son" => { let e = added("Son", parent, vec(1, 1, 1), ["AudioSource"]); if (parent == null) { e.position.y += 1; } }
                    "Lampe" => { let e = added("Lampe", parent, vec(1, 1, 1), ["Light"]); if (parent == null) { e.position.y += 3; } }
                    "Projecteur" => {
                        let e = added("Projecteur", parent, vec(1, 1, 1), ["Light"]);
                        let l = e.get<Light>()!;
                        l.spotAngle = 45;
                        l.intensity = 20;
                        if (parent == null) { e.position.y += 4; }
                    }
                    "Joueur" => {
                        let e = added("Joueur", parent, vec(1, 1, 1), ["CharacterController", "Camera"]);
                        e.position.y += 0.9;
                        e.get<Camera>()!.height = 0.7;
                    }
                    "Voiture" => addCar(parent);
                    "Caméra" => { let e = added("Caméra", parent, vec(1, 1, 1), ["Camera"]); if (parent == null) { e.poseAs(posed(stage.camera.position, vec(stage.camera.pitch, stage.camera.yaw, 0), vec(1, 1, 1))); } }
                    else => { added("Objet", parent, vec(1, 1, 1), []); }
                }
            });
        });
    }

    // Une voiture prête à rouler, que l'on habille ensuite : son corps, ce que l'on en voit, et quatre roues. Sa taille reste 1 : ses roues tourneraient de travers.
    // Ce qui se pose à l'écran : dans le menu ou le panneau choisi, s'il y en a un.
    method askWidget(x: double, y: double, parent: Entity?) {
        let names = ["Menu de pause", "Écran d'accueil", "", "Texte", "Bouton", "Compteur", "Chronomètre", "Barre", "Image", "", "Panneau", "Groupe"];
        ui.menu(x, y, 190, names, -1, i => change("Ajouter « ${names[i]} »", "", () => addWidget(names[i], parent)));
    }

    // Ce qui brûle, fume, pleut ou explose.
    method askEffect(x: double, y: double, parent: Entity?) {
        let names = effects();
        ui.menu(x, y, 190, names, -1, i => change("Ajouter « ${names[i]} »", "", () => addEffect(this, names[i], parent)));
    }

    private method addWidget(name: string, parent: Entity?) {
        // Un score se voit pendant le jeu : il n'entre pas de lui-même dans un menu.
        let isScore = name is "Compteur" or "Chronomètre" or "Barre";
        let near = screenHolder();
        let home = parent ?? (if (isScore && near?.get<Menu>() != null) null else near);
        // Un menu se pose sur tout l'écran, à moins qu'on ne le demande ailleurs.
        let put = (name: string, to: Entity?, kind: string) => { let e = added(name, to, vec(1, 1, 1), [kind]); e.position = vec(0, 0, 0); return e; };
        let button = (menu: Entity, text: string, action: ButtonAction) => {
            let b = put(text, menu, "Button").get<Button>()!;
            b.text = text;
            b.action = action;
            b.width = 300;
            b.height = 56;
            return b;
        };
        match (name) {
            "Menu de pause", "Écran d'accueil" => {
                let isHome = name == "Écran d'accueil";
                let menu = put(name, parent, "Menu");
                let m = menu.get<Menu>()!;
                m.layout = Layout.Column;
                m.gap = 14;
                let title = put("Titre", menu, "Label").get<Label>()!;
                title.text = if (isHome) this.name else "Pause";
                title.size = if (isHome) 72 else 44;
                if (isHome) {
                    m.isOpen = true;
                    m.control = "";
                    m.pausesGame = false;
                    m.radius = 0;
                    m.color = rgb(18, 22, 30);
                    button(menu, "Jouer", ButtonAction.LoadScene).scene = files.find(f => isScene(f) && f != doc.path) ?? "";
                } else {
                    m.width = 400;
                    m.height = 340;
                    button(menu, "Reprendre", ButtonAction.CloseMenu);
                    button(menu, "Recommencer", ButtonAction.Restart);
                }
                button(menu, "Quitter", ButtonAction.Quit);
                choose(menu, false);
            }
            "Texte" => { put("Texte", home, "Label"); }
            "Bouton" => { let b = put("Bouton", home, "Button").get<Button>()!; b.width = 240; b.height = 56; }
            "Compteur" => { let c = put("Score", home, "Counter").get<Counter>()!; c.prefix = "Score : "; if (home == null) { c.anchor = Anchor.TopLeft; c.x = 30; c.y = 24; } }
            "Chronomètre" => { let t = put("Chronomètre", home, "Timer").get<Timer>()!; t.size = 44; if (home == null) { t.anchor = Anchor.Top; t.y = 20; } }
            "Barre" => { let b = put("Barre", home, "ProgressBar").get<ProgressBar>()!; if (home == null) { b.anchor = Anchor.BottomLeft; b.x = 30; b.y = -30; } }
            "Image" => { let p = put("Image", home, "Picture").get<Picture>()!; p.file = files.find(f => isImage(f)) ?? ""; }
            "Panneau" => { let p = put("Panneau", home, "Panel").get<Panel>()!; p.width = 480; p.height = 320; }
            else => { put("Groupe", home, "Widget"); }
        }
    }
    // Celui qui recevra un nouvel élément : le panneau choisi, ou celui qui porte ce que l'on a choisi.
    private method(Entity?) screenHolder() {
        if (chosen().length == 0) { return null; }
        let e = chosen().last();
        let w = e.get<Widget>() ?? return null;
        if (w is Panel || lookOf(e).sign == Sign.Screen) { return e; }
        return if (let p = e.parent()) (if (p.get<Widget>() != null) p else null) else null;
    }

    private method addCar(parent: Entity?) {
        let car = added("Voiture", parent, vec(1, 1, 1), ["RigidBody", "VehicleController"]);
        let b = car.get<RigidBody>()!;
        b.shape = ColliderShape.Box;
        b.size = vec(1.8, 0.5, 4);
        b.center = vec(0, 0.55, 0);
        b.mass = 1200;
        b.centerOfMass = vec(0, -0.25, 0);
        let piece = (name: string, at: Vec3, size: Vec3, kinds: string[], color: Color) => {
            let e = added(name, car, size, kinds);
            e.position = at;
            e.get<Shape>()!.color = color;
            return e;
        };
        piece("Carrosserie", vec(0, 0.55, 0), vec(1.8, 0.5, 4), ["Shape"], rgb(214, 60, 48)).get<Shape>()!.material = Material.Polished;
        piece("Habitacle", vec(0, 1, 0.25), vec(1.5, 0.45, 1.9), ["Shape", "Collider"], rgb(40, 44, 52)).get<Shape>()!.material = Material.Polished;
        for (let isFront in [true, false]) {
            for (let isLeft in [true, false]) {
                let name = "Roue ${if (isFront) "avant" else "arrière"} ${if (isLeft) "gauche" else "droite"}";
                let e = piece(name, vec(if (isLeft) -0.85 else 0.85, 0.35, if (isFront) -1.3 else 1.3), vec(0.7, 0.25, 0.7), ["Shape", "WheelCollider"], rgb(30, 30, 32));
                e.rotation = vec(0, 0, 90);
                e.get<Shape>()!.form = Form.Cylinder;
                e.get<WheelCollider>()!.isSteering = isFront;
            }
        }
        choose(car, false);
    }

    // `at` : où dans le monde ; null, devant la caméra.
    private method addModel(file: string, parent: Entity?, at: Vec3?) {
        change("Ajouter « ${baseOf(file)} »", "", () => {
            let e = added(baseOf(file), parent, vec(1, 1, 1), ["Model"]);
            e.get<Model>()!.file = file;
            if (at != null) { e.moveTo(at); }
        });
    }

    // Un objet qui fait entendre ce son. Il commence avec le jeu.
    private method addSound(file: string, parent: Entity?, at: Vec3?) {
        change("Ajouter « ${baseOf(file)} »", "", () => {
            let e = added(baseOf(file), parent, vec(1, 1, 1), ["AudioSource"]);
            e.get<AudioSource>()!.file = file;
            if (at != null) { e.moveTo(at); }
            if (parent == null) { e.position.y += 1; }
        });
    }

    // Écoute ce son, ou le fait taire.
    method hear(file: string) { hearing.toggle(stage.view.files, file); }

    // Ce qui déclenche les commandes du jeu.
    method askControls() {
        try {
            let box = ControlsBox(folder);
            let wide = min(860, ui.width - 20);
            let tall = min(620, ui.height - 20);
            ui.open(area((ui.width - wide) / 2, (ui.height - tall) / 2, wide, tall), true, a => box.draw(this, a));
        } catch (e: EngineError) { note(e.message, true); }
    }

    // Le nom du jeu, sa première scène, sa fenêtre, ses images.
    method askOptions() {
        let box = SettingsBox(this);
        let wide = min(900, ui.width - 20);
        let tall = min(700, ui.height - 20);
        ui.open(area((ui.width - wide) / 2, (ui.height - tall) / 2, wide, tall), true, a => box.draw(this, a));
    }

    // Le jeu prêt à donner. On livre ce que l'on a écrit : ce qui a changé s'enregistre d'abord.
    method askExport() {
        unlessLost(docs, codes.pages, () => {
            let box = ExportBox(this);
            let wide = min(620, ui.width - 20);
            let tall = min(430, ui.height - 20);
            ui.open(area((ui.width - wide) / 2, (ui.height - tall) / 2, wide, tall), true, a => box.draw(this, a));
        });
    }
    // Le prépare à côté, pendant que la fenêtre se dessine. Rien d'autre ne construit ce jeu d'ici là.
    method export(isZipped: bool) {
        let here = folder;
        exporting = start(() => tryExport(here, isZipped));
    }
    method(Shipment?) exported() {
        let e = exporting ?? return null;
        if (!e.isDone()) { return null; }
        exporting = null;
        filesAt = 0;
        return e.wait();
    }

    // Un exemplaire de cet objet modèle, posé sur ce que l'on montre ; ou toute une scène, dont le sol reste à sa hauteur.
    private method addCopy(file: string, parent: Entity?, at: Vec3?) {
        change("Ajouter « ${baseOf(file)} »", "", () => {
            let e = world.copyOf(file, at ?? (if (parent == null) stage.spot() else vec(0, 0, 0)), parent);
            if (parent == null && isTemplate(file)) { e.position.y -= bottomOf(e, stage.view.files) - e.position.y; }
            choose(e, false);
        });
    }

    // Ce que l'on peut faire de cet objet.
    method askAbout(e: Entity, x: double, y: double) {
        let items: Item[] = [];
        let acts: (() => void)[] = [];
        let add = (item: Item, act: () => void) => { items.push(item); acts.push(act); };
        let line = () => add(Item { name: "" }, () => { });
        add(Item { name: "Ajouter dedans...", sign: Sign.Plus }, () => askObject(x, y, e));
        line();
        add(Item { name: "Dupliquer", keys: "Ctrl D" }, () => duplicate());
        add(Item { name: "Copier", keys: "Ctrl C" }, () => copy());
        add(Item { name: "Renommer", keys: "F2" }, () => rename());
        add(Item { name: "Effacer", keys: "Suppr" }, () => delete());
        add(Item { name: "Se rapprocher", sign: Sign.Search, keys: "F" }, () => stage.focus(this));
        line();
        if (let h = e.head()) {
            let isStill = !isRunning();
            let isOther = isStill && isDifferent(h);
            let isWhole = isScene(h.template);
            add(Item { name: openName(h.template), sign: if (isWhole) Sign.Scene else Sign.Template, isActive: isStill }, () => openDoc(h.template));
            add(Item { name: if (isWhole) "Revenir à la scène" else "Revenir au modèle", isActive: isOther }, () => renew(h));
            add(Item { name: if (isWhole) "Donner à la scène" else "Donner au modèle", isActive: isOther }, () => teach(h));
            add(Item { name: if (isWhole) "Détacher de la scène" else "Détacher du modèle", isActive: isStill }, () => change("Détacher", "", () => world.detach(h)));
        } else { add(Item { name: "En faire un modèle...", sign: Sign.Template, isActive: !isRunning() && e.lost == null }, () => askTemplate(e)); }
        ui.menu(x, y, 200, items, i => acts[i]());
    }

    // --- Les objets modèles ---

    // Cet exemplaire a-t-il quelque chose de différent de son modèle ?
    method(bool) isDifferent(e: Entity) { return world.isDifferent(e); }

    method askTemplate(e: Entity) {
        askName("Garder « ${e.name} » comme modèle", "pièce, sapin...", e.name.toLower(), "Garder", s => {
            if (!isFileName(s)) { return; }
            let file = "objets/${s}.prefab";
            if (fileExists(folder + file)) { note("« ${file} » existe déjà", true); return; }
            change("En faire un modèle", "", () => { choose(world.toTemplate(e, file), false); });
            filesAt = 0;
            note("${file} est prêt : « ${e.name} » en est le premier exemplaire", false);
        });
    }

    // Remet cet exemplaire comme son modèle.
    method renew(e: Entity) { change(if (isScene(e.template)) "Revenir à la scène" else "Revenir au modèle", "", () => { choose(world.renew(e), false); }); }

    // Donne à son modèle ce que cet exemplaire a de différent.
    method teach(e: Entity) {
        let file = e.template;
        if (docs.any(d => d.path == file && d.isChanged)) { note("Enregistre d'abord « ${baseOf(file)} », qui est ouvert et a changé", true); return; }
        var isDone = false;
        change(if (isScene(file)) "Donner à la scène" else "Donner au modèle", "", () => { choose(world.teach(e), false); isDone = true; });
        if (!isDone) { return; }
        spread(file, doc);
        note("${file} a changé${if (isScene(file)) "" else ", et ses exemplaires avec lui"}", false);
    }

    // Ce modèle, ou cette scène, vient de changer sur le disque : tous ceux qui s'en servent le suivent, sauf cet onglet-là, qui le sait déjà.
    private method spread(file: string, source: Doc) {
        for (let d in docs) {
            if (d == source) { continue; }
            if (d.path == file) { attempt(() => { if (isScene(file)) { d.world.load(folder + file); } else { d.world.loadTemplate(file); } }); }
            else if (d.world.all().any(e => e.template == file)) { d.world.refresh(); }
        }
    }

    // --- Copier ---

    method copy() {
        let all = tops();
        if (all.length > 0) { copied = all.map(e => world.textOf(e)); }
    }
    method cut() { if (tops().length > 0) { copy(); delete(); } }

    // Dans la même scène ou dans une autre, au même endroit du monde.
    method paste() {
        if (copied.length == 0) { return; }
        change("Coller", "", () => { doc.chosen = copied.map(t => world.fromText(t, null, null, true).id); });
    }
    method(bool) hasCopied() { return copied.length > 0; }

    method duplicate() {
        let all = tops();
        if (all.length == 0) { return; }
        change("Dupliquer", "", () => {
            doc.chosen = all.map(e => world.fromText(world.textOf(e), e.parent(), world.rankOf(e) + 1, true).id);
        });
    }

    method delete() {
        let all = tops();
        if (all.length == 0) { return; }
        change("Effacer", "", () => { for (let e in all) { world.delete(e); } });
        doc.chosen = doc.chosen.filter(id => world.find(id) != null);
    }

    // Ajoute ce composant à tous les objets choisis, ou à la scène.
    method addPart(kind: string) { change("Ajouter « ${titleOf(kind)} »", "", () => { for (let e in edited()) { e.add(newPart(kind)); } }); }

    // --- Relier des objets ---

    // Fait choisir un objet de la scène : n'importe lequel, ou l'un de ceux qui ont ce composant.
    method askEntity(kind: string, pick: (Entity) => void) {
        let all = ((if (kind == "Entity") [] else [world.scene()]) + world.all()).filter(e => Inspector.isFit(this, e, kind)).map(e => entityFound(e, e.name, () => pick(e)));
        if (all.length == 0) { note("Aucun objet de la scène n'a de ${titleOf(kind)}", true); return; }
        bar.pick(this, if (kind == "Entity") "Un objet de la scène" else "Un objet qui a ${titleOf(kind)}", all);
    }

    // Fait choisir ce qu'un signal demande : une méthode d'un composant de la scène, ou de cet objet seul. `type` : ce que le signal apporte.
    method askAct(type: string, only: Entity?, pick: (string) => void) {
        let all: Found[] = [];
        for (let e in if (let o = only) [o] else [world.scene()] + world.all()) {
            let isTold: bool[string] = [];
            for (let p in e.all()) {
                let kind = world.kindOf(p);
                for (let a in guide.actsOf(kind)) {
                    let text = Order { entity: e.id, kind: kind, act: a.name }.text();
                    if (a.type != "" && a.type != type || (isTold[text] ?? false)) { continue; }
                    isTold[text] = true;
                    all.push(entityFound(e, "${e.name} : ${actName(kind, a.name)}", () => pick(text)));
                }
            }
        }
        if (all.length == 0) {
            note("${if (let o = only) "« ${o.name} » n'a" else "Rien dans la scène n'a"} de méthode à brancher : écris-en une dans un composant, comme « method ring() { ... } »", true);
            return;
        }
        bar.pick(this, "Que faire quand ce signal est envoyé ?", all);
    }
    private static method(Found) entityFound(e: Entity, name: string, go: () => void) {
        let k = lookOf(e);
        return Found { name: name, detail: if (let p = e.parent()) "dans ${p.name}" else "", sign: k.sign, ink: k.ink, go: go };
    }

    // --- Demander ---

    // Un composant à ajouter à ce qui est choisi : d'abord un script, qu'il soit neuf ou déjà dans le jeu, puis ceux du moteur. Ceux qui sont quelque part ne
    // servent à rien à une scène.
    method askPart(a: Area) {
        let own = guide.parts(false).map(k => k.name);
        let ours = guide.parts(true).map(k => k.name);
        let flat = ours.filter(k => guide.isOf(k, "Widget"));
        let all = [NEW_SCRIPT] + own + [""] + (if (isSceneChosen()) ["AudioSource"] else ours.filter(k => !flat.contains(k)) + [""] + flat);
        ui.menu(a.x, a.bottom() + 2, a.width, all.map(k => Item { name: if (k == "" || k == NEW_SCRIPT) k else titleOf(k), sign: if (k == NEW_SCRIPT) Sign.Plus else null }), i => {
            if (all[i] == NEW_SCRIPT) { askNewPart(true); } else { addPart(all[i]); }
        });
    }

    // Une commande du jeu : « Sauter ». `isOptional` propose aussi de ne pas en avoir.
    method chooseControl(a: Area, isOptional: bool, pick: (string) => void) {
        var names = usualControls().keys();
        try { names = readControls(folder + CONTROLS_FILE).keys(); } catch (e: EngineError) { note(e.message, true); }
        let all = (if (isOptional) ["Aucune"] else []) + names;
        ui.menu(a.x, a.bottom() + 2, a.width, all, -1, i => pick(if (isOptional && i == 0) "" else all[i]));
    }

    // Un fichier du projet : une image, un modèle, un son, une police ou une scène.
    method chooseFile(a: Area, sort: Sort, pick: (string) => void) {
        let all = filesOf(folder).filter(f => isOf(f, sort));
        if (all.length == 0) {
            note(match (sort) {
                Picture => "Le projet n'a aucune image : dépose un .png ou un .jpg dans la fenêtre";
                Model => "Le projet n'a aucun modèle : dépose un .glb, un .gltf ou un .obj dans la fenêtre";
                Sound => "Le projet n'a aucun son : dépose un .ogg ou un .wav dans la fenêtre";
                Font => "Le projet n'a aucune police : dépose un .ttf dans la fenêtre";
                Scene => "Le projet n'a aucune scène : enregistre celle-ci";
            }, true);
            return;
        }
        ui.menu(a.x, a.bottom() + 2, a.width, all, -1, i => pick(all[i]));
    }

    // Un nom que tous les systèmes acceptent pour un fichier ; sinon, le dit.
    private method(bool) isFileName(s: string) {
        if (!s.any(c => "/\\:*?\"<>|".contains(c)) && !s.startsWith(".") && !s.endsWith(".")) { return true; }
        note("« ${s} » ne peut pas nommer un fichier : ni point au début ou à la fin, ni / \\ : * ? \" < > |", true);
        return false;
    }

    // `verb` : ce que dit le bouton.
    method askName(title: string, hint: string, first: string, verb: string, done: (string) => void) {
        var name = first;
        ui.open(area(ui.width / 2 - 200, ui.height / 2 - 70, 400, 128), true, a => {
            ui.label(a.inner(16).atTop(ROW), title, NORMAL, Ink.Text.color());
            ui.field("ask", area(a.x + 16, a.y + 46, a.width - 32, 26), name, hint, s => { name = s; });
            let now = ui.valueOf("ask", name).trim();
            let row = area(a.right() - 212, a.y + 86, 196, 28);
            if (ui.button(row.share(1, 2, 8), "Annuler") || ui.input.wasPressed(Key.Escape)) { ui.close(); return; }
            if (ui.button(row.share(0, 2, 8), verb, true, now != "") || now != "" && ui.input.wasPressed(Key.Enter)) { ui.close(); done(now); }
        });
        ui.focus("ask");
    }

    // Un script : une classe de composants que le jeu écrit. `isGiven` : les objets choisis, ou la scène, l'ont aussitôt.
    method askNewPart(isGiven: bool) {
        let isForScene = isGiven && isSceneChosen();
        let to = if (isGiven && !isRunning()) edited().map(e => e.id) else [];
        let who = if (isForScene) "la scène" else if (to.length == 1) "« ${edited()[0].name} »" else "${to.length} objets";
        askName(if (to.length > 0) "Un nouveau script, pour ${who}" else "Un nouveau script : une classe, dans un fichier à elle", if (isForScene) "Rules, Score..." else "Door, Enemy...", "", "Créer", s => {
            let name = classNameOf(s);
            let file = name.toLower() + ".gp";
            if (name == "" || fileExists(folder + file) || guide.kinds[name] != null) { note("« ${s} » existe déjà, ou ne peut pas nommer une classe", true); return; }
            writeFile(folder + file, if (isForScene) """
                import engine;

                // Ce que fait ce script : l'éditeur montre ce commentaire.
                class ${name} extends Component {
                    var duration: double = 60;              // en secondes

                    // Une fois, quand la scène commence.
                    override method start() {
                        say("C'est parti !");
                        after(duration, () => say("Terminé"));
                    }
                }

                """ else """
                import engine;

                // Ce que fait ce script : l'éditeur montre ce commentaire.
                class ${name} extends Component {
                    var speed: double = 90;                 // en degrés par seconde

                    // À chaque pas du jeu, soixante fois par seconde.
                    override method update(seconds: double) {
                        entity().rotation.y += speed * seconds;
                    }
                }

                """);
            learn();
            if (to.length > 0) { change("Ajouter « ${titleOf(name)} »", "", () => { for (let id in to) { world.find(id)?.add(newPart(name)); } }); }
            note("${file} est prêt${if (to.length > 0) ", et ${who} ${if (to.length > 1) "l'ont" else "l'a"} déjà" else ""}. Le jeu se reconstruit dès que tu l'enregistres.", false);
            edit(file, 1);
        });
    }

    // --- Jouer ---

    // Joue, dès que le jeu est construit tel que le disent les sources.
    method launch() {
        if (isRunning()) { return; }
        // On joue ce que l'on a écrit : le code s'enregistre, et la scène se montre.
        for (let p in codes.pages) { if (p.isChanged && !codes.save(this, p)) { isWaiting = false; return; } }
        filesAt = 0;
        watch();                            // une source vient peut-être de changer
        if (!isBuilt) {
            isWaiting = true;
            if (building == null) { build(); }
            return;
        }
        // Qui lance et arrête sans cesse le pas à pas attend un peu : chaque gallop qui range encore derrière lui prend 240 Mo.
        if (leaving.length >= MOST_LEAVING) { isWaiting = true; return; }
        isWaiting = false;
        // Le jeu lit les modèles dans leurs fichiers. Et depuis un modèle, on joue la dernière scène que l'on a ouverte.
        for (let d in docs.copy()) { if (d.isTemplate() && d.isChanged) { saveDoc(d); } }
        if (doc.isTemplate()) {
            let from = doc;
            show(docs.find(d => !d.isTemplate()) ?? { note("Ouvre une scène pour y jouer", true); return; });
            before = from;
        }
        let text = world.toText();
        let scene = ".engine/play.scene";
        writeFile(folder + scene, text);
        let isStepped = wantsSteps || codes.tracker.stops.any(s => s.isOn);
        wantsSteps = false;
        let args = if (isStepped) codes.tracker.begin(scene) else ["--editor", scene];
        try { play = Play(if (isStepped) "gallop" else gameOf(root()), args, root(), text, ui.front, w => known.prepare(w, folder)); } catch (e: EngineError) { codes.tracker.end(); note(e.message, true); return; }
        hearing.stop();
        world = play!.world;
        beforeCode = codes.front;
        codes.front = null;
        isPaused = false;
        meter.restart();
        wrong = "";
        faults.all = faults.all.filter(f => f.isAdvice);
        // Un écran d'accueil se passe de caméra.
        stage.isGame = world.every<Camera>().length > 0 || world.every<Widget>().length > 0;
        if (!stage.isGame) { note("Aucun objet n'a de caméra (Camera) : le jeu se voit par la caméra de l'éditeur", false); }
        stage.isInHand = stage.isGame;
    }

    // Joue comme le fera le joueur : par la première scène du projet.
    method launchFirst() {
        let first = options.scene;
        if (first == "") { note("Ce projet n'a pas de première scène : choisis-la ici", false); askOptions(); return; }
        openDoc(first);
        if (doc.path == first) { launch(); }
    }

    // Joue en le suivant pas à pas, qu'il y ait des points d'arrêt ou non.
    method(bool) isLeaving() { return leaving.length > 0; }
    method launchSteps() { stop(); wantsSteps = true; launch(); }

    method(bool) isWaitingToPlay() { return isWaiting; }
    method(bool) isBuilding() { return building != null; }

    method stop() {
        isWaiting = false;
        wantsSteps = false;
        if (!isRunning()) { return; }
        // Suivi pas à pas, c'est gallop qui l'arrête, là où il est.
        if (!codes.tracker.isOn()) {
            play!.finish();
            let said = hearAll(play!);
            if (said != "") { note(said, true); }
        }
        if (let w = codes.tracker.end()) { leaving.push(Leaving { play: play!, wire: w, until: clock() + GRACE }); }
        haltedPage = null;
        play = null;
        world = doc.world;
        stage.isInHand = false;
        screen.hold(false);
        if (let d = before) { before = null; if (docs.contains(d)) { show(d); } }
        if (let p = beforeCode) { beforeCode = null; if (codes.pages.contains(p)) { codes.front = p; } }
    }

    // --- Le pas à pas ---

    // Le jeu vient de s'arrêter dans son code.
    method halted() {
        let c = codes.tracker.current() ?? return;
        docks.show(Pane.Steps);
        let wasInGame = codes.front == null;
        see(c);
        if (wasInGame) { haltedPage = codes.front; }
    }
    // Montre où en est cet appel.
    method see(c: Call) {
        if (codes.front == null || codes.front!.path != c.path) { codes.open(this, c.path, 0); }
        screen.hold(false);
        if (let p = codes.front) { if (p.path == c.path) { p.see(c.line); } }
    }
    method resumeGame() { codes.tracker.go(); }

    // Suit le jeu ; et quand il reprend pour de bon, le montre de nouveau si c'est lui que l'on regardait.
    private method follow() {
        let t = codes.tracker;
        t.watch(this);
        if (leaving.length > 0) {
            leaving = leaving.filter(l => l.play.isRunning() && clock() < l.until);
            if (isWaiting && isBuilt && building == null && leaving.length < MOST_LEAVING) { launch(); }
        }
        let p = play ?? return;
        p.hold(t.state is Halted or Starting);
        if (haltedPage != null && t.isAway()) {
            if (codes.front == haltedPage) { codes.front = null; stage.isInHand = stage.isGame; }
            haltedPage = null;
        }
    }

    // Ce que l'on peut faire de ce point d'arrêt.
    method askStop(s: Stop, x: double, y: double) {
        let t = codes.tracker;
        let change = () => { s.isOn = true; t.place(s.path); };
        let items = [Item { name: if (s.isOn) "Ne plus s'y arrêter" else "S'y arrêter de nouveau" }, Item { name: "Seulement si..." }, Item { name: "Écrire dans le journal..." }];
        if (s.condition != "" || s.words != "") { items.push(Item { name: "S'y arrêter à chaque fois" }); }
        items.push(Item { name: "" });
        items.push(Item { name: "Enlever" });
        ui.menu(x, y, 210, items, i => {
            if (i == 0) { s.isOn = !s.isOn; t.place(s.path); }
            else if (i == 1) { askName("Le jeu ne s'y arrête que si c'est vrai", "speed > 100", s.condition, "D'accord", c => { s.condition = c; s.words = ""; change(); }); }
            else if (i == 2) { askName("Ce qu'il écrit en passant, sans s'arrêter", "vitesse : {speed}", s.words, "D'accord", w => { s.words = w; s.condition = ""; change(); }); }
            else if (i == items.length - 1) { t.remove(s); }
            else { s.condition = ""; s.words = ""; change(); }
        });
    }

    // Demande au jeu son image pour ce cadre, et montre la dernière. `eye` : la caméra de l'éditeur, ou null pour celle du joueur.
    method show(p: Play, a: Area, eye: Viewpoint?) {
        let k = screen.scale();
        if (eye == null && !ui.isWriting()) { p.hear(ui.input, (ui.x - a.x) * k, (ui.y - a.y) * k); } else { p.hearNothing(); }
        p.ask(round(a.width * k), round(a.height * k), k, if (isPaused) 0 else elapsed, eye, doc.chosen);
        p.draw(round(a.x * k), round(a.y * k));
        if (codes.tracker.isHalted()) { Stage.hint(ui, a.aboveBottom(34), "Le jeu est arrêté dans son code. F5 le reprend."); }
        else if (let t = p.silence()) { Stage.hint(ui, a.aboveBottom(34), "Le jeu ne répond pas depuis ${floor(t)} secondes. F5 l'arrête."); }
    }

    // On regarde un code pendant le jeu : il continue sans que l'on voie ses images.
    private method playOn(p: Play) {
        let a = stage.place;
        let k = screen.scale();
        p.hearNothing();
        p.ask(round(a.width * k), round(a.height * k), k, if (isPaused) 0 else elapsed, if (stage.isGame) null else stage.camera, doc.chosen);
    }

    private var wrongAt: double = -10;      // quand le jeu s'est plaint pour la dernière fois,
    private var wrong: string = "";         // et tout ce qu'il a dit alors, depuis qu'il tourne

    // Met dans le journal ce que le jeu a écrit, et rend ce dont il se plaint.
    private method(string) hearAll(p: Play) {
        for (let s in p.said) { note(s, false); }
        p.said.clear();
        return p.complaints().join("\n");
    }

    // Ce que le jeu écrit va dans le journal ; et s'il s'arrête, on revient à la scène.
    private method listen() {
        let p = play ?? return;
        let isOver = !p.isRunning() || codes.tracker.isOver;
        p.read(0);
        if (p.isOver && !isOver) { note("Le jeu s'est fermé, comme il l'a demandé.", false); stop(); return; }
        let said = hearAll(p);
        if (said != "") {
            // Le panneau « Pas à pas » montre déjà la faute : le journal ne passe pas devant.
            if (codes.tracker.isOn() && !isOver) { notes.add(said, true); } else { note(said, true); }
            wrong += said + "\n";
        }
        if (said != "" || p.isHeld && wrong != "") { wrongAt = clock(); }
        if (!isOver) { return; }
        // La faute s'écrit un peu avant que le programme ne finisse : elle a pu arriver à l'image d'avant.
        let isWrong = clock() - wrongAt < 1;
        note(if (isWrong) "Le jeu s'est arrêté sur cette faute. La scène n'a pas changé." else "Le jeu s'est arrêté.", isWrong);
        if (isWrong) { faults.all.pushAll(faultsIn(wrong)); docks.show(Pane.Faults); }
        stop();
    }

    private method(string) root() { return folder.substring(0, folder.length - 1); }

    // --- Les onglets : des scènes, des modèles et des codes ---

    // Ouvre ce code à cette ligne.
    method edit(path: string, line: int) { codes.open(this, path, line); }
    method showCode(p: Page) {
        codes.front = p;
        p.isFocused = true;
        stage.isInHand = false;
        screen.hold(false);
    }

    // Passe à cet onglet.
    method show(d: Doc) {
        codes.front = null;
        if (d == doc) { return; }
        if (isRunning()) { note("Arrête le jeu pour passer à « ${d.title()} »", true); return; }
        doc.camera = stage.camera;
        doc = d;
        world = d.world;
        stage.camera = d.camera;
    }

    // Ouvre cette scène ou ce modèle, dans un onglet à lui ; ou y retourne s'il est déjà ouvert.
    method openDoc(file: string) {
        if (let d = docs.find(d => d.path == file)) { show(d); return; }
        if (isRunning()) { note("Arrête le jeu pour ouvrir « ${baseOf(file)} »", true); return; }
        let d = blank(file);
        try { if (isTemplate(file)) { d.world.loadTemplate(file); } else { d.world.load(folder + file); } } catch (e: EngineError) { note(e.message, true); return; }
        insert(d);
        if (d.isTemplate()) { stage.frame(d.world); d.chosen = [d.world.tops()[0].id]; }
        note("${file} : ${d.world.all().length} objets", false);
    }

    private method(Doc) blank(file: string) {
        let w = newWorld(screen.input);
        known.prepare(w, folder);
        w.graphics = options.graphics;
        return Doc(w, file);
    }

    // L'ajoute derrière les autres, et le montre. Une scène vide et sans nom, celle du départ, lui laisse sa place.
    private method insert(d: Doc) {
        docs = docs.filter(o => o.path != "" || o.isChanged) + [d];
        show(d);
    }

    method close(d: Doc) {
        if (docs.length < 2 || isRunning()) { return; }
        unlessLost([d], [], () => {
            let i = docs.indexOf(d) ?? return;
            if (d == doc) { show(docs[if (i > 0) i - 1 else 1]); }
            docs.removeAt(i);
        });
    }
    method closeCode(p: Page) {
        unlessLost([], [p], () => {
            let i = codes.pages.indexOf(p) ?? return;
            codes.pages.removeAt(i);
            if (codes.front == p) { codes.front = null; if (codes.pages.length > 0) { showCode(codes.pages[max(0, i - 1)]); } }
        });
    }
    // Ferme ce que l'on a devant soi.
    method closeFront() { if (let p = codes.front) { closeCode(p); } else { close(doc); } }

    // Enregistre ce que l'on a devant soi. Un réglage fait à côté d'un code change la scène : elle s'enregistre aussi.
    method save() {
        if (let p = codes.front) { codes.save(this, p); if (p.isFocused || isRunning() || !doc.isChanged) { return; } }
        if (isRunning()) { note("Arrête le jeu pour enregistrer", true); return; }
        saveDoc(doc);
    }

    private method saveDoc(d: Doc) {
        if (d.path == "") { d.path = "scenes/depart.scene"; }
        createFolder(folder + "scenes");
        try { if (d.isTemplate()) { d.world.writeTemplate(d.path); } else { d.world.save(folder + d.path); } } catch (e: EngineError) { note(e.message, true); return; }
        spread(d.path, d);
        d.isChanged = false;
        filesAt = 0;
        note("${d.path} est enregistré${if (d.isTemplate()) "" else "e"}", false);
    }

    // Avant de perdre ces onglets, demande s'il faut enregistrer ceux qui ont changé.
    private method unlessLost(all: Doc[], pages: Page[], then: () => void) {
        let lost = all.filter(d => d.isChanged);
        let lostPages = pages.filter(p => p.isChanged);
        let names = lost.map(d => "« ${d.title()} »") + lostPages.map(p => "« ${p.name()} »");
        if (names.length == 0) { then(); return; }
        let text = if (names.length == 1) "${names[0]} a changé. L'enregistrer ?" else "${names.join(", ")} ont changé. Les enregistrer ?";
        ui.open(area(ui.width / 2 - 210, ui.height / 2 - 60, 420, 112), true, a => {
            ui.label(a.inner(16).atTop(ROW), text, NORMAL, Ink.Text.color());
            let row = area(a.x + 16, a.bottom() - 42, a.width - 32, 28);
            if (ui.button(row.share(0, 3, 8), "Enregistrer", true, true)) {
                ui.close();
                for (let d in lost) { saveDoc(d); }
                for (let p in lostPages) { codes.save(this, p); }
                if (!lost.any(d => d.isChanged) && !lostPages.any(p => p.isChanged)) { then(); }
                return;
            }
            if (ui.button(row.share(1, 3, 8), "Ne pas enregistrer")) { ui.close(); then(); return; }
            if (ui.button(row.share(2, 3, 8), "Annuler") || ui.input.wasPressed(Key.Escape)) { ui.close(); }
        });
    }

    // --- Reprendre où l'on en était ---

    // Garde de quoi reprendre exactement ici ; et, si on le demande, ce qui n'est pas enregistré.
    method keep(hasContent: bool) {
        createFolder(folder + ".engine");
        doc.camera = stage.camera;
        writeFile(folder + ".engine/session.blocks", toBlocks(Session { docs: docs.filter(d => d.path != "" || d.isChanged).map(d => d.saved(hasContent)), shown: docs.indexOf(doc) ?? 0,
            docks: docks.state(), panels: PANELS.length, codes: codes.state(hasContent), code: codes.front?.path ?? "", letters: codes.size, stops: codes.tracker.saved(), watched: codes.tracker.watched }));
        rescued = edits();
        rescueAt = clock() + RESCUE;
    }

    private method(int) edits() { return docs.map(d => d.edits).sum() + codes.edits(); }

    // De temps en temps, quand rien ne bouge : si l'éditeur s'arrête sans prévenir, une panne de courant par exemple, il ne manquera que quelques secondes.
    private method rescue() {
        if (edits() != rescued && clock() > rescueAt && !ui.input.isMouseDown(MouseButton.Left) && !isRunning()) { keep(true); }
    }

    method(bool) hasScene() { return doc.path != ""; }
    method(string) scenePath() { return doc.path; }
    // La scène que lancerait F5 : depuis un modèle, celle que l'on a ouverte.
    method(string) sceneToPlay() { return if (doc.isTemplate()) docs.find(d => !d.isTemplate())?.path ?? "" else doc.path; }

    method resume(s: Session) {
        docks.restore(s.docks, s.panels);
        for (let k in s.docs) {
            if (k.content == "") {
                if (!fileExists(folder + k.path)) { continue; }
                openDoc(k.path);
                if (doc.path != k.path) { continue; }
            } else {
                let d = blank(k.path);
                try { d.world.fromText(k.content); } catch (e: EngineError) { note(e.message, true); continue; }
                d.isChanged = true;
                insert(d);
                note("L'éditeur s'était arrêté sans enregistrer « ${d.title()} » : la voici telle qu'elle était", true);
            }
            stage.camera = k.camera;
            doc.chosen = k.chosen;
        }
        if (s.shown < docs.length) { show(docs[s.shown]); }
        codes.size = s.letters;
        codes.tracker.resume(s.stops, s.watched);
        codes.resume(this, s.codes);
        codes.front = codes.pages.find(p => p.path == s.code);
    }

    // --- Construire le jeu ---

    method build() {
        if (building != null) { return; }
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
            let texts = docs.map(d => d.world.toText());         // avant d'apprendre : un réglage que l'on n'a pas touché suit la nouvelle classe
            learn();
            codes.server.moved(["gallop.toml"]);        // la première construction vient peut-être de télécharger les paquets
            if (!isDone) {
                isWaiting = false;
                let said = readFile(folder + ".engine/build.txt") ?? "Le jeu ne se construit pas";
                faults.all = faultsIn(said);
                note(said, true);
                if (faults.count() > 0) { docks.show(Pane.Faults); }
                return;
            }
            isBuilt = true;
            faults.all = faultsIn(readFile(folder + ".engine/build.txt") ?? "");
            for (let i, d in docs) { d.world.reload(texts[i]); } // leurs composants ont peut-être d'autres champs
            if (isWaiting) { launch(); } else if (hasNews) { note(if (isRunning()) "Le jeu est prêt : relance-le pour voir ce qui a changé" else "Le jeu est prêt", false); }
            return;
        }
        if (clock() < filesAt || exporting != null) { return; }
        filesAt = clock() + CHECK;
        files = filesOf(folder);
        if (readFile(folder + PROJECT_FILE) != optionsText) { takeOptions(); }
        let now = datesNow();
        if (now == dates) { return; }
        codes.server.moved(sources());
        if (dates == "" && isLazy) { dates = now; return; }
        hasNews = dates != "";           // à l'ouverture, le jeu se construit sans que l'on en parle
        if (hasNews) { note("Une source a changé : le jeu se reconstruit", false); }
        build();
    }
    private var hasNews: bool = false;       // une source vient de changer
    // Regarde aussitôt ce qui a changé sur le disque.
    method look() { filesAt = 0; codes.look(); }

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
                if (!docs.any(d => d.isChanged) && !codes.pages.any(p => p.isChanged)) { break; }
                screen.isOpen = true;
                stop();
                unlessLost(docs, codes.pages, () => {
                    isQuitting = false;
                    for (let d in docs) { d.isChanged = false; }
                    for (let p in codes.pages) { p.isChanged = false; }
                    screen.isOpen = false;
                });
            }
        }
        stop();
        keep(false);
        while (leaving.length > 0) { sleep(0.01); leaving = leaving.filter(l => l.play.isRunning() && clock() < l.until); }
    }

    method frame() {
        let until = clock() + WAIT;
        codes.compare(this);
        watch();
        follow();
        if (!isLazy && !isRunning()) { fileList.pictures.watch(files); }
        listen();
        rescue();
        for (let p in stage.view.files.problems) { note(p, true); }
        stage.view.files.problems.clear();
        for (let d in docs) { for (let p in d.world.problems) { note(p, true); } d.world.problems.clear(); }
        if (isHelped) { codes.server.watch(codes.pages); }
        for (let p in codes.problems) { note(p, true); }
        codes.problems.clear();
        drops();
        hearing.step();
        if (let p = play) { p.isMuted = isMuted; }
        ui.begin();
        keys();
        let all = area(0, 0, ui.width, ui.height);
        docks.faults = faults.count();
        meter.add(this);
        docks.arrange(area(6, 44, all.width - 12, all.height - 44 - 26));
        middle(docks.centre);
        docks.draw(ui, (p, a, head) => {
            match (p) {
                Things => things.draw(this, a);
                Settings => inspector.draw(this, a);
                Files => fileList.draw(this, a);
                Journal => notes.draw(this, a, head);
                Faults => faults.draw(this, a);
                Meter => meter.draw(this, a);
                Steps => steps.draw(this, a);
            }
        });
        bar.draw(this, all.atTop(44));
        bar.low(this, all.atBottom(26));
        things.drag(this);
        fileList.drag(this);
        docks.drag(ui);
        if (let p = play) { p.read(until); }
        title();
        ui.end();
    }

    // La scène, ou le code de devant, sous les onglets de tout ce qui est ouvert : les scènes et les modèles, puis les codes.
    private method middle(a: Area) {
        ui.box(a, Ink.Panel.color(), 9);
        // Un clic dans un autre panneau lui donne le clavier.
        if (let p = codes.front) { if (ui.input.wasClicked(MouseButton.Left) && !ui.isWriting() && !a.has(ui.x, ui.y)) { p.isFocused = false; } }
        var x = a.x + 6;
        // Trop nombreux, ils se serrent.
        let room = max(60, (a.width - 12) / (docs.length + codes.pages.length) - 4);
        let tab = (name: string, sign: Sign, isFront: bool, hasCross: bool, show: () => void, close: () => void) => {
            let t = docks.tab(ui, x, a.y + 5, name, sign, isFront, room, hasCross);
            x = t.right() + 4;
            let cross = area(t.right() - 20, t.y + 5, 16, 16);
            if (hasCross) {
                ui.put("close ${name.replace(" •", "")}", cross);
                if ((isFront || ui.isOver(t)) && ui.mark(cross, Sign.Close, 9, Ink.Pale.color())) { close(); return; }
                if (ui.isOver(t) && ui.input.wasClicked(MouseButton.Middle)) { close(); return; }
            }
            if (ui.wasClicked(t)) { show(); }
        };
        let star = (isChanged: bool) => if (isChanged) " •" else "";
        for (let d in docs.copy()) { tab(d.title() + star(d.isChanged), d.sign(), d == doc && codes.front == null, docs.length > 1 && !isRunning(), () => show(d), () => close(d)); }
        for (let p in codes.pages.copy()) { tab(p.name() + star(p.isChanged), Sign.Code, p == codes.front, true, () => showCode(p), () => closeCode(p)); }
        let inside = area(a.x + 4, a.y + HEAD, a.width - 8, a.height - HEAD - 4);
        if (let p = codes.front) {
            if (let game = play) { playOn(game); }
            p.draw(this, inside);
        } else { stage.draw(this, inside); }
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
        if (input.wasPressed(Key.F5)) {
            if (codes.tracker.isHalted() && !input.isDown(Key.Shift)) { resumeGame(); } else if (isRunning()) { stop(); } else { launch(); }
            return;
        }
        if (codes.tracker.isHalted() && !ui.hasPopup()) {
            if (input.wasTyped(Key.F10)) { codes.tracker.over(); return; }
            if (input.wasTyped(Key.F11)) { if (input.isDown(Key.Shift)) { codes.tracker.out(); } else { codes.tracker.into(); } return; }
        }
        if (!screen.isHolding() && !ui.isWriting() && input.isDown(Key.Control) && input.wasPressed(Key.K)) { bar.find(this); return; }
        let isControl = input.isDown(Key.Control) && !input.isDown(Key.Alt);
        if (isControl && input.wasPressed(Key.S) && !ui.hasPopup()) { save(); return; }
        if (isRunning() && stage.isGame && codes.front == null) { if (input.wasPressed(Key.Escape)) { if (!stage.isInHand) { stop(); } else if (!play!.keepsEscape) { stage.isInHand = false; screen.hold(false); } } return; }
        if (ui.isWriting() || input.isMouseDown(MouseButton.Right)) { return; }
        if (isControl && input.wasPressed(Key.W)) { closeFront(); return; }
        if (codeInHand() != null) { return; }
        if (isControl) {
            if (input.wasPressed(Key.D)) { duplicate(); }
            if (input.wasPressed(Key.C)) { copy(); }
            if (input.wasPressed(Key.X)) { cut(); }
            if (input.wasPressed(Key.V)) { paste(); }
            if (input.wasTyped(Key.Y) || input.wasTyped(Key.Z) && input.isDown(Key.Shift)) { redoLast(); }
            else if (input.wasTyped(Key.Z)) { undoLast(); }
            if (input.wasPressed(Key.A)) { chooseAll(); }
            return;
        }
        if (input.wasPressed(Key.Escape)) { if (isRunning()) { stop(); } else { doc.chosen = []; } }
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
            let to = if (isImage(f)) "images/" else if (isModel(f)) "modeles/" else if (isSound(f)) "sons/" else if (isFont(f)) "polices/" else "";
            if (to == "") { note("Je ne sais pas quoi faire de « ${f} »", true); continue; }
            createFolder(folder + to);
            let name = f.substring((f.lastIndexOf("/") ?? -1) + 1, f.length);
            if (fileExists(folder + to + name)) { note("Le projet a déjà « ${to}${name} »", true); continue; }
            if (copyFile(f, folder + to + name)) { note("${to}${name} rejoint le projet", false); } else { note("Impossible de copier « ${f} »", true); }
            filesAt = 0;
        }
    }

    // --- Les fichiers ---

    // Ce que fait un double clic sur ce fichier.
    method openFile(f: string) {
        if (isScene(f) || isTemplate(f)) { openDoc(f); }
        else if (isModel(f)) { addModel(f, null, null); }
        else if (isSound(f)) { hear(f); }
        else if (f == CONTROLS_FILE) { askControls(); }
        else if (f == PROJECT_FILE) { askOptions(); }
        else if (isCode(f) || isPlainText(f)) { codes.open(this, f, 0); }
        else { reach(folder + f); }
    }

    // Pose ce fichier là où est la souris, ou sur cet objet : un modèle dans la scène, une image sur une forme, les composants d'un code sur un objet.
    method dropFile(f: string, on: Entity?) {
        let e = on ?? stage.under(this);
        if (on?.isScene() ?? false) { giveScene(f); return; }
        if (isTemplate(f) || isScene(f) || isModel(f) || isSound(f)) {
            let at = if (on == null) stage.touched(this) else null;
            if (isTemplate(f) || isScene(f)) { addCopy(f, on, at); } else if (isModel(f)) { addModel(f, on, at); } else { addSound(f, on, at); }
        } else if (isImage(f)) {
            if (e == null || !e.all().any(p => shown(p) is Shape)) { note("Tire cette image sur un objet qui a une forme", true); return; }
            choose(e, false);
            change("Coller une image", "", () => cover(e, f));
        } else if (isCode(f)) {
            let kinds = guide.parts(false).filter(k => k.file == f).map(k => k.name);
            if (e == null || kinds.length == 0) { note(if (e == null) "Tire ce code sur un objet" else "« ${f} » ne contient aucun composant", true); return; }
            choose(e, false);
            change("Ajouter « ${kinds.join(", ")} »", "", () => { for (let k in kinds) { e.add(newPart(k)); } });
        }
    }

    // Un fichier que l'on lâche sur la scène elle-même : un script, ou une musique.
    private method giveScene(f: string) {
        let kinds = guide.parts(false).filter(k => k.file == f).map(k => k.name);
        if (!isSound(f) && kinds.length == 0) { note("La scène ne prend que des scripts et des sons", true); return; }
        chooseScene();
        change(if (isSound(f)) "Ajouter un son" else "Ajouter « ${kinds.join(", ")} »", "", () => {
            for (let k in kinds) { world.scene().add(newPart(k)); }
            if (isSound(f)) { world.scene().add(AudioSource { file: f }); }
        });
    }

    // Ce que l'on peut faire de ce fichier.
    method askFile(f: string, x: double, y: double) {
        let items: Item[] = [];
        let acts: (() => void)[] = [];
        let add = (item: Item, act: () => void) => { items.push(item); acts.push(act); };
        let line = () => add(Item { name: "" }, () => { });
        if (isSound(f)) { add(Item { name: if (hearing.isPlaying(f)) "Arrêter" else "Écouter", sign: if (hearing.isPlaying(f)) Sign.Stop else Sign.Play }, () => hear(f)); }
        else if (!isModel(f)) { add(Item { name: "Ouvrir" }, () => openFile(f)); }
        if (isTemplate(f) || isScene(f)) { add(Item { name: "Poser dans la scène", sign: Sign.Plus, isActive: f != doc.path }, () => addCopy(f, null, null)); }
        if (isModel(f)) { add(Item { name: "Poser dans la scène", sign: Sign.Plus }, () => addModel(f, null, null)); }
        if (isSound(f)) { add(Item { name: "Poser dans la scène", sign: Sign.Plus }, () => addSound(f, null, null)); }
        if (isCode(f)) { add(Item { name: "Ouvrir dans un autre éditeur" }, () => elsewhere(folder + f)); }
        if (isImage(f)) { add(Item { name: "Coller sur l'objet choisi", sign: Sign.Picture, isActive: chosen().length > 0 }, () => change("Coller une image", "", () => { for (let e in chosen()) { cover(e, f); } })); }
        line();
        let isMine = f != "main.gp" && f != "gallop.toml";                  // sans eux, il n'y a plus de jeu
        add(Item { name: "Renommer...", isActive: isMine && !isRunning() }, () => askRename(f));
        add(Item { name: "Mettre à la corbeille...", isActive: isMine && !isRunning() }, () => askTrash(f));
        line();
        add(Item { name: "Montrer son dossier", sign: Sign.Folder }, () => reach(folder + folderOf(f)));
        ui.menu(x, y, 210, items, i => acts[i]());
    }
    // De même, dans le vide.
    method askFiles(x: double, y: double) {
        ui.menu(x, y, 200, [Item { name: "Nouvelle scène...", sign: Sign.Scene }, Item { name: NEW_SCRIPT, sign: Sign.Code }, Item { name: "" }, Item { name: "Ouvrir le dossier", sign: Sign.Folder }],
            i => { if (i == 0) { newScene(); } else if (i == 1) { askNewPart(false); } else { openFolder(); } });
    }

    // Les scènes, les modèles et les codes qui parlent de ce fichier.
    private method(string[]) usersOf(f: string) {
        let word = if (isCode(f)) "import ${moduleOf(f)};" else "\"${f}\"";
        return files.filter(o => o != f && o != "components.gp" && (isScene(o) || isTemplate(o) || isCode(o) || o == PROJECT_FILE) && (readFile(folder + o) ?? "").contains(word));
    }
    private static method(string) moduleOf(f: string) { return f.substring(0, f.length - 3).replace("/", "."); }

    private method askRename(f: string) {
        askName("Un autre nom pour « ${baseOf(f)} »", "", baseOf(f), "Renommer", s => {
            if (!isFileName(s)) { return; }
            let to = (if (folderOf(f) == "") "" else folderOf(f) + "/") + s + f.substring(f.lastIndexOf(".")!, f.length);
            if (to != f) { renameFile(f, to); }
        });
    }

    // Donne ce nom à ce fichier, et le dit à tous ceux qui s'en servent.
    method renameFile(f: string, to: string) {
        if (isCode(f) && !isModuleName(baseOf(to))) { note("« ${baseOf(to)} » ne peut pas nommer un code : des lettres sans accents, des chiffres et des _", true); return; }
        if (fileExists(folder + to)) { note("« ${to} » existe déjà", true); return; }
        let users = usersOf(f);
        // Ce nom change aussi dans ces fichiers : ce que l'on y a tapé doit d'abord y être.
        if (codes.hasUnsaved(users + [f])) { note("Enregistre d'abord le code qui a changé : « ${f} » y a son nom", true); return; }
        if (!moveFile(folder + f, folder + to)) { note("Impossible de renommer « ${f} » en « ${to} »", true); return; }
        let word = if (isCode(f)) "import ${moduleOf(f)};" else "\"${f}\"";
        let new = if (isCode(to)) "import ${moduleOf(to)};" else "\"${to}\"";
        for (let u in users) { writeFile(folder + u, readFile(folder + u)!.replace(word, new)); }
        for (let d in docs) { d.follow(f, to); }
        takeOptions();
        codes.follow(f, to);
        filesAt = 0;
        fileList.reveal(to);
        note("${f} s'appelle maintenant ${nameIn(to)}${if (users.length == 0) "" else ", et ${users.join(", ")} le ${if (users.length == 1) "sait" else "savent"}"}", false);
    }

    private method askTrash(f: string) {
        let users = usersOf(f);
        ui.open(area(ui.width / 2 - 230, ui.height / 2 - 66, 460, 132), true, a => {
            ui.label(area(a.x + 16, a.y + 14, a.width - 32, ROW), "Mettre « ${nameIn(f)} » à la corbeille ?", NORMAL, Ink.Text.color());
            let text = if (users.length == 0) "Aucun autre fichier ne s'en sert." else "Encore utilisé par ${users.map(u => nameIn(u)).join(", ")}.";
            ui.label(area(a.x + 16, a.y + 40, a.width - 32, ROW), text, SMALL, (if (users.length == 0) Ink.Pale else Ink.Bad).color());
            let row = area(a.x + 16, a.bottom() - 42, a.width - 32, 28);
            if (ui.button(row.share(0, 2, 8), "Annuler", true, true) || ui.input.wasPressed(Key.Escape)) { ui.close(); return; }
            if (ui.button(row.share(1, 2, 8), "Mettre à la corbeille")) { ui.close(); trash(f); }
        });
    }
    private method trash(f: string) {
        if (!discard(folder + f)) { note("Impossible de mettre « ${f} » à la corbeille", true); return; }
        // Son onglet n'a plus de quoi s'enregistrer.
        if (let d = docs.find(d => d.path == f)) { d.isChanged = false; if (docs.length > 1) { close(d); } else { d.path = ""; } }
        if (let p = codes.pages.find(p => p.path == f)) { p.isChanged = false; closeCode(p); }
        codes.tracker.forget(f);
        if (fileList.picked == f) { fileList.picked = ""; }
        filesAt = 0;
        note("${f} est à la corbeille", false);
    }

    method openFolder() { reach(root()); }

    // Ce que le jeu a gardé quand on l'essayait : voir saves.gp. L'effacer le fait recommencer comme chez un nouveau joueur ; la corbeille le rend.
    method(bool) hasTrials() { return (listFolder(folder + TRIALS) ?? []).length > 0; }
    method forgetTrials() {
        let isDone = discard(folder + TRIALS.substring(0, TRIALS.length - 1));
        note(if (isDone) "Les parties d'essai sont à la corbeille" else "Impossible de mettre les parties d'essai à la corbeille", !isDone);
    }

    // Colle cette image sur la forme d'un objet, que sa classe soit du moteur ou du jeu.
    private method cover(e: Entity, picture: string) {
        for (let i, p in e.all().copy()) {
            if (!(shown(p) is Shape)) { continue; }
            let data = world.dataOf(p);
            data.fields()["texture"] = Json.Text(picture);
            e.replace(i, world.read(world.kindOf(p), data));
        }
    }

    method newScene() {
        askName("Une nouvelle scène", "niveau 1", "", "Créer", s => {
            if (!isFileName(s)) { return; }
            let file = "scenes/${s}.scene";
            if (fileExists(folder + file)) { note("« ${file} » existe déjà", true); return; }
            insert(blank(file));
            save();
        });
    }
}

// « jump_pad » peut nommer un fichier de code, et donc suivre « import ».
private method(bool) isModuleName(s: string) { return s != "" && !(s[0] >= '0' && s[0] <= '9') && s.all(c => isLetter(c) || c == '_'); }

private method(bool) isLetter(c: char) { return c >= 'a' && c <= 'z' || c >= 'A' && c <= 'Z' || c >= '0' && c <= '9'; }

// À part, pour ne pas figer l'éditeur.
private method openSource(path: string) { start(() => { openAt(path, 1); }); }
