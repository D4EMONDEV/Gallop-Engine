// Ce que coûte d'écrire dans un long code : gallop run benchmarks/code.gp
//
// L'éditeur s'ouvre sans fenêtre sur un code de plus en plus long. Une image compte ce que fait l'éditeur, et ce que la carte dessine.
import editor.code.text;
import editor.editor;
import editor.project;
import platform.input;

private method(double) short(x: double) { return round(x * 100) / 100.0; }

private method measure(parts: int) {
    let folder = "${createTempFolder()!}/jeu";
    createProject(folder);
    var code = "import engine;\n";
    for (let i in 1..parts) {
        code += "\n// La méthode ${i}, qui compte jusqu'à ${i}.\nmethod(int) count${i}(from: int) {\n    var total = from;\n    for (let n in 1..${i}) {\n        total += n * 2;      // deux fois ce nombre\n        if (total > 1000) { println(\"trop : \${total}\"); }\n    }\n    return total;\n}\n";
    }
    writeFile(folder + "/long.gp", code);
    let ed = Editor(folder + "/", "Mesure", true);
    openIn(ed);
    ed.isHelped = false;
    let input = ed.screen.input;
    ed.ui.front.isUncapped = true;
    let turn = (act: (Input) => void) => { ed.screen.read(); act(input); ed.elapsed = 1 / 60.0; ed.frame(); };
    let time = (what: string, count: int, act: (Input) => void) => {
        turn(i => { });
        let from = clock();
        for (let i in 1..count) { turn(act); }
        printf("   ${what} ${string(short((clock() - from) * 1000 / count)).alignRight(5)} ms");
    };
    for (let i in 1..20) { turn(i => { }); }
    printf("${string(code.split("\n").length).alignRight(6)} lignes :");
    time("la scène", 100, i => { });
    ed.edit("long.gp", 3);
    let p = ed.codes.front!;
    time("le code", 100, i => { });
    time("une lettre en haut", 100, i => { i.typed = "x"; });
    p.text.go(p.text.end(), false);
    time("tout en bas", 100, i => { i.typed = "x"; });
    p.text.go(placeAt(0, 0), false);
    time("un /* en haut", 20, i => { if (p.text.lines[0].startsWith("/*")) { p.text.undoLast(); } else { i.typed = "/*"; } });
    println("");
}

method main() { for (let n in [5, 100, 1000]) { measure(n); } }
