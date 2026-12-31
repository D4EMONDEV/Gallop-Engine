// Les sons d'un jeu : .wav, que SDL sait lire, et .ogg, dix fois moins lourd, que lit vorbis.gp.
import asset.vorbis;
import core;
import platform.sound;

private let LONG = 30;                      // un son plus long, une musique par exemple, n'est pas gardé en mémoire une fois décodé

method(Reel) readSound(path: string, isFlat: bool) {
    if (path.toLower().endsWith(".wav")) { return Wave(path, isFlat); }
    let bytes = readBytes(path) ?? throw EngineError { message: "« ${path} » ne s'ouvre pas" };
    try { return Ogg(bytes, isFlat); } catch (e: EngineError) { throw EngineError { message: "« ${path} » : ${e.message}" }; }
}

// Décodé à mesure qu'on l'écoute.
class Ogg extends Reel {
    private let bytes: int[];
    private let isFlat: bool;
    private let from: Vorbis;
    private let made: Samples[] = [];       // les bouts déjà décodés
    private var first: int = 0;             // le rang du premier d'entre eux

    constructor(bytes: int[], isFlat: bool) {
        let v = Vorbis(bytes);
        super(v.rate);
        from = v;
        this.bytes = bytes;
        this.isFlat = isFlat;
    }

    private method(bool) isKept() { return from.length > 0 && from.length <= LONG * rate; }
    override method(Reel) again() { return if (isKept()) this else Ogg(bytes, isFlat); }

    override method(Strip?) strip(rank: int) {
        if (rank < first) { from.rewind(); made.clear(); first = 0; }
        while (rank >= first + made.length) {
            let list: int[] = [];
            while (list.length < rate / 2) {
                let more = from.next();
                if (more.length == 0) { break; }
                gather(more, list);
            }
            if (list.length == 0) { return null; }
            made.push(Samples(list));
            if (!isKept() && made.length > 1) { made.removeAt(0); first++; }
        }
        return made[rank - first].strip;
    }

    // Ajoute ces échantillons, ramenés à deux voies.
    private method gather(more: int[], list: int[]) {
        let count = from.channels;
        if (count == 1) { for (let v in more) { list.push(v); list.push(v); } return; }
        if (count == 2 && !isFlat) { list.pushAll(more); return; }
        let right = if (count == 3 || count > 4) 2 else 1;          // Vorbis range la voie du milieu en deuxième
        for (let i in 0..<more.length by count) {
            let l = more[i];
            let r = more[i + right];
            if (isFlat) { let m = (l + r) / 2; list.push(m); list.push(m); } else { list.push(l); list.push(r); }
        }
    }
}
