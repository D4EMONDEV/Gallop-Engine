// Des feux et des fumées, de plus en plus, dans des images de 1280 x 720 et une fenêtre cachée : ce qu'ils coûtent au processeur, puis à l'image entière.
//
//     gallop run benchmarks/particles.gp
import core;
import maths.space;
import particles;
import platform.input;
import platform.screen;
import render.front;
import runtime.kinds;
import runtime.view;
import scene;

method(double) mid(t: double[]) { t.sort(); return round(t[t.length / 2] * 100) / 100.0; }

method main() {
    let s = Screen("Banc", 1280, 720, true);
    let front = Front(instance => s.surface(instance));
    println(front.card.name);
    front.isUncapped = true;
    for (let isSmoke in [false, true]) {
        for (let n in [0, 1000, 10000, 100000]) {
            seedRandom(3);
            let w = newWorld(Input { });
            w.add("Sol", vec(0, -0.5, 0)).add(Shape { });
            // Dix objets, qui en font naître autant qu'il en meurt. Une étincelle est petite ; une bouffée couvre ce qui est derrière.
            for (let i in 0..<10) {
                w.add("Source ${i}", vec((i - 4.5) * 2, 0, -8)).add(ParticleSystem {
                    form: if (isSmoke) ParticleForm.Smoke else ParticleForm.Spark, rate: n / 10.0, lifetime: 1, speed: 4, spread: 30,
                    size: if (isSmoke) 0.6 else 0.05, emission: if (isSmoke) 0 else 2, color: Color.White, turbulence: 0.3
                });
            }
            let view = View(front);
            let c = Viewpoint { position: vec(0, 2, 6), pitch: -3 };
            let step: double[] = []; let make: double[] = []; let whole: double[] = [];
            for (let i in 0..<140) {
                let a = clock();
                w.update(1.0 / 60);
                let b = clock();
                front.begin(1280, 720);
                view.draw(w, c, 0, 0, 1280, 720);
                let d = clock();
                front.show();
                let e = clock();
                if (i > 80) { step.push((b - a) * 1000); make.push((d - b) * 1000); whole.push((e - a) * 1000); }
            }
            let count = w.every<ParticleSystem>().map(p => p.count()).sum();
            println("${if (isSmoke) "bouffées  " else "étincelles"} ${string(count).alignRight(7)} : pas ${mid(step)} ms, préparer ${mid(make)} ms, image entière ${mid(whole)} ms");
        }
    }
}
