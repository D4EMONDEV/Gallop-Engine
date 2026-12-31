// Faire entendre des sons, par SDL : une tâche à elle les mêle et les donne à l'ordinateur. Le moteur lui fournit la suite de chacun, un peu d'avance.
import core;
import native;
import native.sdl;

extern "libc.so.6" or "ucrtbase.dll" { private method memcpy(to: int, from: int16[], size: int); }
extern "libSDL3.so.0" or "SDL3.dll" { private method SDL_free(place: int64); }

let FRAME = 4;                              // un échantillon : deux voies de 16 bits
private let AHEAD = 0.5;                    // ce que chacun a toujours d'avance, en secondes : un jeu qui s'arrête moins longtemps ne s'entend pas

// Un bout de son : `size` octets à cette adresse.
struct Strip { place: int; size: int; }

// Des échantillons, une voie après l'autre, gardés pour SDL.
class Samples {
    private let memory: Memory = Memory { };
    let strip: Strip;
    constructor(list: int[]) {
        let size = list.length * 2;
        let at = memory.room(max(size, 1));
        memcpy(at, list, size);
        strip = Strip { place: at, size: size };
    }
}

// Un son, bout par bout. `isFlat` : le même dans les deux oreilles, ce qu'il faut pour le placer dans l'espace.
abstract class Reel {
    let rate: int;                          // combien d'échantillons par seconde
    constructor(rate: int) { this.rate = rate; }

    // Le bout de ce rang ; null après le dernier.
    abstract method(Strip?) strip(rank: int);

    // Le même, pour quelqu'un qui le lit de son côté.
    method(Reel) again() { return this; }
}

// Un fichier .wav, tout entier en mémoire.
class Wave extends Reel {
    private let memory: Memory = Memory { };
    private let place: int;
    private let size: int;

    constructor(path: string, isFlat: bool) {
        let from = SDL_AudioSpec { };
        let to = memory.room(16);
        let length = [0];
        if (!SDL_LoadWAV(path, from, to, length)) { throw EngineError { message: "« ${path} » ne se lit pas : ${SDL_GetError() ?? ""}" }; }
        super(from.freq);
        let raw = wordsAt(to, 8)[0];
        let two = SDL_AudioSpec { format: SDL_AUDIO_S16, channels: 2, freq: from.freq };
        let one = SDL_AudioSpec { format: SDL_AUDIO_S16, channels: 1, freq: from.freq };
        var made: Strip = Strip { place: raw, size: length[0] };
        if (isFlat) { made = converted(memory, converted(memory, made, from, one), one, two); } else { made = converted(memory, made, from, two); }
        SDL_free(raw);
        place = made.place;
        size = made.size / FRAME * FRAME;
    }

    private static method(Strip) converted(memory: Memory, s: Strip, from: SDL_AudioSpec, to: SDL_AudioSpec) {
        let stream = SDL_CreateAudioStream(from, to);
        SDL_PutAudioStreamData(stream, s.place, s.size);
        SDL_FlushAudioStream(stream);
        let size = max(0, SDL_GetAudioStreamAvailable(stream));
        let at = memory.room(max(size, 1));
        SDL_GetAudioStreamData(stream, at, size);
        SDL_DestroyAudioStream(stream);
        return Strip { place: at, size: size };
    }

    override method(Strip?) strip(rank: int) {
        let step = rate / 4 * FRAME;
        let start = rank * step;
        return if (start >= size) null else Strip { place: place + start, size: min(step, size - start) };
    }
}

// Un son que l'on entend. S'il est placé dans l'espace, chaque oreille a le sien, plus ou moins fort.
class Voice {
    private let streams: int[] = [];
    private let reel: Reel;
    private var rank: int = 0;
    private var isGiven: bool = false;      // il a donné son dernier bout
    private var pitch: double = 1;
    private var isResting: bool = true;     // il attend, sans avancer
    var isLooping: bool;

    constructor(reel: Reel, isPlaced: bool, isLooping: bool) {
        this.reel = reel.again();
        this.isLooping = isLooping;
        let spec = SDL_AudioSpec { format: SDL_AUDIO_S16, channels: 2, freq: reel.rate };
        for (let ear in 0..<if (isPlaced) 2 else 1) {
            let s = SDL_CreateAudioStream(spec, spec);
            if (s == 0) { throw EngineError { message: "impossible de faire entendre un son : ${SDL_GetError() ?? ""}" }; }
            if (isPlaced) { SDL_SetAudioStreamInputChannelMap(s, if (ear == 0) [0, -1] else [-1, 1], 2); }
            streams.push(s);
        }
        feed();
    }
    destructor() { for (let s in streams) { SDL_DestroyAudioStream(s); } }

    // Lui donne de quoi continuer.
    method feed() {
        let enough = int(AHEAD * max(1, pitch) * reel.rate) * FRAME;
        while (!isGiven && SDL_GetAudioStreamQueued(streams[0]) < enough) {
            var s = reel.strip(rank);
            if (s == null && isLooping && rank > 0) { rank = 0; s = reel.strip(0); }
            if (s == null) { isGiven = true; for (let t in streams) { SDL_FlushAudioStream(t); } return; }
            for (let t in streams) { SDL_PutAudioStreamData(t, s.place, s.size); }
            rank++;
        }
    }

    method(bool) isDone() { return isGiven && SDL_GetAudioStreamAvailable(streams[0]) <= 0; }

    // Sa force, de chaque côté.
    method loud(left: double, right: double) {
        SDL_SetAudioStreamGain(streams[0], float(left));
        if (streams.length > 1) { SDL_SetAudioStreamGain(streams[1], float(right)); }
    }

    // Sa hauteur : 2, une octave plus haut et deux fois plus vite.
    method tune(to: double) {
        let p = max(0.05, min(20, to));
        if (p == pitch) { return; }
        pitch = p;
        for (let s in streams) { SDL_SetAudioStreamFrequencyRatio(s, float(p)); }
    }

    // --- Pour Output ---

    // L'entend-on, ou attend-il là où il en est ?
    method rest(isOn: bool, device: int) {
        if (isOn == isResting) { return; }
        isResting = isOn;
        if (isOn) { for (let s in streams) { SDL_UnbindAudioStream(s); } return; }
        let memory = Memory { };
        SDL_BindAudioStreams(device, memory.longs(streams), streams.length);        // les deux oreilles partent ensemble
    }
}

// Ce qui sort de l'ordinateur : ses haut-parleurs ou un casque.
class Output {
    private let device: int;
    private var isHeld: bool = false;

    constructor() {
        if (!SDL_InitSubSystem(SDL_INIT_AUDIO)) { throw EngineError { message: "cet ordinateur ne fait pas de son : ${SDL_GetError() ?? ""}" }; }
        device = SDL_OpenAudioDevice(SDL_AUDIO_DEVICE_DEFAULT_PLAYBACK, null);
        if (device == 0) {
            let why = SDL_GetError() ?? "";
            SDL_QuitSubSystem(SDL_INIT_AUDIO);
            throw EngineError { message: "cet ordinateur ne fait pas de son : ${why}" };
        }
    }
    destructor() {
        SDL_CloseAudioDevice(device);
        SDL_QuitSubSystem(SDL_INIT_AUDIO);
    }

    method hear(v: Voice) { v.rest(false, device); }
    method rest(v: Voice) { v.rest(true, device); }

    // Tout s'arrête là où il en est, ou repart.
    method hold(isOn: bool) {
        if (isOn == isHeld) { return; }
        isHeld = isOn;
        if (isOn) { SDL_PauseAudioDevice(device); } else { SDL_ResumeAudioDevice(device); }
    }
    method loud(volume: double) { SDL_SetAudioDeviceGain(device, float(max(0, volume))); }
}
