// Les sons, écoutés pour de vrai : SDL sait écrire dans un fichier ce qu'il aurait donné aux haut-parleurs. Rien ne s'entend pendant ces essais.
import asset.files;
import asset.sound;
import asset.vorbis;
import audio;
import core;
import maths.space;
import native.sdl;
import platform.input;
import platform.sound;
import platform.system;
import runtime;
import runtime.kinds;
import runtime.play;
import scene;

// --- Écouter ---

private struct Ears { left: double; right: double; }        // la force moyenne de chaque côté, de 0 à 1

// Où SDL écrit, et ce qu'il y a mis depuis la dernière fois.
private class Recorder {
    let path: string;
    private var known: int = 0;

    constructor(folder: string) {
        path = folder + "/sortie.raw";
        // Même si l'ordinateur en a réglé un autre, par SDL_AUDIO_DRIVER.
        SDL_SetHintWithPriority(SDL_HINT_AUDIO_DRIVER, "disk", SDL_HINT_OVERRIDE);
        SDL_SetHintWithPriority(SDL_HINT_AUDIO_DISK_OUTPUT_FILE, path, SDL_HINT_OVERRIDE);
        known = 0;
    }

    method forget() { listen(); }
    method(Ears) listen() {
        let bytes = readBytes(path) ?? [];
        let from = known;
        known = bytes.length / 4 * 4;
        return loudness(bytes, from);
    }
}

// À partir de cet octet. Chaque son y est deux nombres de deux octets, la gauche puis la droite.
private method(Ears) loudness(bytes: int[], from: int) {
    let value = (at: int) => { let v = bytes.littleIntAt(at, 2); return (if (v > 32767) v - 65536 else v) / 32768.0; };
    var l = 0.0;
    var r = 0.0;
    var n = 0;
    for (let i in from..bytes.length - 4 by 4) { l += value(i) * value(i); r += value(i + 2) * value(i + 2); n++; }
    return Ears { left: sqrt(l / max(1, n)), right: sqrt(r / max(1, n)) };
}

// Un fichier .wav : une seule note, d'une voie.
private method writeTone(path: string, seconds: double, tone: double) {
    let rate = 44100;
    let count = int(seconds * rate);
    let b = "RIFF".toBytes();
    b.pushLittleInt(36 + count * 2, 4);
    b.pushAll("WAVEfmt ".toBytes());
    b.pushLittleInt(16, 4); b.pushLittleInt(1, 2); b.pushLittleInt(1, 2); b.pushLittleInt(rate, 4); b.pushLittleInt(rate * 2, 4); b.pushLittleInt(2, 2); b.pushLittleInt(16, 2);
    b.pushAll("data".toBytes());
    b.pushLittleInt(count * 2, 4);
    for (let i in 0..<count) { b.pushLittleInt(round(sin(2 * PI * tone * i / rate) * 16000) & 0xFFFF, 2); }
    writeBytes(path, b);
}

private class Room {
    let folder: string = createTempFolder()!;
    let world: World;
    let mixer: Mixer;
    let recorder: Recorder;

    constructor() {
        recorder = Recorder(folder);
        let files = Files { };
        files.folder = folder + "/";
        world = newWorld(Input { }, files);
        mixer = if (world.sounds is Mixer(m)) m else Mixer(files);
        world.sounds = mixer;
        writeTone(folder + "/note.wav", 0.2, 500);
        world.add("Joueur", vec(0, 0, 0)).add(Camera { });
    }

    // Laisse passer ce temps, pour de vrai.
    method wait(seconds: double) { let end = clock() + seconds; while (clock() < end) { advance(world, 0.01); sleep(0.01); } }
}

// Windows ne laisse pas lire un fichier que SDL écrit encore : là-bas, seul ce premier essai écoute, une fois la sortie fermée.
private method(string) ringOnTheRight() {
    let r = Room();
    r.world.add("Cloche", vec(3, 0, 0)).add(AudioSource { file: "note.wav" });
    r.wait(0.6);
    return r.recorder.path;
}
test "ce qui sonne à droite s'entend à droite" {
    let bytes = readBytes(ringOnTheRight())!;
    let e = loudness(bytes, 0);
    check(e.right > 0.1 && e.right > e.left * 3 && e.left > 0);
}

test "un son vient du côté où il est, et de moins en moins fort" {
    if (onWindows()) { return; }
    let r = Room();
    let bell = r.world.add("Cloche", vec(3, 0, 0));
    let s = bell.add(AudioSource { file: "note.wav" });
    r.wait(0.15);
    r.recorder.forget();
    r.wait(0.3);
    let near = r.recorder.listen();
    check(near.right > 0.1 && near.right > near.left * 3 && near.left > 0);
    bell.position = vec(-12, 0, 0);
    r.wait(0.3);
    r.recorder.forget();
    r.wait(0.3);
    let far = r.recorder.listen();
    check(far.left > far.right * 3 && far.left < near.right * 0.5);
    bell.position = vec(0, 0, -40);                     // plus loin que l'on n'entend : il attend
    r.wait(0.4);
    r.recorder.forget();
    r.wait(0.2);
    check(r.recorder.listen().left == 0 && r.mixer.count() == 1);
    bell.position = vec(0, 0, -1);                      // devant : des deux côtés pareil
    r.wait(0.3);
    r.recorder.forget();
    r.wait(0.2);
    let front = r.recorder.listen();
    check(front.left > 0.1 && abs(front.left - front.right) < 0.01);
    s.stop();
    r.wait(0.1);
    r.recorder.forget();
    r.wait(0.2);
    check(r.recorder.listen().left == 0 && r.mixer.count() == 0);
}

// La note que l'on entend, en vibrations par seconde, à gauche ou à droite.
private method(double) toneOf(path: string) {
    let bytes = readBytes(path)!;
    let value = (at: int) => { let v = bytes.littleIntAt(at, 2); return if (v > 32767) v - 65536 else v; };
    var first = -1;
    var last = -1;
    var count = 0;
    var isLow = false;
    for (let i in 0..bytes.length - 4 by 4) {
        let v = value(i) + value(i + 2);
        if (v < -400) { isLow = true; }
        // Elle remonte : une vibration de plus.
        if (v > 400 && isLow) { isLow = false; if (first < 0) { first = i; } else { count++; } last = i; }
    }
    return count * 44100.0 * 4 / max(1, last - first);
}

// Le même son, fait par `action`, puis ce que l'on en a entendu. Tout est refermé : Windows laisse alors lire le fichier.
private method(double) toneWhen(action: (Room) => void) {
    let hear = () => { let r = Room(); writeTone(r.folder + "/longue.wav", 1, 500); action(r); return r.recorder.path; };
    return toneOf(hear());
}

test "un son se joue plus aigu ou plus grave" {
    let heard = [1.0, 2.0, 0.5].map(pitch => toneWhen(r => {
        r.world.add("Cloche", vec(0, 0, -1)).add(Player { pitch: pitch }).ring();
        r.wait(0.3);
    }));
    check(abs(heard[0] - 500) < 8 && abs(heard[1] - 1000) < 16 && abs(heard[2] - 250) < 8);
}
private class Player extends Component { var pitch: double = 1; method ring() { playSound("longue.wav", 1, 30, pitch); } }

test "ce qui vient vers nous est plus aigu, et ce qui s'éloigne est plus grave" {
    check(abs(dopplerShift(0, 0) - 1) < 1e-9 && abs(dopplerShift(0, -34.3) - 1 / 0.9) < 1e-9 && abs(dopplerShift(34.3, 0) - 1.1) < 1e-9 && dopplerShift(0, -343) == 2);
    // Une sirène qui passe à 40 mètres par seconde, sans se rapprocher assez pour que sa force change beaucoup.
    let passing = (speed: double, level: double) => toneWhen(r => {
        let e = r.world.add("Sirène", vec(0, 0, if (speed > 0) -10 else -30));
        e.add(AudioSource { file: "longue.wav", range: 500, dopplerLevel: level });
        e.add(Runner { speed: speed });
        r.wait(0.5);
    });
    let away = passing(40, 1);
    let near = passing(-40, 1);
    check(away > 440 && away < 470 && near > 540 && near < 570);
    check(abs(passing(40, 0) - 500) < 8);
}
private class Runner extends Component { var speed: double = 0; override method update(seconds: double) { entity().position.z -= speed * seconds; } }

// Joue un son quand on le lui dit, puis s'en va.
private class Coin extends Component {
    method take() { playSound("note.wav"); entity().remove(); }
}

test "le son d'un objet qui s'en va finit, puis se tait" {
    if (onWindows()) { return; }
    let r = Room();
    let c = r.world.add("Pièce", vec(-2, 0, 0)).add(Coin { });
    r.wait(0.05);
    c.take();
    r.wait(0.02);
    check(r.world.find("Pièce") == null && r.mixer.count() == 1);
    r.recorder.forget();
    r.wait(0.15);
    let e = r.recorder.listen();
    check(e.left > e.right * 2 && e.right > 0);
    r.wait(0.4);
    check(r.mixer.count() == 0);
}

test "un haut-parleur sans répétition s'éteint à la fin, et se rejoue" {
    let r = Room();
    let s = r.world.add("Porte", vec(0, 0, -1)).add(AudioSource { file: "note.wav", isLooping: false });
    r.wait(0.05);
    check(s.isOn && r.mixer.count() == 1);
    r.wait(0.5);
    check(!s.isOn && r.mixer.count() == 0);
    s.play();
    r.wait(0.05);
    check(s.isOn && r.mixer.count() == 1);
}

test "en pause, le son s'arrête là où il en est" {
    let r = Room();
    r.world.playSound("note.wav");
    r.wait(0.05);
    r.mixer.hold();
    sleep(0.4);
    check(r.mixer.count() == 1);
    r.wait(0.4);
    check(r.mixer.count() == 0);
}

test "la force de tout, et le silence" {
    if (onWindows()) { return; }
    let r = Room();
    r.world.add("Musique", vec(0, 0, 0)).add(AudioSource { file: "note.wav", range: 0 });
    r.wait(0.15);
    r.recorder.forget();
    r.wait(0.2);
    let loud = r.recorder.listen();
    check(loud.left > 0.2 && abs(loud.left - loud.right) < 0.01);
    r.world.volume = 0.25;
    r.wait(0.15);
    r.recorder.forget();
    r.wait(0.2);
    check(abs(r.recorder.listen().left - loud.left * 0.25) < 0.02);
    r.mixer.isMuted = true;
    r.wait(0.15);
    r.recorder.forget();
    r.wait(0.1);
    check(r.recorder.listen().left == 0);
}

test "dix pièces prises d'un coup ne font pas dix fois plus de bruit" {
    let r = Room();
    for (let i in 1..10) { r.world.playSound("note.wav"); }
    check(r.mixer.count() == 3);
}

test "en pause, les sons du monde attendent, et la musique continue" {
    let r = Room();
    r.world.add("Cloche", vec(0, 0, -1)).add(AudioSource { file: "note.wav", isLooping: false });
    r.world.playSound("note.wav");
    r.wait(0.05);
    check(r.mixer.count() == 2);
    r.world.isPaused = true;
    r.wait(0.5);
    check(r.mixer.count() == 1);                        // la cloche, arrêtée au milieu
    r.world.playSound("note.wav");                      // ce qui commence pendant la pause s'entend
    r.wait(0.5);
    check(r.mixer.count() == 1);
    r.world.isPaused = false;
    r.wait(0.5);
    check(r.mixer.count() == 0);
}

// Un jeu entier, que l'on quitte au milieu d'un son. Sa fenêtre disparaît avant son monde : elle ne doit pas emporter les sons, que le monde rend ensuite.
private method(int) leaveWhileItRings() {
    let folder = createTempFolder()!;
    let recorder = Recorder(folder);
    writeTone(folder + "/note.wav", 0.2, 500);
    let g = Game("Essai", 64, 64, true);
    g.view.files.folder = folder + "/";
    let mixer = if (g.world.sounds is Mixer(m)) m else Mixer(g.view.files);
    mixer.isMuted = false;                              // une fenêtre cachée se tait, d'habitude
    g.world.add("Musique", vec(0, 0, 0)).add(AudioSource { file: "note.wav", range: 0 });
    g.world.playSound("note.wav");
    for (let i in 1..3) { advance(g.world, 0.01); }
    return mixer.count();
}
test "quitter un jeu pendant qu'un son s'entend ne casse rien" {
    for (let i in 1..3) { check(leaveWhileItRings() == 2); }
}

test "un fichier de sons qui manque se dit une fois, et le jeu continue" {
    let files = Files { };
    files.folder = createTempFolder()! + "/";
    let recorder = Recorder(files.folder);
    let w = newWorld(Input { }, files);
    w.playSound("rien.ogg");
    w.playSound("rien.ogg");
    writeFile(files.folder + "faux.ogg", "ceci n'est pas un son, mais un texte assez long pour le lire");
    w.playSound("faux.ogg");
    writeFile(files.folder + "faux.wav", "ceci non plus");
    w.playSound("faux.wav");
    println(files.problems.join("\n"));
    check(files.problems.length == 3 && files.problems[0].contains("rien.ogg") && files.problems[1].contains("faux.ogg") && files.problems[2].contains("faux.wav"));
}

// --- Les fichiers .ogg ---

// Combien de fois par seconde cette voie passe par zéro en montant : sa note.
private method(double) toneOf(list: int[], channels: int, channel: int, rate: int) {
    var count = 0;
    for (let i in channel + channels..<list.length by channels) { if (list[i - channels] < 0 && list[i] >= 0) { count++; } }
    return double(count) * channels * rate / list.length;
}
private method(int[]) all(v: Vorbis) { let list: int[] = []; while (true) { let more = v.next(); if (more.length == 0) { return list; } list.pushAll(more); } }

test "un fichier .ogg se décode, d'une voie ou de deux" {
    let one = Vorbis(readBytes("tests/sons/la.ogg")!);
    let list = all(one);
    check(one.rate == 44100 && one.channels == 1 && one.length == 17640 && list.length == 17640);
    check(abs(toneOf(list, 1, 0, 44100) - 440) < 5);
    var loud = 0;
    for (let v in list) { loud = max(loud, abs(v)); }
    check(loud > 14000 && loud < 19000);
    one.rewind();
    check(all(one) == list);
    let two = Vorbis(readBytes("tests/sons/deux.ogg")!);
    let both = all(two);
    check(two.channels == 2 && both.length == two.length * 2);
    check(abs(toneOf(both, 2, 0, two.rate) - 440) < 5 && abs(toneOf(both, 2, 1, two.rate) - 880) < 5);
}

test "un fichier .ogg abîmé se refuse, ou s'arrête plus tôt : jamais il n'arrête le jeu" {
    let bytes = readBytes("tests/sons/la.ogg")!;
    seedRandom(7);
    for (let turn in 1..150) {
        let b = bytes.copy();
        if (turn % 3 == 0) { while (b.length > bytes.length * turn / 200) { b.pop(); } } else { for (let k in 1..turn % 5 + 1) { b[random(0..<b.length)] = random(0..255); } }
        try { all(Vorbis(b)); } catch (e: EngineError) { }
    }
}

test "un son entendu en .ogg est celui du fichier, et recommence sans trou" {
    let reel = readSound("tests/sons/la.ogg", true);
    var size = 0;
    var k = 0;
    while (true) { let s = reel.strip(k) ?? break; size += s.size; k++; }
    check(size == 17640 * FRAME && k == 2);
    check(reel.strip(0)!.size > 0);
    let r = Room();
    copyFile("tests/sons/la.ogg", r.folder + "/la.ogg");
    r.world.playSound("la.ogg");
    r.wait(0.1);
    r.recorder.forget();
    r.wait(0.2);
    check(onWindows() || r.recorder.listen().left > 0.1);
}

// --- Ce que chaque oreille entend ---

test "la force d'un son selon l'endroit" {
    let here = vec(0, 0, 0);
    let right = vec(1, 0, 0);
    check(heard(vec(0, 0, 0), 20, here, right) == [1, 1]);
    check(heard(vec(20, 0, 0), 20, here, right) == [0, 0]);
    let a = heard(vec(5, 0, 0), 20, here, right);
    let b = heard(vec(-5, 0, 0), 20, here, right);
    check(a[1] > a[0] * 5 && abs(a[0] - b[1]) < 1e-9 && abs(a[1] - b[0]) < 1e-9);
    let far = heard(vec(0, 0, 10), 20, here, right);
    check(abs(far[0] - 0.25) < 1e-9 && abs(far[1] - 0.25) < 1e-9);
}
