// De la mémoire que deux programmes voient à la fois : ce que l'un y écrit, l'autre le lit aussitôt. L'image d'un jeu passe par là jusqu'à l'éditeur, deux
// fois plus vite que par un tuyau.
import core;
import native;
import native.sdl;
import platform.system;

extern "libc.so.6" or "ucrtbase.dll" { private method memcpy(to: int, from: int, size: int); }

// Les fonctions qui suivent n'existent que sous l'un des deux systèmes : elles ne sont donc cherchées qu'au premier appel.
private method(int) findSystem(name: string) {
    for (let library in if (onWindows()) ["kernel32.dll"] else ["libc.so.6", "librt.so.1"]) {
        let l = SDL_LoadObject(library);
        let f = if (l == 0) 0 else SDL_LoadFunction(l, name);
        if (f != 0) { return f; }
    }
    return 0;
}

extern findSystem {
    private method(int32) shm_open(name: string, flags: int32, mode: uint32);
    private method(int32) shm_unlink(name: string);
    private method(int32) ftruncate(file: int32, size: int64);
    private method(int64) mmap(at: int64, size: int64, rights: int32, flags: int32, file: int32, from: int64);
    private method(int32) munmap(at: int64, size: int64);
    private method(int32) close(file: int32);
    private method(int64) CreateFileMappingA(file: int64, safety: int64, rights: uint32, high: uint32, low: uint32, name: string);
    private method(int64) MapViewOfFile(memory: int64, rights: uint32, high: uint32, low: uint32, size: int64);
    private method(int32) UnmapViewOfFile(at: int64);
    private method(int32) CloseHandle(memory: int64);
}

private let NEW = 0xC2;                     // Linux : lire et écrire, à condition que personne n'ait déjà pris ce nom
private let KNOWN = 2;                      // lire et écrire ce qui existe
private let ONLY_ME = 0x180;                // personne d'autre que cet utilisateur
private let BOTH = 3;                       // lire et écrire, une fois en place
private let TOGETHER = 1;                   // chacun voit ce que l'autre écrit
private let PAGES = 4;                      // Windows : les mêmes choses
private let ALL_RIGHTS = 0xF001F;

class Shared {
    let name: string;
    let size: int;
    private let at: int;                    // où ce programme la voit
    private let handle: int;

    // `isNew` la crée ; sinon, un autre programme l'a déjà fait sous ce nom.
    constructor(name: string, size: int, isNew: bool) {
        this.name = name;
        this.size = size;
        var h = 0;
        var place = 0;
        if (onWindows()) {
            h = CreateFileMappingA(-1, 0, PAGES, size >> 32, size & 0xFFFFFFFF, "Local\\" + name);
            if (h != 0) { place = MapViewOfFile(h, ALL_RIGHTS, 0, 0, size); }
        } else {
            let file = shm_open("/" + name, if (isNew) NEW else KNOWN, ONLY_ME);
            if (file >= 0) {
                if (!isNew || ftruncate(file, size) == 0) { place = mmap(0, size, BOTH, TOGETHER, file, 0); }
                if (place == -1) { place = 0; }
                close(file);
            }
        }
        handle = h;
        at = place;
        if (place == 0) { throw EngineError { message: "impossible de partager ${size} octets de mémoire avec un autre programme" }; }
    }

    destructor() {
        if (onWindows()) { UnmapViewOfFile(at); CloseHandle(handle); } else { munmap(at, size); }
    }

    // L'autre programme l'a trouvée : son nom ne sert plus. Elle disparaîtra d'elle-même avec le dernier des deux, même s'il s'arrête sur une faute.
    method forget() { if (!onWindows()) { shm_unlink("/" + name); } }

    // `place` est une adresse dans la mémoire de ce programme-ci.
    method write(place: int, count: int) { memcpy(at, place, min(count, size)); }
    method read(place: int, count: int) { memcpy(place, at, min(count, size)); }
}

test "ce que l'un écrit, l'autre le lit" {
    let a = Shared("gallop-engine-essai-${floor(clock() * 1e6)}", 16, true);
    let b = Shared(a.name, 16, false);
    a.forget();
    let m = Memory { };
    let to = m.room(16);
    a.write(m.longs([123456789, -5]), 16);
    b.read(to, 16);
    check(longsAt(to, 2) == [123456789, -5]);
    b.write(m.longs([7]), 8);
    a.read(to, 1000);                       // jamais plus que ce qu'elle contient
    check(longsAt(to, 2) == [7, -5]);
}

test "une mémoire que personne n'a créée ne s'ouvre pas" {
    if (onWindows()) { return; }            // Windows la crée alors, vide
    var text = "";
    try { let s = Shared("gallop-engine-absente", 8, false); text = s.name; } catch (e: EngineError) { text = e.message; }
    check(text.contains("impossible de partager 8 octets"));
}
