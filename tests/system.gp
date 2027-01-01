import core;
import platform.partner;
import platform.system;

test "un chemin s'écrit pareil sous tous les systèmes" {
    check(isWholePath("/jeux/salle"));
    check(!isWholePath("modeles/robot.glb") && !isWholePath(""));
    check(slashed("jeux/salle") == "jeux/salle");
    // Sous Linux, « \ » est une lettre comme une autre.
    check(slashed("C:\\jeux\\salle") == (if (onWindows()) "C:/jeux/salle" else "C:\\jeux\\salle"));
    check(isWholePath("C:/jeux/salle") == onWindows());
    check(!settingsFolder().contains("\\") || !onWindows());
}

test "un jeu se construit et se lance, même dans un dossier au nom compliqué" {
    let folder = slashed(createTempFolder()!) + "/Mes jeux (essai)/Salle d'été";
    createFolder(folder + "/.engine");
    writeFile(folder + "/gallop.toml", "name = \"salle\"\nversion = \"0.1.0\"\n");
    let write = (line: string) => writeFile(folder + "/main.gp", """
        method(int) main(args: string[]) {
            if (args[0] == "--parts") { println("Spin { }"); return 0; }
            writeFile("vu.txt", args[0]);
            println("prêt");
            while (true) {
                let line = readLine() ?? return 3;
                if (line == "fin") { println("sans retour"); eprintln("aïe"); ${line} }
                println("reçu : " + line);
            }
            return 0;
        }
        """);
    // Ce que le jeu écrit, jusqu'à ce que l'on y trouve cela.
    let hear = (p: Partner, text: string) => {
        let all: string[] = [];
        let end = clock() + 10;
        while (!all.contains(text) && clock() < end) { all.pushAll(p.lines()); sleep(0.001); }
        return all;
    };
    write("return 7;");
    check(!fileExists(gameOf(folder)));
    check(buildGame(folder) == 0 && fileExists(gameOf(folder)) && readFile(folder + "/.engine/parts.blocks")!.trim() == "Spin { }");
    let p = Partner(gameOf(folder), ["l'été \"chaud\" \\ "], folder);
    p.tell("bonjour");
    check(hear(p, "reçu : bonjour") == ["prêt", "reçu : bonjour"]);
    check(readFile(folder + "/vu.txt") == "l'été \"chaud\" \\ ");
    // Un message bien plus long que ce qu'un tuyau peut garder.
    let long = "é".alignLeft(300000, 'x');
    p.tell(long);
    check(hear(p, "reçu : " + long) == ["reçu : " + long]);
    // Pendant qu'il tourne, un autre peut se construire. Une faute garde celui d'avant, et build.txt dit laquelle.
    write("return x;");
    check(buildGame(folder) != 0 && readFile(folder + "/.engine/build.txt")!.contains("« x »"));
    write("while (true) { }");
    check(buildGame(folder) == 0 && p.isRunning());
    p.tell("fin");
    let end = clock() + 10;
    while (p.isRunning() && clock() < end) { sleep(0.001); }
    check(!p.isRunning() && p.lines() == ["sans retour"] && p.complaints() == ["aïe"]);
    // Un jeu bloqué s'arrête quand on le demande.
    let q = Partner(gameOf(folder), ["x"], folder);
    q.tell("fin");
    sleep(0.05);
    check(q.isRunning());
    q.kill();
    while (q.isRunning() && clock() < end) { sleep(0.001); }
    check(!q.isRunning());
}

test "un programme qui n'existe pas se dit" {
    var text = "";
    try { let p = Partner("./absent", [], "."); text = "${p.isRunning()}"; } catch (e: EngineError) { text = e.message; }
    check(text.contains("impossible de lancer « ./absent »"));
}
