// Ce que coûte un jeu qui tourne dans son propre programme : gallop run benchmarks/editor.gp
//
// L'éditeur s'ouvre sans fenêtre sur un jeu neuf, puis sur le même avec bien plus de formes, et dessine aussi vite qu'il peut.
import editor.editor;
import editor.project;
import maths.space;
import scene;

private method(double) short(x: double) { return round(x * 10) / 10.0; }

private method measure(shapes: int) {
    let folder = "${createTempFolder()!}/jeu";
    createProject(folder);
    let ed = Editor(folder + "/", "Mesure", true);
    openIn(ed);
    for (let i in 0..<shapes) {
        let e = ed.world.add("Forme", vec(i % 100 - 50, 0.5 + i / 10000, -(i / 100) % 100));
        e.scale = vec(0.5, 0.5, 0.5);
        e.add(Shape { });
    }
    ed.ui.front.isUncapped = true;
    let turn = () => { ed.screen.read(); ed.elapsed = 1 / 60.0; ed.frame(); };
    for (let i in 1..20) { turn(); }
    let from = clock();
    for (let i in 1..100) { turn(); }
    let still = (clock() - from) * 10;
    ed.launch();
    let end = clock() + 20;
    while ((ed.play?.images ?? 0) < 20 && clock() < end) { turn(); }
    let p = ed.play ?? { println(ed.journal()); return; };
    let before = p.images;
    let start = clock();
    for (let i in 1..200) { turn(); }
    let time = (clock() - start) * 5;
    println("${string(shapes).alignRight(6)} formes : ${short(still)} ms par image sans jouer, ${short(time)} en jouant ; le jeu en prend ${short(p.played + p.drawn)}, et ${p.images - before} de ses images sont arrivées à temps sur 200");
}

method main() { for (let n in [0, 1000, 5000]) { measure(n); } }
