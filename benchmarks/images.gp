// Des images de 1280 x 720, avec de plus en plus d'objets qui tournent, posés au hasard. Dans une fenêtre cachée.
//
//     gallop run benchmarks/images.gp
//     gallop run benchmarks/images.gp "cubes sans ombre"             10 000 objets seulement, sans ceci ou cela
import core;
import maths.space;
import platform.input;
import platform.screen;
import render.front;
import runtime.kinds;
import runtime.view;
import scene;

class Spin extends Component { override method update(seconds: double) { entity().rotation.y += 90 * seconds; } }

method(double) mid(t: double[]) { t.sort(); return round(t[t.length / 2] * 100) / 100.0; }

method main(args: string[]) {
    let s = Screen("Banc", 1280, 720, true);
    let front = Front(instance => s.surface(instance));
    println(front.card.name);
    front.isUncapped = true;
    let mode = if (args.length > 0) args[0] else "";
    for (let n in if (mode == "") [100, 1000, 5000, 10000, 20000] else [10000]) {
        seedRandom(3);
        let w = newWorld(Input { });
        w.add("Sol", vec(0, -0.5, 0)).add(Shape { });
        let forms = [Form.Box, Form.Sphere, Form.Cylinder, Form.Cone];
        let side = sqrt(n) * 1.6;
        for (let i in 0..<n) {
            let e = w.add("Objet ${i}", vec((random() - 0.5) * side, 0.5, -random() * side));
            e.add(Shape { form: if (mode.contains("cubes")) Form.Box else forms[i % 4], color: rgb(100 + i % 150, 120, 180) });
            e.add(Spin { });
        }
        w.sky.hasShadows = !mode.contains("sans ombre");
        if (mode.contains("sans ciel")) { w.sky.isReal = false; w.sky.halo = 0; }
        let view = View(front);
        let c = Viewpoint { position: vec(0, side / 6 + 2, 6), pitch: -20 };
        let step: double[] = []; let make: double[] = []; let whole: double[] = [];
        for (let i in 0..<50) {
            let a = clock();
            w.update(0.016);
            let b = clock();
            front.begin(1280, 720);
            view.draw(w, c, 0, 0, 1280, 720);
            let d = clock();
            front.show();
            let e = clock();
            if (i > 8) { step.push((b - a) * 1000); make.push((d - b) * 1000); whole.push((e - a) * 1000); }
        }
        println("${mode}${string(n).alignRight(6)} objets : pas ${mid(step)} ms, préparer ${mid(make)} ms, image entière ${mid(whole)} ms");
    }
}
