// La fenêtre « Commandes du jeu » : ce qui déclenche « Sauter », « Tirer »... On clique sur +, puis on appuie sur la touche, le bouton de la souris ou celui de
// la manette. Tout est gardé à mesure dans commandes.blocks : voir platform/controls.gp.
import core;
import editor.editor;
import editor.look;
import editor.panels;
import platform.controls;

private let NAMES = 176.0;                  // la largeur des noms
private let LINE = 36.0;

class ControlsBox {
    private let path: string;
    private var all: string[][string] = [];
    private let usual: string[][string] = usualControls();
    private var wanted: string? = null;     // la commande qui attend une touche,
    private var since: double = 0;          // et depuis quand
    private var fresh: string = "";         // le nom d'une nouvelle commande

    constructor(folder: string) {
        path = folder + CONTROLS_FILE;
        all = readControls(path);
    }

    private method keep(ed: Editor) { try { saveControls(path, all); } catch (e: EngineError) { ed.note(e.message, true); } }

    // `isTaken` : ce que l'on vient d'enfoncer a servi, et ne fait rien d'autre pendant cette image.
    method draw(ed: Editor, a: Area) {
        let ui = ed.ui;
        var isTaken = false;
        if (let w = wanted) {
            if (let p = ui.input.pressed()) {
                isTaken = true;
                wanted = null;
                if (p != "Escape" && !all[w]!.contains(p)) { all[w]!.push(p); keep(ed); }
            }
        }
        let b = a.inner(20);
        ui.label(b.atTop(24), "Commandes du jeu", NORMAL, Ink.Text.color(), Face.Bold);
        ui.label(area(b.x, b.y + 24, b.width, 20), "Le code demande « Sauter », et le joueur choisit sa touche : input().wasPressed(\"Sauter\").", SMALL, Ink.Pale.color());
        // Celles du jeu d'abord : on y vient plus souvent qu'à celles que tous ont.
        let names = all.keys().filter(n => usual[n] == null) + all.keys().filter(n => usual[n] != null);
        ui.scroll("controls", area(b.x, b.y + 56, b.width, b.height - 56 - 84), names.length * LINE, (offset, v) => {
            for (let i, name in names) {
                let r = area(v.x, v.y + i * LINE - offset, v.width - 10, LINE - 4);
                if (r.bottom() < v.y || r.y > v.bottom()) { continue; }
                row(ed, r, name, isTaken);
            }
        });
        let low = area(b.x, b.bottom() - 74, b.width, 28);
        ui.field("new control", low.atLeft(260), fresh, "Nouvelle commande : Tirer, Ouvrir...", s => { fresh = s; });
        let now = ui.valueOf("new control", fresh).trim();
        let isFree = now != "" && all[now] == null;
        if (!isTaken && (ui.button(area(low.x + 270, low.y, 90, 28), "Ajouter", false, isFree) || isFree && ui.input.wasPressed(Key.Enter))) { all[now] = []; fresh = ""; wanted = now; since = clock(); keep(ed); }
        let end = area(b.x, b.bottom() - 30, b.width, 30);
        if (!isTaken && ui.button(end.atLeft(200), "Remettre comme au début", false, true)) { for (let name, keys in usual) { all[name] = keys.copy(); } keep(ed); }
        if (!isTaken && (ui.button(end.atRight(100), "Fermer", true, true) || wanted == null && ui.input.wasPressed(Key.Escape))) { ui.close(); }
    }

    private method row(ed: Editor, r: Area, name: string, isTaken: bool) {
        let ui = ed.ui;
        ui.box(r, Ink.Field.color(), 7);
        ui.label(r.afterLeft(12).atLeft(NAMES - 16), name, NORMAL, Ink.Text.color());
        var x = r.x + NAMES;
        for (let k in all[name]!) {
            let label = labelOf(k);
            let wide = ui.textWidth(label, NORMAL) + 34;
            let chip = area(x, r.y + 4, wide, r.height - 8);
            ui.box(chip, Ink.Raised.color(), 6);
            ui.label(chip.afterLeft(10), label, NORMAL, Ink.Text.color());
            let cross = area(chip.right() - 22, chip.y + 3, 18, 18);
            ui.put("drop ${name} ${k}", cross);
            if (ui.mark(cross, Sign.Close, 10, Ink.Pale.color()) && !isTaken) { all[name] = all[name]!.filter(o => o != k); keep(ed); return; }
            x += wide + 6;
        }
        if (wanted == name) {
            let isLit = (int((clock() - since) * 2) & 1) == 0;
            ui.label(area(x + 4, r.y, 260, r.height), "Appuie sur une touche ou un bouton...", NORMAL, (if (isLit) Ink.Blue else Ink.Steel).color());
        } else {
            let plus = area(x, r.y + 5, 22, 22);
            ui.put("bind ${name}", plus);
            ui.explain(plus, "Ajouter une touche, un bouton de la souris ou de la manette");
            if (ui.mark(plus, Sign.Plus, 13, Ink.Blue.color()) && !isTaken) { wanted = name; since = clock(); }
        }
        // Celles que tout jeu a servent à CharacterController et à VehicleController : elles se règlent, sans s'effacer.
        if (usual[name] != null) { return; }
        let bin = area(r.right() - 28, r.y + 5, 22, 22);
        ui.put("forget ${name}", bin);
        ui.explain(bin, "Retirer cette commande");
        if (ui.mark(bin, Sign.Close, 12, Ink.Bad.color()) && !isTaken) { all.remove(name); keep(ed); }
    }
}
