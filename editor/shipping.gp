// La fenêtre « Exporter le jeu » : ce que recevra un joueur, et le bouton qui le prépare.
import core;
import editor.editor;
import editor.export;
import editor.faults;
import editor.look;
import editor.panels;
import platform.system;

private let PICTURE = 84.0;

class ExportBox {
    private var icon: Image? = null;
    private var iconPath: string? = null;   // celle que l'on montre
    private var isZipped: bool = true;
    private var isAtWork: bool = false;
    private var shipment: Shipment? = null;

    constructor(ed: Editor) { look(ed); }

    private method look(ed: Editor) {
        if (iconPath == ed.options.icon) { return; }
        iconPath = ed.options.icon;
        try { icon = iconOf(ed.folder, ed.options.icon); } catch (e: EngineError) { icon = null; }
    }

    method draw(ed: Editor, a: Area) {
        let ui = ed.ui;
        look(ed);
        if (isAtWork) { if (let s = ed.exported()) { shipment = s; isAtWork = false; } }
        let s = ed.options;
        let name = if (s.name == "") ed.name else s.name;
        let hasScene = s.scene != "" && fileExists(ed.folder + s.scene);
        let b = a.inner(20);
        ui.label(b.atTop(24), "Exporter le jeu", NORMAL, Ink.Text.color(), Face.Bold);
        ui.label(area(b.x, b.y + 24, b.width, 20), "Un dossier prêt à donner : celui qui le reçoit n'a rien à installer.", SMALL, Ink.Pale.color());

        // Ce que l'on livre.
        let card = area(b.x, b.y + 56, b.width, PICTURE + 24);
        ui.box(card, Ink.Field.color(), 8);
        let place = area(card.x + 12, card.y + 12, PICTURE, PICTURE);
        if (let i = icon) {
            let k = PICTURE / max(i.width, i.height);
            ui.picture(i, area(place.x + (PICTURE - i.width * k) / 2, place.y + (PICTURE - i.height * k) / 2, i.width * k, i.height * k), Color.White);
        } else { ui.centered(place, "Icône illisible", SMALL, Ink.Bad.color()); }
        let words = card.afterLeft(PICTURE + 28).beforeRight(12);
        ui.label(area(words.x, card.y + 12, words.width, 30), name, 20, Ink.Text.color(), Face.Bold);
        ui.label(area(words.x, card.y + 42, words.width, 20), "Version ${s.version}", SMALL, Ink.Pale.color());
        ui.label(area(words.x, card.y + 62, words.width, 20), if (hasScene) "Commence par ${s.scene}" else if (s.scene == "") "Il lui manque une première scène" else "Sa première scène, ${s.scene}, n'existe pas", SMALL,
            (if (hasScene) Ink.Pale else Ink.Bad).color());
        if (ui.button(area(words.right() - 100, card.bottom() - 38, 100, 26), "Réglages...", false, !isAtWork)) { ui.close(); ed.askOptions(); return; }

        let line = area(b.x, card.bottom() + 12, b.width, 24);
        ui.put("zip", line.atLeft(17));
        let now = ui.check(line.atLeft(260), isZipped);
        if (!isAtWork) { isZipped = now; }
        ui.label(line.afterLeft(26), "Faire aussi une archive .zip, à envoyer", NORMAL, Ink.Text.color());

        told(ui, area(b.x, line.bottom() + 12, b.width, b.bottom() - 42 - line.bottom() - 12), ed.folder);

        let end = area(b.x, b.bottom() - 30, b.width, 30);
        let isReady = shipment?.export != null;
        if (isReady && ui.button(end.beforeRight(236).atRight(150), Sign.Folder, "Ouvrir le dossier")) { ed.reach(ed.folder + "export"); }
        if (ui.button(end.beforeRight(108).atRight(120), if (isReady) "Recommencer" else "Exporter", !isReady, hasScene && !isAtWork && !ed.isBuilding())) { shipment = null; isAtWork = true; ed.export(isZipped); return; }
        if (!isAtWork && (ui.button(end.atRight(100), "Fermer", isReady, true) || !ui.isBusy() && ui.input.wasPressed(Key.Escape))) { ui.close(); }
    }

    // Où cela en est.
    private method told(ui: Ui, a: Area, folder: string) {
        var top = a.y;
        let say = (text: string, ink: Ink) => {
            for (let l in ui.wrap(text, SMALL, Face.Plain, a.width)) {
                if (top + 17 > a.bottom()) { return; }
                ui.label(area(a.x, top, a.width, 17), l, SMALL, ink.color());
                top += 17;
            }
            top += 6;
        };
        if (isAtWork) { say("Le jeu se construit, puis se lance une fois sans se montrer, pour voir s'il démarre...", Ink.Blue); return; }
        let s = shipment ?? { say("Il ira dans le dossier export du projet, avec ses scènes, ses modèles, ses images et ses sons, mais sans son code.", Ink.Pale); return; };
        let e = s.export ?? { for (let l in reasons(s.problem)) { say(l, Ink.Bad); } return; };
        say("Le jeu est prêt, et il démarre : ${e.files} fichiers, ${megas(e.size)}${if (e.archive == "") "" else ", et une archive de ${megas(fileSize(e.archive) ?? 0)}"}.", Ink.Good);
        if (e.said != "") { say("En démarrant, il dit : ${e.said.replace("\n", " ; ")}", Ink.Yellow); }
        if (onWindows()) { say(UNSIGNED.replace("« ", "«\u{A0}").replace(" »", "\u{A0}»"), Ink.Pale); }
    }
}

// Un nom entre guillemets y reste quand la ligne se coupe.
private let UNSIGNED = "Ce programme n'est pas signé : chez un autre, Windows peut dire « Windows a protégé votre ordinateur ». Il faut alors cliquer sur « Informations complémentaires », puis sur « Exécuter quand même ».";

// Une phrase par faute du code, ou ce qui a été dit, tel quel.
private method(string[]) reasons(problem: string) {
    let all = faultsIn(problem).filter(f => !f.isAdvice).map(f => "${f.file}, ligne ${f.line} : ${f.text}");
    return if (all.length > 0) all else problem.trim().split("\n");
}

// « 6,6 Mo »
private method(string) megas(size: int) {
    let tenths = max(round(size / 100000.0), 1);
    return "${tenths / 10},${tenths % 10} Mo";
}

test "une faute du code se dit en une phrase" {
    check(reasons("╭─ Erreur ── a.gp:3:45\n│\n│  var x: int = oups;\n│               ^^^^\n│  Je ne connais pas le nom « oups ».\n╰─\n\n1 erreur\n") == ["a.gp, ligne 3 : Je ne connais pas le nom « oups »."]);
    check(reasons("le jeu tourne encore\n") == ["le jeu tourne encore"]);
}

test "une taille se lit en mégaoctets" { check(megas(6574425) == "6,6 Mo" && megas(12) == "0,1 Mo" && megas(20000000) == "20,0 Mo"); }
