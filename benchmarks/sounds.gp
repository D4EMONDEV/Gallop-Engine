// Combien coûtent les sons, sans les faire entendre : SDL_AUDIO_DRIVER=dummy gallop run benchmarks/sounds.gp
import asset.sound;
import asset.vorbis;
import audio;
import maths.space;
import platform.input;
import runtime.kinds;
import runtime.play;
import scene;

private let FILE = "samples/chamboule-tout/sons/orgue.ogg";

method main() {
    for (let count in [10, 50, 200]) {
        let w = newWorld(Input { });
        w.add("Joueur", vec(0, 0, 0)).add(Camera { });
        for (let i in 1..count) { w.add("Son ${i}", vec(cos(2 * PI * i / count) * 8, 0, sin(2 * PI * i / count) * 8)).add(AudioSource { file: FILE }); }
        let first = clock();
        advance(w, 0.016);
        let start = clock();
        var worst = 0.0;
        for (let i in 1..200) { let t = clock(); w.sounds!.step(w, 0.016); worst = max(worst, clock() - t); sleep(0.004); }
        let spent = clock() - start - 200 * 0.004;
        println("${count} sons placés : ${round((start - first) * 1000)} ms pour commencer, puis ${round(spent / 200 * 1e6) / 1000.0} ms par image, au pire ${round(worst * 1e6) / 1000.0}");
    }
    let bytes = readBytes(FILE)!;
    let start = clock();
    var count = 0;
    var rate = 1;
    for (let i in 1..20) { let v = Vorbis(bytes); rate = v.rate; while (true) { let n = v.next().length; if (n == 0) { break; } count += n / v.channels; } }
    println("une minute de .ogg, d'une seule voie, se décode en ${round((clock() - start) * 1000 / (double(count) / rate / 60))} ms");
}
