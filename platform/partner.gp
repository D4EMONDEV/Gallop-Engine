// Un autre programme, lancé par celui-ci : on lui écrit des lignes, ou des messages, on lit les siens, et l'on sait quand il s'arrête. Rien de tout cela
// n'attend : un programme bloqué, ou mort, ne bloque pas celui qui l'a lancé.
import core;
import native;
import native.sdl;
import platform.system;

private let ROOM = 1 << 16;                 // combien d'octets lire à la fois

class Partner {
    private let code: int;                  // celui de SDL
    private let memory: Memory = Memory { };
    private let room: int;
    private let said: Pipe;
    private let wrong: Pipe;
    private let input: int;
    private var waiting: int[] = [];        // ce qu'il n'a pas encore pris
    private var end: int? = null;

    constructor(program: string, args: string[], folder: string) {
        let p = SDL_CreateProperties();
        let r = memory.room(ROOM);
        room = r;
        SDL_SetPointerProperty(p, SDL_PROP_PROCESS_CREATE_ARGS_POINTER, memory.longs(([program] + args).map(a => memory.text(a)) + [0]));
        SDL_SetStringProperty(p, SDL_PROP_PROCESS_CREATE_WORKING_DIRECTORY_STRING, folder);
        for (let name in [SDL_PROP_PROCESS_CREATE_STDIN_NUMBER, SDL_PROP_PROCESS_CREATE_STDOUT_NUMBER, SDL_PROP_PROCESS_CREATE_STDERR_NUMBER]) {
            SDL_SetNumberProperty(p, name, SDL_PROCESS_STDIO_APP);
        }
        // Sous Windows, un programme sans fenêtre ouvrirait sinon un terminal. Il faut alors se passer de son code de fin.
        if (onWindows()) { SDL_SetBooleanProperty(p, SDL_PROP_PROCESS_CREATE_BACKGROUND_BOOLEAN, true); }
        let c = SDL_CreateProcessWithProperties(p);
        SDL_DestroyProperties(p);
        code = c;
        if (c == 0) { throw EngineError { message: "impossible de lancer « ${program} » : ${SDL_GetError() ?? ""}" }; }
        input = SDL_GetProcessInput(c);
        said = Pipe { from: SDL_GetProcessOutput(c), room: r };
        wrong = Pipe { from: SDL_GetPointerProperty(SDL_GetProcessProperties(c), SDL_PROP_PROCESS_STDERR_POINTER, 0), room: r };
    }

    destructor() {
        if (code == 0) { return; }
        if (isRunning()) { SDL_KillProcess(code, true); }
        SDL_DestroyProcess(code);
    }

    method(bool) isRunning() {
        if (end != null) { return false; }
        let c = [0];
        if (!SDL_WaitProcess(code, false, c)) { return true; }
        end = c[0];
        return false;
    }

    // L'arrête tout de suite, même s'il ne répond plus.
    method kill() { if (isRunning()) { SDL_KillProcess(code, true); } }

    // Lui écrit cette ligne.
    method tell(line: string) { write((line + "\n").toBytes()); }

    // Lui écrit un message, précédé de sa taille : c'est ainsi que parle « gallop lsp ».
    method send(message: string) {
        let bytes = message.toBytes();
        write("Content-Length: ${bytes.length}\r\n\r\n".toBytes() + bytes);
    }

    private method write(bytes: int[]) {
        waiting.pushAll(bytes);
        push();
    }
    private method push() {
        while (waiting.length > 0) {
            let some = if (waiting.length > ROOM) waiting.slice(0, ROOM) else waiting;
            setBytes(room, some, some.length);
            let n = SDL_WriteIO(input, room, some.length);
            // Windows attendrait que l'autre ait tout lu, et lui, peut-être, que nous lisions sa réponse : personne n'avancerait plus.
            if (!onWindows()) { SDL_FlushIO(input); }
            if (n <= 0) { return; }         // il n'a plus de place : la suite partira la prochaine fois
            waiting = waiting.slice(n, waiting.length);
        }
    }

    // Les lignes qu'il a écrites depuis la dernière fois ; puis celles où il se plaint. Quand il s'est arrêté, la dernière peut ne pas être finie.
    method(string[]) lines() {
        push();
        return said.lines(!isRunning());
    }
    // Ses messages, chacun précédé de sa taille.
    method(string[]) messages() {
        push();
        return said.messages();
    }
    method(string[]) complaints() { return wrong.lines(!isRunning()); }
}

// Ce qui arrive d'un programme.
private class Pipe {
    let from: int;
    let room: int;
    private var rest: int[] = [];           // une ligne qui n'est pas finie

    private method read() {
        while (true) {
            let n = SDL_ReadIO(from, room, ROOM);
            if (n <= 0) { return; }
            rest.pushAll(bytesAt(room, n));
        }
    }

    // Avant chaque message, des lignes finies par \r\n, dont sa taille, puis une ligne vide.
    method(string[]) messages() {
        read();
        let all: string[] = [];
        var start = 0;
        while (true) {
            var at = start;
            while (at + 3 < rest.length && !(rest[at] == 13 && rest[at + 1] == 10 && rest[at + 2] == 13 && rest[at + 3] == 10)) { at++; }
            if (at + 3 >= rest.length) { break; }
            let head = textOf(rest.slice(start, at)).toLower();
            let size = head.substring((head.indexOf("content-length:") ?? { start = at + 4; continue; }) + 15).split("\r")[0].trim().toInt() ?? 0;
            if (at + 4 + size > rest.length) { break; }
            all.push(textOf(rest.slice(at + 4, at + 4 + size)));
            start = at + 4 + size;
        }
        if (start > 0) { rest = rest.slice(start, rest.length); }
        return all;
    }

    method(string[]) lines(isOver: bool) {
        read();
        let all: string[] = [];
        var start = 0;
        for (let i, b in rest) { if (b == 10) { all.push(textOf(rest.slice(start, i))); start = i + 1; } }
        if (start > 0) { rest = rest.slice(start, rest.length); }
        if (isOver && rest.length > 0) { all.push(textOf(rest)); rest = []; }
        return all;
    }

    // Windows finit ses lignes par deux caractères.
    private static method(string) textOf(bytes: int[]) {
        let b = if (bytes.length > 0 && bytes.last() == 13) bytes.slice(0, bytes.length - 1) else bytes;
        return b.toText() ?? "(une ligne qui n'est pas du texte)";
    }
}
