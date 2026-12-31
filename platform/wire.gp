// Un autre programme de cet ordinateur, qui nous rejoint par un port et avec qui l'on échange des messages. Rien de tout cela n'attend.

class Wire {
    let port: int;                          // où le rejoindre
    private let server: Server;
    private let joined: Channel<Connection>;
    private let heard: Channel<string>;     // ses messages, lus par une tâche à part
    private var line: Connection? = null;
    private var waiting: string = "";       // ce qu'on lui a dit avant qu'il n'arrive

    constructor() {
        let s = listen("localhost", 0);
        server = s;
        port = s.port;
        let j = Channel<Connection>();
        let h = Channel<string>();
        joined = j;
        heard = h;
        start(() => {
            try {
                let c = s.accept();
                j.send(c);
                while (true) { h.send(messageOf(c) ?? break); }
            } catch (e: NetworkError) { }               // l'un des deux s'en va
            h.close();
        });
    }

    destructor() { close(); }

    method(bool) isJoined() { return line != null; }

    // Lui envoie ce message, précédé de sa taille ; dès qu'il sera là, s'il n'y est pas encore.
    method send(message: string) {
        waiting += "Content-Length: ${message.toBytes().length}\r\n\r\n${message}";
        push();
    }
    private method push() {
        if (line == null) { line = joined.receive(0); }
        let c = line ?? return;
        if (waiting == "") { return; }
        let text = waiting;
        waiting = "";
        try { c.write(text); } catch (e: NetworkError) { }
    }

    // Son prochain message ; null s'il n'arrive pas en tant de secondes.
    method(string?) receive(seconds: double) {
        push();
        return heard.receive(seconds);
    }

    method close() {
        server.close();
        if (line == null) { line = joined.receive(0); }
        line?.close();
    }
}

// Des lignes, dont celle qui donne sa taille ; puis une ligne vide, et le message. Null quand l'autre s'en va.
private method(string?) messageOf(c: Connection) {
    var size = 0;
    while (true) {
        let line = (c.readLine() ?? return null).trim();
        if (line == "") { break; }
        if (line.toLower().startsWith("content-length:")) { size = line.substring(15).trim().toInt() ?? 0; }
    }
    return c.readInput(size);
}

test "un programme nous rejoint, et l'on se parle sans attendre" {
    let w = Wire();
    check(!w.isJoined() && w.receive(0) == null);
    w.send("bonjour, ça va ?");                         // il n'est pas encore là
    let c = connect("localhost", w.port);
    c.write("Content-Length: 4\r\n\r\noui\nContent-Length: 7\r\n\r\nl'été");
    check(w.receive(2) == "oui\n");
    check(w.receive(2) == "l'été" && w.isJoined());
    check(w.receive(0) == null);
    check(messageOf(c) == "bonjour, ça va ?");
    c.close();
}
