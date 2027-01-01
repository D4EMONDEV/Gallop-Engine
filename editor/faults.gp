// Le panneau « Erreurs » : ce qui empêche le jeu de se construire, ou l'a arrêté. Chaque faute se lit d'un coup d'œil, avec sa solution ; un clic mène à sa ligne.
import editor.editor;
import editor.look;
import editor.panels;
import platform.input;

struct Fault {
    file: string;
    line: int;
    text: string;                           // la phrase
    help: string = "";                      // sa solution
    also: string = "";                      // « Pareil aux lignes 5 et 6. »
    isAdvice: bool = false;                 // un conseil : le jeu se construit quand même
}

// Lit les cadres qu'écrit Gallop :
//
//     ╭─ Erreur ── spin.gp:9:13
//     │
//     │  entity().rotation.y += sped * seconds;
//     │                     ^^^^
//     │  Je ne connais pas le nom « sped ».
//     │
//     ╰─ Solution : ...
method(Fault[]) faultsIn(text: string) {
    let all: Fault[] = [];
    var now = Fault { file: "", line: 0, text: "" };
    var isIn = false;                       // dans un cadre
    var isHelp = false;
    var words: string[] = [];               // le paragraphe en cours
    let close = () => {
        let s = words.join(" ");
        words = [];
        if (s == "") { return; }
        if (isHelp) { now.help = s; } else if (s.startsWith("Pareil ")) { now.also = s; } else if (now.text == "") { now.text = s; }
    };
    let keep = () => { close(); if (isIn && now.text != "") { all.push(now); } isIn = false; };
    for (let line in text.split("\n")) {
        if (line.startsWith("╭─ ")) {
            keep();
            let p = line.substring((line.lastIndexOf("── ") ?? continue) + 3).trim().split(":");
            now = Fault { file: p[0], line: if (p.length > 1) p[1].toInt() ?? 1 else 1, text: "", isAdvice: line.contains("Conseil") };
            isIn = true;
            isHelp = false;
        } else if (!isIn) { continue; }
        else if (line.startsWith("├─ ") || line.startsWith("╰─")) {
            close();
            isHelp = line.contains("Solution : ");
            if (isHelp) { words.push(line.substring(line.indexOf(" : ")! + 3).trim()); }
        } else if (line.startsWith("│") || line.startsWith("   ")) {
            let s = (if (line.startsWith("│")) line.substring(1) else line).trim();
            if (s == "") { close(); isHelp = false; }
            else if (s.all(c => c == '^' || c == ' ')) { words = []; now.text = ""; }           // ce qui précède n'était que le code
            else { words.push(s); }
        } else { keep(); }
    }
    keep();
    return all;
}

private let TALL = 48.0;

class Faults {
    var all: Fault[] = [];

    // Combien empêchent le jeu de tourner.
    method(int) count() { return all.filter(f => !f.isAdvice).length; }

    method draw(ed: Editor, a: Area) {
        let ui = ed.ui;
        let inside = area(a.x + 6, a.y, a.width - 10, a.height - 6);
        if (all.length == 0) {
            ui.sign(Sign.Fine, area(inside.x, inside.y + inside.height / 2 - 34, inside.width, 28), 24, Ink.Good.color());
            ui.centered(area(inside.x, inside.y + inside.height / 2 - 2, inside.width, 22), "Aucune erreur : le jeu se construit.", NORMAL, Ink.Faint.color());
            return;
        }
        ui.scroll("faults", inside, all.length * TALL, (offset, b) => {
            for (let i, f in all) {
                let r = area(b.x, b.y + i * TALL - offset, b.width, TALL - 4);
                if (r.bottom() < b.y || r.y > b.bottom()) { continue; }
                ui.put("fault ${i}", r);
                let isHot = ui.isOver(r) && !ui.isBusy();
                ui.box(r, (if (isHot) Ink.Raised else Ink.Field).color(), 7);
                ui.box(area(r.x, r.y + 8, 3, r.height - 16), (if (f.isAdvice) Ink.Yellow else Ink.Bad).color(), 1);
                ui.sign(if (f.isAdvice) Sign.Warning else Sign.Wrong, r.x + 12, r.y + 13, 18, (if (f.isAdvice) Ink.Yellow else Ink.Bad).color());
                let place = "${f.file}:${f.line}";
                let wide = ui.textWidth(place, SMALL, Face.Code) + 14;
                ui.label(r.atRight(wide), place, SMALL, Ink.Blue.color(), Face.Code);
                let words = r.afterLeft(40).beforeRight(wide + 8);
                let more = [if (f.help == "") "" else "Solution : ${f.help}", f.also].copy().filter(s => s != "").join("    ");
                ui.label(area(words.x, r.y + (if (more == "") 12 else 3), words.width, 20), f.text, NORMAL, Ink.Text.color());
                ui.label(area(words.x, r.y + 22, words.width, 18), more, SMALL, Ink.Pale.color());
                if (isHot) { ui.show(Pointer.Hand); }
                ui.explain(r, if (f.help == "") f.text else "${f.text}\n${f.help}");
                if (ui.wasClicked(r)) { ed.edit(ed.folder + f.file, f.line); }
            }
        });
    }
}

test "les cadres de Gallop deviennent une liste de fautes" {
    let all = faultsIn("""
        ╭─ Conseil ── door.gp:2:8
        │
        │  import maths;
        │         ^^^^^
        │  Tu importes « maths », mais ce fichier ne s'en sert pas.
        ╰─

        ╭─ Erreur ── spin.gp:9:13
        │
        │  entity().rotation.y += sped * seconds;
        │                     ^^^^
        │  Je ne connais pas le nom « sped », et cette
        │  phrase continue.
        │
        │  Pareil à la ligne 12.
        │
        ├─ Pourquoi : c'est ainsi
        │  depuis toujours.
        ╰─ Solution : écris « speed »,
           sur une ligne ou deux.

        1 erreur
        """);
    check(all.length == 2);
    check(all[0] == Fault { file: "door.gp", line: 2, text: "Tu importes « maths », mais ce fichier ne s'en sert pas.", isAdvice: true });
    check(all[1] == Fault { file: "spin.gp", line: 9, text: "Je ne connais pas le nom « sped », et cette phrase continue.", help: "écris « speed », sur une ligne ou deux.", also: "Pareil à la ligne 12." });
    // Celle d'un programme qui s'arrête n'a pas de code.
    let run = faultsIn("un tour\n╭─ Erreur ── spin.gp:8\n│\n│  La place 90 n'existe pas : ce tableau a 2 éléments.\n╰─");
    check(run == [Fault { file: "spin.gp", line: 8, text: "La place 90 n'existe pas : ce tableau a 2 éléments." }]);
    check(faultsIn("Le jeu est prêt").length == 0);
}
