// Du feu, de la fumée, des étincelles, de la pluie : des milliers de petites choses qui sortent d'un objet, volent et disparaissent.
//
//     entity().get<ParticleSystem>()?.play();                      // commence, ou recommence
//     smoke.emit(3, place);                                        // trois de plus, à cet endroit du monde
//     world().instantiate("objets/explosion.prefab", place);      // un modèle dont les particules, puis l'objet, s'en vont tout seuls
import asset.files;
import maths.space;
import render.frame;
import scene;
import signals;

method knowParticles(w: World) {
    w.know<ParticleSystem>("ParticleSystem");
    w.signal<ParticleSystem>("finished", p => p.finished);
    w.act<ParticleSystem>("play", p => p.play());
    w.act<ParticleSystem>("stop", p => p.stop());
    w.act<ParticleSystem>("clear", p => p.clear());
    w.act<ParticleSystem, int>("emit", (p, n) => p.emit(n));
}

// À quoi ressemble une particule.
enum ParticleForm {
    Soft,                                   // un rond flou : du feu, une lueur
    Smoke,                                  // une bouffée : de la fumée, de la poussière
    Spark,                                  // un trait qui s'étire quand il va vite : des étincelles, de la pluie
    Square                                  // un petit papier qui tourne sur lui-même : des confettis
}

private let MOST = 100000;                  // de particules vivantes, pour un seul composant
private let LONG = 600.0;                   // l'heure repart de zéro de temps en temps : la carte graphique compte avec moins de chiffres que nous
private let LEAP = 200.0;                   // ce qui va plus vite, en mètres par seconde, a été déplacé d'un coup
private let REST = 0.6;                     // dans l'éditeur, le silence avant de rejouer une explosion, en secondes

// Ce qui fait naître des particules : elles partent vers le haut de l'objet, qu'il suffit de tourner. Si l'objet est agrandi, tout l'est avec lui.
class ParticleSystem extends Component {
    var form: ParticleForm = ParticleForm.Soft;
    var texture: string = "";               // une image à la place de cette forme : images/feuille.png
    var rate: double = 20;                  // combien en naissent chaque seconde
    var burst: int = 0;                     // combien naissent d'un coup, au début
    var isLooping: bool = true;             // il recommence sans fin
    var duration: double = 1;               // combien de temps il en naît, en secondes ; en boucle, tous les combien le coup revient
    var isOn: bool = true;                  // il commence avec le jeu
    var lifetime: double = 2;               // combien de temps vit chacune, en secondes
    var speed: double = 2;                  // en mètres par seconde
    var spread: double = 15;                // de 0 à 180 : de combien elles s'écartent ; 0, tout droit, et 180, de tous les côtés
    var area: Vec3 = Vec3 { };              // la boîte d'où elles partent, en mètres ; 0 : d'un seul point
    var size: double = 0.2;                 // en mètres
    var endSize: double = 0.2;              // leur taille quand elles disparaissent, en mètres
    var color: Color = Color.White;
    var endColor: Color = Color.Rgb(255, 255, 255, 0);      // leur couleur quand elles disparaissent : transparente, elles s'effacent peu à peu. Un papier, lui, garde la sienne, au hasard entre les deux
    var emission: double = 1;               // de 0 à 10 : la force de leur lumière ; 0 : la scène les éclaire, comme une fumée
    var gravityScale: double = 0;           // de -1 à 3 : 1 tombe comme une pierre ; moins que 0 monte
    var drag: double = 0;                   // de 0 à 5 : ce que l'air les freine
    var turbulence: double = 0;             // de 0 à 3 : de combien elles s'écartent en tourbillons, en mètres
    var spin: double = 0;                   // de combien elles tournent, en degrés par seconde
    var randomness: double = 0.3;           // de 0 à 1 : de combien elles diffèrent l'une de l'autre
    var inheritVelocity: double = 0;        // de 0 à 1 : la part qu'elles gardent de la vitesse de l'objet
    var followsEntity: bool = false;        // elles restent avec l'objet quand il bouge, au lieu de rester où elles sont nées
    var removesEntity: bool = false;        // quand tout est fini, l'objet s'en va : pour une explosion que le jeu pose où il faut
    let finished: Signal = Signal { };      // plus rien ne naît, et la dernière a disparu
    private var cloud: Cloud = Cloud { };
    private var time: double = 0;           // depuis le début, ou depuis le dernier coup
    private var owed: double = 0;           // la part d'une particule qui n'est pas encore née
    private var wasOn: bool = false;
    private var isBusy: bool = false;
    private var isSpent: bool = false;      // tout est fini
    private var last: double = 0;           // l'heure où la dernière disparaîtra
    private var before: Vec3? = null;       // où était l'objet
    private var moving: Vec3 = Vec3 { };    // à quelle vitesse il va
    private var rest: double = 0;

    // Commence, ou recommence du début : `burst` naissent d'un coup. Ce que portent ses enfants joue avec lui : les étincelles et la fumée d'une explosion.
    method play() { for (let p in family()) { p.isOn = true; p.wasOn = false; } }
    // Plus rien ne naît ; celles qui sont là finissent leur vie.
    method stop() { for (let p in family()) { p.isOn = false; } }
    // Les fait toutes disparaître à l'instant.
    method clear() { cloud.births.clear(); cloud.gone = 0; last = cloud.now; }

    // En fait naître autant tout de suite, même éteint.
    method emit(count: int) { emit(count, entity().worldPosition()); }
    // De même, à cet endroit du monde.
    method emit(count: int, place: Vec3) {
        let pose = entity().pose();
        for (let i in 0..<count) { birth(pose, place, 0); }
    }

    // En naît-il encore, ou en reste-t-il ?
    method(bool) isAlive() { return isPlaying() && (isOn || cloud.now < last); }

    // Lui, et ceux des objets que porte le sien.
    private method(ParticleSystem[]) family() {
        let all: ParticleSystem[] = [];
        gather(entity(), all);
        return all;
    }
    private static method gather(e: Entity, to: ParticleSystem[]) {
        for (let p in e.all()) { if (p is ParticleSystem(s)) { to.push(s); } }
        for (let c in e.children()) { gather(c, to); }
    }

    // Combien sont là.
    method(int) count() {
        var n = 0;
        for (let k in cloud.gone * BIRTH..<cloud.births.length by BIRTH) { if (cloud.births[k + 3] + cloud.births[k + 7] > cloud.now) { n++; } }
        return n;
    }

    override method update(seconds: double) {
        if (isOn) { isBusy = true; isSpent = false; }
        if (step(seconds, isOn)) { isOn = false; }
        if (isBusy && !isAlive()) { isBusy = false; isSpent = true; finished.send(); }
        // La fumée d'une explosion dure plus longtemps que son éclair : l'objet attend la dernière.
        if (isSpent && removesEntity && !family().any(p => p.isAlive())) { entity().remove(); }
    }

    // Laisse passer ce temps. Rend true si c'était la fin : plus rien ne naîtra.
    private method(bool) step(seconds: double, isOn: bool) {
        let pose = entity().pose();
        let from = before ?? pose.place;
        before = pose.place;
        let way = pose.place.minus(from);
        let isLeap = way.length() > LEAP * seconds + 0.01;
        moving = if (isLeap || seconds <= 0) Vec3 { } else way.times(1 / seconds);
        cloud.now += seconds;
        bury();
        if (!isOn) { wasOn = false; return false; }
        if (!wasOn) { wasOn = true; time = 0; owed = 0; burstAt(pose); }
        // Sur tout le chemin que l'objet vient de faire : une voiture laisse une traînée, et non des paquets.
        let length = max(duration, 0);
        let part = if (isLooping || seconds <= 0) 1 else max(0, min((length - time) / seconds, 1));
        owed += max(rate, 0) * seconds * part;
        let count = min(int(owed), MOST);
        owed -= int(owed);
        for (let i in 0..<count) {
            let k = (i + random()) / count * part;
            birth(pose, if (isLeap) pose.place else from.mix(pose.place, k), seconds * (1 - k));
        }
        time += seconds;
        if (!isLooping) { return time >= length; }
        if (burst > 0 && length > 0) { while (time >= length) { time -= length; burstAt(pose); } }
        return false;
    }
    private method burstAt(pose: Pose) { for (let i in 0..<min(burst, MOST)) { birth(pose, pose.place, 0); } }

    // `place` : dans le monde. `age` : celui qu'elle a déjà.
    private method birth(pose: Pose, place: Vec3, age: double) {
        if (cloud.count() >= MOST) { return; }
        let near = cos(radians(max(0, min(spread, 180))));
        let high = 1 - random() * (1 - near);
        let side = sqrt(max(0, 1 - high * high));
        let turn = random() * 2 * PI;
        let way = vec(side * cos(turn), high, side * sin(turn));
        let shift = area.scaled(vec(random() - 0.5, random() - 0.5, random() - 0.5));
        let fast = speed * varied();
        let life = max(0.01, lifetime * varied());
        // Vu de l'objet, si elles le suivent ; sinon, dans le monde.
        let at = if (followsEntity) (pose.within(place) ?? vec(0, 0, 0)).plus(shift) else place.plus(pose.way(shift));
        let v = if (followsEntity) way.times(fast) else pose.way(way).unit().times(fast * scaleOf(pose)).plus(moving.times(inheritVelocity));
        let to = cloud.births;
        to.push(float(at.x)); to.push(float(at.y)); to.push(float(at.z)); to.push(float(cloud.now - age));
        to.push(float(v.x)); to.push(float(v.y)); to.push(float(v.z)); to.push(float(life));
        last = max(last, cloud.now - age + life);
    }
    private method(double) varied() { return 1 + max(0, min(randomness, 1)) * (random() - 0.5); }
    private static method(double) scaleOf(p: Pose) { return (p.right.length() + p.up.length() + p.back.length()) / 3; }

    // Oublie celles qui ne sont plus là. Les plus vieilles sont les premières.
    private method bury() {
        let c = cloud;
        while (c.gone * BIRTH < c.births.length && c.births[c.gone * BIRTH + 3] + c.births[c.gone * BIRTH + 7] <= c.now) { c.gone++; }
        if (c.count() == 0) { c.births.clear(); c.gone = 0; }
        else if (c.gone > 256 && c.gone > c.count()) { c.births = c.births.slice(c.gone * BIRTH, c.births.length); c.gone = 0; }
        if (c.now < LONG) { return; }
        for (let k in 3..<c.births.length by BIRTH) { c.births[k] = float(c.births[k] - c.now); }
        last -= c.now;
        c.now = 0;
    }

    // --- Pour View et l'éditeur ---

    // Ce que la carte graphique doit en savoir.
    method(Cloud) shape(files: Files) {
        let c = cloud;
        let pose = entity().pose();
        let big = scaleOf(pose);
        c.pose = if (followsEntity) pose else null;
        c.pull = vec(0, -world().gravity * gravityScale, 0);
        c.drag = drag;
        c.form = match (form) { Soft => Speck.Soft; Smoke => Speck.Smoke; Spark => Speck.Spark; Square => Speck.Square; };
        c.picture = if (texture == "") null else files.image(texture);
        c.start = color;
        c.end = endColor;
        c.size = size * big;
        c.endSize = endSize * big;
        c.emission = emission;
        c.turbulence = turbulence * big;
        c.spin = spin;
        c.randomness = randomness;
        return c;
    }

    // Dans une scène que l'on prépare : ce qui brûle sans fin se voit brûler. Le reste, ce qui est éteint ou ne joue qu'une fois, se montre quand on le choisit,
    // et recommence.
    method preview(seconds: double, isChosen: bool) {
        if (!isActive || !isChosen && !(isOn && isLooping)) { clear(); wasOn = false; rest = 0; before = null; return; }
        if (rest <= 0) { if (step(seconds, true)) { rest = REST; } return; }
        step(seconds, false);
        if (cloud.now >= last) { rest -= seconds; }
    }

    // Prend la suite de celui-là, dont on vient de changer un réglage : ses particules volent toujours.
    method takeOver(old: ParticleSystem) {
        cloud = old.cloud;
        time = old.time;
        owed = old.owed;
        wasOn = old.wasOn;
        last = old.last;
        before = old.before;
        rest = old.rest;
    }

    // Tel qu'on le voit au mieux, sans attendre : pour une photo. Ce qui attend qu'on l'allume, comme un turbo, n'y est pas.
    method(ParticleSystem) warmed() {
        if (!isOn) { return this; }
        let length = if (isLooping) lifetime else min(duration, lifetime) * 0.5 + lifetime * 0.25;
        for (let i in 1..40) { step(length / 40, true); }
        return this;
    }

    // Jusqu'où vont à peu près ses particules.
    method(double) reach() {
        let far = if (drag > 0.001) (1 - exp(-drag * lifetime)) / drag else lifetime;
        return max(speed * far * 0.6, area.length() / 2) + max(size, endSize) / 2;
    }
}
