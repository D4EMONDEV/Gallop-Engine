// Ce que l'on entend d'un monde : les haut-parleurs que l'on y pose, et les sons que font les composants. La première caméra est aussi l'oreille.
//
//     class Coin extends Component {
//         override method touched(other: Entity) { playSound("sons/pièce.ogg"); entity().remove(); }
//     }
import asset.files;
import core;
import maths.space;
import platform.sound;
import scene;

// Un son posé dans le monde : un moteur, une rivière, une musique. Il commence avec le jeu, à moins de l'éteindre.
class AudioSource extends Component {
    var file: string = "";                  // sons/rivière.ogg
    var volume: double = 1;                 // de 0 à 1
    var pitch: double = 1;                  // sa hauteur, de 0.1 à 4 : 2, une octave plus haut et deux fois plus vite
    var range: double = 20;                 // jusqu'où on l'entend, en mètres ; 0 : partout pareil, comme une musique
    var dopplerLevel: double = 1;           // de 0 à 2 : de combien il monte quand il vient vers nous, et descend quand il s'éloigne ; 1 comme en vrai
    var isLooping: bool = true;             // il recommence sans fin
    var isOn: bool = true;
    private var turns: int = 0;

    // Le reprend au début ; ou change de son.
    method play() { isOn = true; turns++; }
    method play(name: string) { file = name; play(); }
    method stop() { isOn = false; }

    // --- Pour Mixer ---
    method(int) starts() { return turns; }
}

private let MOST = 48;                      // de sons à la fois, sans compter les haut-parleurs
private let SAME = 3;                       // et de fois le même, commencé au même moment : dix pièces prises d'un coup n'assourdissent personne
private let CROWD = 0.03;                   // ce qui est « au même moment », en secondes
private let FAST = 343.0;                   // à quelle vitesse va un son dans l'air, en mètres par seconde
private let LEAP = 200.0;                   // ce qui va plus vite a été déplacé d'un coup
private let GLIDE = 12.0;                   // la hauteur suit la vitesse en un douzième de seconde à peu près
private let SOFT = 25.0;                    // un son change de force en un vingt-cinquième de seconde à peu près : d'un coup, cela craquerait

// Un son que l'on entend.
private class Playing {
    let file: string;
    let voice: Voice;
    let isPlaced: bool;
    var volume: double;
    var reach: double;
    var pitch: double = 1;
    var doppler: double = 1;
    var place: Vec3 = Vec3 { };
    var before: Vec3? = null;               // où il était à l'image d'avant
    var shift: double = 1;                  // de combien son mouvement le rend plus aigu
    var age: double = 0;
    var starts: int = 0;
    var isSeen: bool = true;                // son haut-parleur est encore là
    var isHeld: bool = false;               // il attend la fin de la pause
    weak var from: Entity?;                 // qui l'emmène
    var left: double = -1;                  // sa force en ce moment, de chaque côté ; -1 : il commence
    var right: double = -1;

    constructor(file: string, reel: Reel, from: Entity?, volume: double, reach: double, isLooping: bool) {
        this.file = file;
        this.volume = volume;
        this.reach = reach;
        this.from = from;
        isPlaced = from != null && reach > 0;
        voice = Voice(reel, isPlaced, isLooping);
        if (from != null) { place = from.worldPosition(); }
    }
}

class Mixer implements Sounds {
    private let files: Files;
    private var output: Output? = null;     // ouvert au premier son
    private var isBroken: bool = false;     // cet ordinateur ne fait pas de son
    private var short: Playing[] = [];      // ce que playSound a demandé
    private let long: Playing[AudioSource] = [];
    private var isStill: bool = false;      // le jeu est en pause
    private var earAt: Vec3? = null;        // où étaient les oreilles à l'image d'avant,
    private var earMove: Vec3 = Vec3 { };   // et à quelle vitesse elles vont
    var isMuted: bool = false;              // rien ne s'entend, et rien n'est lu : pour les essais, et pour qui veut le silence dans l'éditeur

    constructor(files: Files) { this.files = files; }
    destructor() { short.clear(); long.clear(); output = null; }        // les sons d'abord : en se fermant, SDL emporterait les siens

    method play(file: string, from: Entity?, volume: double, reach: double, pitch: double) {
        if (short.filter(p => p.file == file && p.age < CROWD).length >= SAME) { return; }
        let p = started(file, from, volume, reach, false) ?? return;
        p.pitch = pitch;
        if (short.length >= MOST) { short.removeAt(0); }
        short.push(p);
    }

    private method(Playing?) started(file: string, from: Entity?, volume: double, reach: double, isLooping: bool) {
        if (isMuted || isBroken) { return null; }
        try {
            // Le fichier d'abord : s'il manque, cela se dit même sur un ordinateur qui ne fait pas de son.
            let reel = files.sound(file, from != null && reach > 0) ?? return null;
            if (output == null) { output = Output(); }
            return Playing(file, reel, from, volume, reach, isLooping);
        } catch (e: EngineError) { isBroken = true; files.problems.push(e.message); }
        return null;
    }

    // Combien on en entend.
    method(int) count() { return short.length + long.length; }

    method step(world: World, seconds: double) {
        follow(world);
        let out = output ?? return;
        out.loud(if (isMuted) 0 else world.volume);
        out.hold(false);
        // En pause, les sons du monde attendent. La musique continue, et ce qui commence pendant la pause s'entend : le clic d'un bouton.
        if (world.isStill() != isStill) {
            isStill = !isStill;
            for (let p in short + long.values()) { p.isHeld = isStill && p.isPlaced; }
        }
        let eyes = world.every<Camera>();
        let ear = if (eyes.length > 0) eyes[0] else null;
        let here = ear?.position();
        earMove = speedOf(earAt, here, seconds);
        earAt = here;
        for (let p in short) { tend(p, out, ear, seconds); }
        for (let p in long.values()) { tend(p, out, ear, seconds); }
        short = short.filter(p => !p.voice.isDone());
    }

    method hold() { output?.hold(true); }

    // Donne à chaque haut-parleur le son qu'il demande.
    private method follow(world: World) {
        for (let p in long.values()) { p.isSeen = false; }
        for (let s in world.group<AudioSource>()) {
            if (!s.isPlaying() || !s.isOn || s.file == "") { continue; }
            var p = long[s];
            if (p != null && (p.file != s.file || p.starts != s.starts() || p.isPlaced != (s.range > 0))) { p = null; }
            if (p == null) {
                p = started(s.file, s.entity(), s.volume, s.range, s.isLooping) ?? continue;
                p.starts = s.starts();
                long[s] = p;
            }
            p.isSeen = true;
            p.volume = s.volume;
            p.reach = s.range;
            p.voice.isLooping = s.isLooping;
            p.pitch = s.pitch;
            p.doppler = s.dopplerLevel;
            if (p.voice.isDone()) { s.isOn = false; p.isSeen = false; }
        }
        for (let s in long.keys()) { if (!long[s]!.isSeen) { long.remove(s); } }
    }

    private method tend(p: Playing, out: Output, ear: Camera?, seconds: double) {
        if (p.isHeld) { out.rest(p.voice); return; }
        p.age += seconds;
        if (let e = p.from) { if (!e.isGone && e.isHome()) { p.place = e.worldPosition(); } }
        var left = p.volume;
        var right = p.volume;
        if (p.isPlaced) {
            p.shift += (shiftOf(p, seconds) - p.shift) * min(1, seconds * GLIDE);
            p.before = p.place;
            let sides = if (ear == null) [0.0, 0.0] else heard(p.place, p.reach, ear.position(), ear.entity().pose().right.unit());
            left *= sides[0];
            right *= sides[1];
        }
        let isNew = p.left < 0;
        let part = min(1, seconds * SOFT);
        p.left = if (isNew) left else p.left + (left - p.left) * part;
        p.right = if (isNew) right else p.right + (right - p.right) * part;
        // Trop loin, un son qui recommence sans fin attend que l'on revienne : cent torches ne coûtent rien tant que l'on est ailleurs.
        if (p.isPlaced && p.voice.isLooping && max(p.left, p.right) < 0.0005) { if (!isNew) { out.rest(p.voice); } return; }
        p.voice.tune(p.pitch * (1 + (p.shift - 1) * p.doppler));
        p.voice.feed();
        p.voice.loud(p.left, p.right);
        out.hear(p.voice);
    }

    // L'effet Doppler : ce qui vient vers nous est plus aigu, ce qui s'en va est plus grave.
    private method(double) shiftOf(p: Playing, seconds: double) {
        let way = p.place.minus(earAt ?? return 1).unit();
        return dopplerShift(earMove.dot(way), speedOf(p.before, p.place, seconds).dot(way));
    }

    private static method(Vec3) speedOf(from: Vec3?, to: Vec3?, seconds: double) {
        if (from == null || to == null || seconds <= 0) { return Vec3 { }; }
        let speed = to.minus(from).times(1 / seconds);
        return if (speed.length() > LEAP) Vec3 { } else speed;
    }
}

// De combien un son est plus aigu, ou plus grave, quand l'oreille va vers lui à cette vitesse, et qu'il s'éloigne d'elle à cette autre, en mètres par seconde.
method(double) dopplerShift(toward: double, away: double) { return max(0.5, min((FAST + toward) / (FAST + away), 2)); }

// Ce qu'entend chaque oreille d'un son qui est là, quand on est ici : de 0 à 1.
method(double[]) heard(place: Vec3, reach: double, here: Vec3, right: Vec3) {
    let way = place.minus(here);
    let far = way.length();
    if (far >= reach) { return [0, 0]; }
    let force = (1 - far / reach) * (1 - far / reach);
    // De -1, tout à gauche, à 1. Tout près, il est des deux côtés ; et l'autre oreille entend toujours un peu.
    let side = if (far < 1e-6) 0 else way.dot(right) / far * min(1, far) * 0.85;
    let angle = (side + 1) * PI / 4;
    return [force * min(1, sqrt(2) * cos(angle)), force * min(1, sqrt(2) * sin(angle))];
}

method knowSounds(w: World, files: Files) {
    w.know<AudioSource>("AudioSource");
    w.act<AudioSource>("play", a => a.play());
    w.act<AudioSource>("stop", a => a.stop());
    w.act<AudioSource, string>("play", (a, file) => a.play(file));
    w.sounds = Mixer(files);
}
