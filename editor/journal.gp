// Le panneau « Journal » : ce que disent l'éditeur, le jeu et Gallop. Une faute mène à sa ligne.
import editor.editor;
import editor.look;
import editor.panels;
import platform.input;

private struct Note { text: string; isBad: bool; time: string; }

private let TALL = 20.0;                    // une ligne
private let MOST = 1000;                    // combien il en garde

class Journal {
    private let notes: Note[] = [];
    private var isNew: bool = false;        // la dernière doit se voir

    method add(text: string, isBad: bool) {
        for (let line in text.split("\n")) { notes.push(Note { text: line, isBad: isBad, time: string(now()).substring(11, 19) }); }
        while (notes.length > MOST) { notes.removeAt(0); }
        isNew = true;
    }

    // Tout ce qu'il contient, sauf ce qu'il dit à chaque scène ouverte.
    method(string) text() { return notes.map(n => n.text).filter(t => !t.endsWith(" objets")).join("\n"); }

    // `head` : la place qui reste à droite des onglets.
    method draw(ed: Editor, a: Area, head: Area) {
        let ui = ed.ui;
        let clean = head.atRight(26);
        if (ui.tool(clean, Sign.Broom, "Vider le journal", false, notes.length > 0)) { notes.clear(); }
        let inside = area(a.x + 6, a.y, a.width - 10, a.height - 6);
        if (isNew) { ui.reveal("notes", (notes.length - 1) * TALL, TALL, inside.height); isNew = false; }
        if (notes.length == 0) { ui.centered(inside, "Rien à signaler.", NORMAL, Ink.Faint.color()); }
        ui.scroll("notes", inside, notes.length * TALL, (offset, b) => {
            for (let i, n in notes) {
                let line = area(b.x, b.y + i * TALL - offset, b.width, TALL);
                if (line.bottom() < b.y || line.y > b.bottom()) { continue; }
                let at = if (n.isBad) sourceIn(n.text) else null;
                if (at != null && ui.isOver(line) && !ui.isBusy()) { ui.box(line, Ink.Raised.color(), 5); ui.show(Pointer.Hand); }
                ui.label(area(line.x + 8, line.y, 60, TALL), n.time, SMALL, Ink.Faint.color());
                ui.text(line.x + 70, line.y + 2, n.text, 12, (if (n.isBad) Ink.Bad else Ink.Text).color(), Face.Code);
                if (at != null && ui.wasClicked(line)) { ed.edit(ed.folder + at.file, at.line); }
            }
        });
    }
}

// Où mène une ligne comme « ╭─ Erreur ── spin.gp:9:13 ».
private struct Source { file: string; line: int; }
private method(Source?) sourceIn(text: string) {
    let from = (text.lastIndexOf("── ") ?? return null) + 3;
    let parts = text.substring(from, text.length).split(":");
    if (parts.length < 2 || !parts[0].endsWith(".gp")) { return null; }
    return Source { file: parts[0], line: parts[1].trim().toInt() ?? return null };
}

test "une ligne du journal mène à la faute" {
    check(sourceIn("╭─ Erreur ── spin.gp:9:13") == Source { file: "spin.gp", line: 9 });
    check(sourceIn("╭─ Erreur ── spin.gp:8") == Source { file: "spin.gp", line: 8 });
    check(sourceIn("Le jeu est prêt") == null);
}
