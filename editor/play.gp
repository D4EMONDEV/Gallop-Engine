// Le jeu que l'on essaie dans l'éditeur. Il tourne dans son propre programme : on lui dit ce que tape le joueur, il rend une image et ce qui a changé dans
// son monde. Voir runtime/link.gp.
import core;
import platform.input;
import platform.partner;
import platform.shared;
import render.front;
import render.vulkan.memory;
import runtime.kinds;
import runtime.link;
import scene;

private let PATIENT = 2.0;                  // au-delà, en secondes, on dit que le jeu ne répond plus
private let FAREWELL = 0.5;                 // ce qu'il a pour se fermer, en secondes
private let LEAST = 1920 * 1080 * 4;        // la mémoire commune : assez pour ne pas la refaire à chaque pixel que gagne la fenêtre

class Play {
    let world: World;                       // le reflet du monde du jeu : ses objets, et l'état de ceux que l'on regarde
    var played: double = 0;                 // ce que prennent le jeu, puis son dessin, en millièmes de seconde
    var drawn: double = 0;
    var images: int = 0;                    // combien il en a donné
    var isMuted: bool = false;              // il joue sans un bruit
    var freesMouse: bool = false;           // il a de quoi cliquer : la souris est au joueur,
    var pointer: Pointer = Pointer.Arrow;   // et voici ce qu'elle montre
    var isTyping: bool = false;             // il écrit dans un champ
    var copied: string? = null;             // ce qu'il vient d'y copier
    var keepsEscape: bool = false;          // Échap ouvre ou ferme un de ses menus
    var isOver: bool = false;               // il demande à se fermer
    var aimed: ((Entity?) => void)? = null; // qui attend de savoir ce qui est sous la souris
    private let partner: Partner;
    private let front: Front;
    private let follower: Follower;
    private let pad: Input = Input { };     // le clavier et la souris, jusqu'au prochain tour
    private var memory: Shared? = null;
    private var isMemoryNew: bool = false;
    private var sheet: Sheet? = null;       // sa dernière image
    private var number: int = 0;            // le dernier tour demandé
    private var askedAt: double? = null;    // quand ; null si le jeu a répondu
    private var passed: double = 0;         // le temps que le jeu n'a pas encore vu passer
    private var news: News[] = [];
    private var changes: Change[] = [];
    private var aim: Aim? = null;
    private var changedAt: int = 0;         // le tour qui porte le dernier réglage : l'état d'avant ne vaut plus

    // Lance ce programme avec ces mots. `text` : la scène dont part le jeu. `prepare` apprend au reflet à lire les composants du jeu.
    constructor(program: string, args: string[], folder: string, text: string, front: Front, prepare: (World) => void) {
        this.front = front;
        let w = newWorld(Input { });
        prepare(w);
        w.isShadow = true;
        w.fromText(text);
        world = w;
        follower = Follower(w);
        partner = Partner(program, args, folder);
    }

    destructor() { if (isMemoryNew) { memory!.forget(); } }

    method(bool) isRunning() { return partner.isRunning(); }

    // Lui dit qu'il se ferme, pour qu'il enregistre ce qu'il veut garder. Un jeu qui ne répond plus n'est pas attendu.
    method finish() {
        if (isHeld || silence() != null || !isRunning()) { return; }
        partner.tell(LAST);
        let end = clock() + FAREWELL;
        while (isRunning() && clock() < end) { read(0); sleep(0.001); }
        read(0);
    }

    // Ce que le jeu a écrit par println, puis par eprintln ou en s'arrêtant sur une faute.
    let said: string[] = [];
    method(string[]) complaints() { return partner.complaints(); }

    // Il est arrêté dans son code : on n'en attend rien.
    var isHeld: bool = false;
    method hold(isHeld: bool) {
        if (this.isHeld && !isHeld && askedAt != null) { askedAt = clock(); }
        this.isHeld = isHeld;
    }

    // Depuis combien de temps il ne répond plus ; null s'il répond, ou s'il est arrêté.
    method(double?) silence() {
        if (isHeld) { return null; }
        let t = clock() - (askedAt ?? return null);
        return if (t > PATIENT) t else null;
    }

    // --- Une image ---

    // Ce que l'on vient de taper va dans le jeu, avec la souris à cet endroit de son image.
    method hear(input: Input, x: double, y: double) { pad.absorb(input, x, y); }
    method hearNothing() { pad.release(); }

    // Quand le jeu a répondu, lui demande l'image suivante, de cette taille. `camera` : null pour celle du joueur.
    method ask(width: int, height: int, scale: double, seconds: double, camera: Viewpoint?, chosen: int[]) {
        if (!isHeld) { passed = min(passed + seconds, 0.1); }
        if (askedAt != null || width < 1 || height < 1) { return; }
        let size = width * height * 4;
        if (memory == null || memory!.size < size) {
            if (isMemoryNew) { memory!.forget(); }
            memory = Shared("gallop-engine-${floor(clock() * 1e6)}-${random(0..999999)}", max(size, LEAST), true);
            isMemoryNew = true;
        }
        number++;
        partner.tell(toJson(Ask { number: number, memory: memory!.name, size: memory!.size, width: width, height: height, scale: scale, seconds: passed, camera: camera,
            touches: pad.share(), isMuted: isMuted, chosen: chosen, news: news, changes: changes, aim: aim }));
        askedAt = clock();
        passed = 0;
        if (news.length > 0 || changes.length > 0) { news = []; changes = []; changedAt = number; }
        aim = null;
    }

    // Lit sa réponse, en l'attendant au plus jusqu'à ce moment de clock().
    method read(until: double) {
        while (true) {
            for (let line in partner.lines()) {
                let at = line.indexOf(MARK) ?? { said.push(line); continue; };
                if (at > 0) { said.push(line.substring(0, at)); }
                take(fromJson<Answer>(line.substring(at + 1)));
            }
            if (askedAt == null || isHeld || clock() >= until || !partner.isRunning()) { return; }
            sleep(0.0002);
        }
    }

    private method take(r: Answer) {
        askedAt = null;
        images++;
        played = r.played;
        drawn = r.drawn;
        freesMouse = r.freesMouse;
        pointer = r.pointer;
        isTyping = r.isTyping;
        copied = r.copied ?? copied;
        keepsEscape = r.keepsEscape;
        isOver = r.isOver;
        if (isMemoryNew) { memory!.forget(); isMemoryNew = false; }
        if (sheet == null || sheet!.width != r.width || sheet!.height != r.height) { sheet = front.blank(r.width, r.height); }
        front.send(sheet!, at => memory!.read(at, r.width * r.height * 4));
        if (!r.news.isEmpty()) { follower.apply(r.news); }
        // Un réglage fait depuis cette question, ou pendant qu'elle attendait, compte plus que ce qu'elle rapporte.
        if (r.number >= changedAt && changes.length == 0) {
            for (let s in r.states) { if (let e = follower.find(s.id)) { setState(world, e, s); } }
            follower.look(false);
        }
        if (let tell = aimed) {
            if (aim == null) { aimed = null; tell(if (let id = r.aimed) follower.find(id) else null); }
        }
    }

    // La montre à cet endroit de la fenêtre.
    method draw(x: double, y: double) { if (let s = sheet) { front.sheet(s, x, y); } }

    // --- Régler ---

    // Fait cela au reflet, sur ces objets ; le jeu le fera au prochain tour.
    method change(all: Entity[], action: () => void) {
        let before = all.map(e => stateOf(world, e, true));
        action();
        let n = follower.look(false);
        if (!n.isEmpty()) { news.push(n); }
        for (let i, e in all) {
            if (follower.find(e.id) != e) { continue; }                     // il vient de partir
            if (let c = changeOf(before[i], stateOf(world, e, true))) { changes.push(c); }
        }
    }

    // Demande quel objet est là.
    method point(a: Aim, then: (Entity?) => void) { aim = a; aimed = then; }
}
