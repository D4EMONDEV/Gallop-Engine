// Le panneau « Mesures » : ce que prend chaque image, et de quoi est faite la scène.
import editor.editor;
import editor.look;
import editor.panels;
import physics;
import scene;

private let KEPT = 240;                     // combien d'images il retient
private let EASY = 1000 / 60.0;             // ce que l'on a pour une image, à 60 par seconde

// En millièmes de seconde : ce que prend le jeu, puis son dessin, et le temps entre deux images de l'éditeur.
private struct Moment { played: double; drawn: double; whole: double; }

class Meter {
    private var all: Moment[] = [];
    private var last: int = 0;              // la dernière image du jeu que l'on a comptée

    // Retient cette image de l'éditeur, et celle du jeu si elle vient d'arriver.
    method add(ed: Editor) {
        var m = Moment { played: 0, drawn: 0, whole: ed.elapsed * 1000 };
        if (let p = ed.play) {
            if (p.images == last) { return; }
            last = p.images;
            m.played = p.played;
            m.drawn = p.drawn;
        } else { last = 0; }
        all.push(m);
        if (all.length > KEPT) { all.removeAt(0); }
    }
    method restart() { all = []; }

    method draw(ed: Editor, a: Area) {
        let ui = ed.ui;
        let b = area(a.x + 14, a.y + 2, a.width - 28, a.height - 12);
        let isOn = ed.isRunning();
        let recent = all.slice(max(0, all.length - 60), all.length);
        let mean = (f: (Moment) => double) => if (recent.length == 0) 0.0 else recent.map(f).sum() / recent.length;
        // À gauche, les nombres : la moyenne de la dernière seconde.
        var y = b.y;
        let line = (name: string, value: string, ink: Ink?) => {
            let r = area(b.x, y, 232, 21);
            if (let i = ink) { ui.box(area(r.x, r.y + 6, 9, 9), i.color(), 2); }
            ui.label(area(r.x + 17, r.y, 140, r.height), name, NORMAL, Ink.Pale.color());
            ui.label(area(r.x + 156, r.y, 76, r.height), value, NORMAL, Ink.Text.color());
            y += 21;
        };
        if (isOn) {
            line("Le jeu", ms(mean(m => m.played)), Ink.Blue);
            line("Son dessin", ms(mean(m => m.drawn)), Ink.Violet);
        } else { line("Entre deux images", ms(mean(m => m.whole)), Ink.Steel); }
        y += 5;
        let w = ed.world;
        line("Objets", "${w.all().length}", null);
        line("Formes et fichiers 3D", "${w.group<Shape>().length + w.group<Model>().length}", null);
        line("Lampes", "${w.group<Light>().length}", null);
        line("Solides", "${w.group<Collider>().length}", null);
        if (b.width > 380) { graph(ui, b.afterLeft(256), isOn); }
    }

    // À droite, une barre par image.
    private method graph(ui: Ui, a: Area, isOn: bool) {
        let bars = area(a.x, a.y + 4, a.width - 62, a.height - 8);
        ui.box(bars, Ink.Field.color(), 6);
        let value = (m: Moment) => if (isOn) m.played + m.drawn else m.whole;
        var most = EASY * 1.4;
        for (let m in all) { most = max(most, min(value(m) * 1.1, 120)); }
        let tall = bars.height - 8;
        let at = (x: double) => bars.bottom() - 4 - min(1, x / most) * tall;
        let wide = (bars.width - 8) / KEPT;
        ui.within(bars, () => {
            for (let i, m in all) {
                let x = bars.right() - 4 - (all.length - i) * wide;
                let thin = max(1, wide - (if (wide > 3) 1 else 0));
                if (!isOn) { ui.rect(area(x, at(m.whole), thin, bars.bottom() - 4 - at(m.whole)), Ink.Steel.color()); continue; }
                let middle = at(m.played);
                ui.rect(area(x, middle, thin, bars.bottom() - 4 - middle), Ink.Blue.color());
                ui.rect(area(x, at(m.played + m.drawn), thin, middle - at(m.played + m.drawn)), Ink.Violet.color());
            }
            ui.rect(area(bars.x, at(EASY), bars.width, 1), Ink.Pale.color());
        });
        ui.label(area(bars.right() + 8, at(EASY) - 9, 54, 18), "16,7 ms", SMALL, Ink.Pale.color());
        ui.explain(bars, "Ce que prend chaque image. Sous le trait, le jeu tient 60 images par seconde");
    }
}

private method(string) ms(x: double) { return if (x > 0 && x < 0.05) "< 0,1 ms" else "${short(round(x * 10) / 10.0)} ms"; }
