// En haut de la fenêtre, les menus, de quoi jouer, et où l'on en est ; en bas, une ligne qui dit le reste.
import editor.docks;
import editor.editor;
import editor.files;
import editor.look;
import editor.panels;
import editor.search;
import platform.input;
import saves;

// Une ligne d'un menu, et ce qu'elle fait.
struct Command { menu: string; item: Item; act: () => void; }

private let MENUS = ["Scène", "Objet", "Projet", "Affichage", "Aide"];

// Ce que l'on ne devine pas : « touches | ce qu'elles font ». Une ligne seule est un titre.
private let KEYS = ["Se promener dans la scène", "Clic droit tenu|Regarder autour, et voler avec ZQSD ou les flèches", "E, A|Monter, descendre", "Molette|Avancer ; pendant le vol, changer de vitesse",
    "Clic du milieu|Glisser la vue", "F|Se rapprocher de l'objet choisi", "",
    "Les objets", "Ctrl + clic, Maj + clic|En choisir plusieurs", "Ctrl C, X, V|Copier, couper, coller, même dans une autre scène", "D, T, G|Déplacer, tourner, agrandir", "Ctrl tenu|Par pas, ou librement", "Alt, Maj|Sur un nombre que l'on tire : dix fois moins, dix fois plus", "",
    "Partout", "Ctrl K|Chercher un objet, un fichier, un réglage, une action", "Ctrl S, Ctrl W|Enregistrer, fermer l'onglet", "F5|Jouer, ou arrêter", "Échap|Rendre la souris"];
private let CODE_KEYS = ["Écrire du code", "Ctrl + espace|Ce qui peut s'écrire ici ; Entrée ou Tab le prend", "Ctrl + clic|Aller à la déclaration d'un nom", "F2|Renommer partout où ce nom sert", "F8|La faute suivante, et comment la corriger", "",
    "Ctrl F, Ctrl H|Chercher, remplacer", "F3, Maj F3|Le suivant, celui d'avant", "Ctrl G|Aller à une ligne", "",
    "Ctrl /|Mettre en commentaire, ou en sortir", "Ctrl D|Recopier la ligne", "Alt + haut, bas|Déplacer la ligne", "Tab, Maj Tab|Changer le retrait", "Ctrl X, C|Sans rien choisir : la ligne entière", "Ctrl + molette|Agrandir les lettres", "",
    "Avancer pas à pas", "F9|Mettre un point d'arrêt ici, ou l'enlever ; ou clic à gauche du numéro", "F5, Maj F5|Reprendre le jeu, l'arrêter", "F10|Ligne suivante", "F11, Maj F11|Entrer dans ce qu'elle appelle, en sortir"];

class Bar {
    private var open: int? = null;          // le menu ouvert
    private var times: double[] = [];       // les dernières images, pour les compter

    private let search: Search = Search { };

    method find(ed: Editor) { search.open(ed); }
    method pick(ed: Editor, hint: string, all: Found[]) { search.pick(ed, hint, all); }

    method draw(ed: Editor, a: Area) {
        let ui = ed.ui;
        ui.shoe(area(a.x + 12, a.y + 8, 28, 28));
        var x = a.x + 46;
        if (!ui.hasPopup()) { open = null; }
        for (let i, m in MENUS) {
            let b = area(x, a.y + 9, ui.textWidth(m, NORMAL) + 16, 26);
            ui.put(m, b);
            // Un menu ouvert suit la souris d'un nom à l'autre.
            let isNext = open != null && open != i && b.has(ui.x, ui.y);
            if (open == i || ui.isOver(b) && !ui.isBusy()) { ui.box(b, Ink.Raised.color(), 6); ui.show(Pointer.Hand); }
            ui.centered(b, m, NORMAL, Ink.Text.color());
            if (isNext) { ui.close(); }
            if (isNext || ui.wasClicked(b)) { show(ed, i, b); open = i; }
            x += b.width + 4;
        }
        // La fenêtre peut être étroite : de quoi jouer ne passe jamais sur les menus.
        let middle = max(x + 12, a.x + a.width / 2 - 118);
        play(ed, area(middle, a.y + 6, 236, 32));
        let left = state(ed, a);
        if (left - middle - 236 > 226) { search.field(ed, area(left - 212, a.y + 9, 204, 26)); }
    }

    // --- Les menus ---

    private method show(ed: Editor, menu: int, b: Area) {
        let all = this.menu(ed, menu);
        ed.ui.menu(b.x, b.bottom() + 4, 210, all.map(c => c.item), i => all[i].act());
    }

    method(int) count() { return MENUS.length; }

    // Ce que contient ce menu.
    method(Command[]) menu(ed: Editor, menu: int) {
        let all: Command[] = [];
        let add = (item: Item, act: () => void) => all.push(Command { menu: MENUS[menu], item: item, act: act });
        let line = () => add(Item { name: "" }, () => { });
        let isStill = !ed.isRunning();
        let some = ed.chosen().length > 0;
        match (menu) {
            0 => {
                add(Item { name: "Nouvelle scène...", sign: Sign.Plus, isActive: isStill }, () => ed.newScene());
                add(Item { name: "Enregistrer", sign: Sign.Scene, keys: "Ctrl S", isActive: ed.hasChanged() }, () => ed.save());
                add(Item { name: "Fermer l'onglet", keys: "Ctrl W", isActive: ed.codes.front != null || isStill && ed.docs.length > 1 }, () => ed.closeFront());
                line();
                let last = ed.undoName();
                let next = ed.redoName();
                add(Item { name: if (last == null) "Annuler" else "Annuler : ${last.toLower()}", sign: Sign.Undo, keys: "Ctrl Z", isActive: last != null }, () => ed.undoLast());
                add(Item { name: if (next == null) "Refaire" else "Refaire : ${next.toLower()}", sign: Sign.Redo, keys: "Ctrl Y", isActive: next != null }, () => ed.redoLast());
                let scenes = ed.files.filter(f => isScene(f));
                if (scenes.length > 0) { line(); }
                for (let f in scenes) { add(Item { name: baseOf(f), isOn: f == ed.scenePath() }, () => ed.openFile(f)); }
            }
            1 => {
                add(Item { name: "Ajouter...", sign: Sign.Plus }, () => ed.askObject(170, 44, null));
                line();
                add(Item { name: "Dupliquer", keys: "Ctrl D", isActive: some }, () => ed.duplicate());
                add(Item { name: "Couper", keys: "Ctrl X", isActive: some }, () => ed.cut());
                add(Item { name: "Copier", keys: "Ctrl C", isActive: some }, () => ed.copy());
                add(Item { name: "Coller", keys: "Ctrl V", isActive: ed.hasCopied() }, () => ed.paste());
                add(Item { name: "Renommer", keys: "F2", isActive: some }, () => ed.rename());
                add(Item { name: "Effacer", keys: "Suppr", isActive: some }, () => ed.delete());
                line();
                add(Item { name: "Se rapprocher", sign: Sign.Search, keys: "F", isActive: some }, () => ed.stage.focus(ed));
                add(Item { name: "Tout choisir", keys: "Ctrl A" }, () => ed.chooseAll());
            }
            2 => {
                add(Item { name: NEW_SCRIPT, sign: Sign.Code }, () => ed.askNewPart(false));
                line();
                add(Item { name: if (isStill) "Jouer" else "Arrêter", sign: if (isStill) Sign.Play else Sign.Stop, keys: "F5" }, () => { if (ed.isRunning()) { ed.stop(); } else { ed.launch(); } });
                add(Item { name: "Jouer depuis la première scène", isActive: isStill }, () => ed.launchFirst());
                add(Item { name: "Jouer pas à pas", sign: Sign.Next, isActive: isStill }, () => ed.launchSteps());
                add(Item { name: "Jouer sans le son", isOn: ed.isMuted }, () => { ed.isMuted = !ed.isMuted; });
                add(Item { name: "Réglages du projet...", sign: Sign.Scene }, () => ed.askOptions());
                add(Item { name: "Commandes du jeu...", sign: Sign.Pad }, () => ed.askControls());
                add(Item { name: "Exporter le jeu..." }, () => ed.askExport());
                add(Item { name: "Reconstruire", isActive: !ed.isBuilding() }, () => ed.build());
                line();
                add(Item { name: "Ouvrir le dossier", sign: Sign.Folder }, () => ed.openFolder());
                add(Item { name: "Voir les parties d'essai", isActive: ed.hasTrials() }, () => ed.reach(ed.folder + TRIALS));
                add(Item { name: "Effacer les parties d'essai", isActive: ed.hasTrials() && isStill }, () => ed.forgetTrials());
            }
            3 => {
                for (let p in PANELS) { add(Item { name: p.title(), isOn: ed.docks.isOpen(p) }, () => { if (ed.docks.isOpen(p)) { ed.docks.close(p); } else { ed.docks.show(p); } }); }
                line();
                add(Item { name: "Remettre les panneaux en place" }, () => ed.docks.reset());
                line();
                add(Item { name: "Photographier la fenêtre", sign: Sign.Picture, keys: "F12" }, () => ed.photo());
            }
            else => { add(Item { name: "Touches et souris", sign: Sign.Arrow }, () => help(ed.ui)); }
        }
        return all;
    }

    private static method help(ui: Ui) {
        let tallOf = (keys: string[]) => keys.map(k => if (k == "") 10.0 else 25.0).sum();
        let tall = max(tallOf(KEYS.copy()), tallOf(CODE_KEYS.copy())) + 78;
        let wide = min(1080, ui.width - 20);
        ui.open(area((ui.width - wide) / 2, max(4, (ui.height - tall) / 2), wide, tall), true, a => {
            for (let i, keys in [KEYS.copy(), CODE_KEYS.copy()]) {
                let b = a.inner(20).share(i, 2, 24);
                var y = a.y + 14;
                for (let k in keys) {
                    if (k == "") { y += 10; continue; }
                    let p = k.split("|");
                    if (p.length == 1) { ui.label(area(b.x, y, 300, 25), k, NORMAL, Ink.Text.color(), Face.Bold); }
                    else { ui.label(area(b.x, y, 150, 25), p[0], NORMAL, Ink.Blue.color()); ui.label(area(b.x + 156, y, b.width - 156, 25), p[1], NORMAL, Ink.Pale.color()); }
                    y += 25;
                }
            }
            if (ui.button(area(a.right() - 120, a.bottom() - 46, 100, 30), "Fermer", true, true) || ui.input.wasPressed(Key.Escape)) { ui.close(); }
        });
    }

    // --- Jouer ---

    private method play(ed: Editor, a: Area) {
        let ui = ed.ui;
        ui.box(a, Ink.Panel.color(), 16);
        let isOn = ed.isRunning();
        let isWaiting = ed.isWaitingToPlay();
        let place = (i: int) => area(a.x + 8 + i * 34, a.y + 3, 26, 26);
        // Un rond bleu dit ce que fait le jeu en ce moment.
        let button = (i: int, s: Sign, help: string, isNow: bool, isActive: bool) => {
            let b = place(i);
            ui.put(help, b);
            let isHot = isActive && ui.isOver(b) && !ui.isBusy();
            if (isNow || isHot) { ui.box(b, (if (isNow) Ink.Blue else Ink.Raised).color(), 13); }
            if (isHot) { ui.show(Pointer.Hand); }
            ui.sign(s, b, 16, (if (isNow) Ink.Dark else if (isActive) Ink.Text else Ink.Faint).color());
            ui.explain(b, help);
            return isActive && ui.wasClicked(b);
        };
        let tracker = ed.codes.tracker;
        let isHalted = isOn && tracker.isShown();
        if (isHalted) {
            if (button(0, Sign.Play, "Continuer (F5)", true, true)) { ed.resumeGame(); }
            if (button(1, Sign.Next, "Ligne suivante (F10)", false, true)) { tracker.over(); }
        } else {
            if (button(0, Sign.Play, if (ed.isPaused) "Reprendre" else "Jouer (F5)", isOn && !ed.isPaused, !isOn || ed.isPaused)) { if (isOn) { ed.isPaused = false; } else { ed.launch(); } }
            if (button(1, Sign.Pause, "Pause", isOn && ed.isPaused, isOn)) { ed.isPaused = !ed.isPaused; }
        }
        if (button(2, Sign.Stop, if (isHalted) "Arrêter (Maj F5)" else "Arrêter (F5)", false, isOn || isWaiting)) { ed.stop(); }
        ui.rect(area(a.x + 112, a.y + 7, 1, 18), Ink.Line.color());
        let name = area(a.x + 116, a.y + 3, a.width - 122, 26);
        let scenes = ed.files.filter(f => isScene(f));
        let hasChoice = !isOn && !isWaiting && scenes.length > 1;
        if (hasChoice && ui.isOver(name) && !ui.isBusy()) { ui.box(name, Ink.Raised.color(), 13); ui.show(Pointer.Hand); }
        ui.label(name.afterLeft(8).beforeRight(if (hasChoice) 22 else 6), if (isWaiting) "Se prépare..." else if (!isOn) baseOf(ed.sceneToPlay()) else if (ed.isPaused || isHalted) "En pause" else "En jeu",
            NORMAL, (if (isOn) Ink.Blue else Ink.Text).color());
        if (!hasChoice) { return; }
        ui.sign(Sign.Down, name.right() - 20, name.y + 6, 14, Ink.Faint.color());
        if (ui.wasClicked(name)) { ui.menu(name.x, name.bottom() + 6, name.width, scenes.map(f => baseOf(f)), scenes.indexOf(ed.sceneToPlay()) ?? -1, i => ed.openFile(scenes[i])); }
    }

    // À droite : tout va bien, ou non. Un clic montre les erreurs, ou le journal. Rend où cela commence.
    private method(double) state(ed: Editor, a: Area) {
        let ui = ed.ui;
        let isBuilding = ed.isBuilding();
        let count = ed.faults.count();
        let text = if (isBuilding) "Se construit..." else if (count == 0) "Prêt" else if (count == 1) "1 erreur" else "${count} erreurs";
        let ink = if (isBuilding) Ink.Pale else if (count == 0) Ink.Good else Ink.Bad;
        let b = area(a.right() - ui.textWidth(text, NORMAL) - 48, a.y + 9, ui.textWidth(text, NORMAL) + 40, 26);
        ui.put("state", b);
        if (ui.isOver(b) && !ui.isBusy()) { ui.box(b, Ink.Panel.color(), 6); ui.show(Pointer.Hand); }
        ui.sign(if (isBuilding) Sign.Dots else if (count == 0) Sign.Fine else Sign.Wrong, b.x + 8, b.y + 5, 16, ink.color());
        ui.label(b.afterLeft(30), text, NORMAL, ink.color());
        if (ui.wasClicked(b)) { ed.docks.show(if (count > 0) Pane.Faults else Pane.Journal); }
        return b.x;
    }

    // --- En bas ---

    method low(ed: Editor, a: Area) {
        let ui = ed.ui;
        times.push(clock());
        while (times.length > 0 && times.last() - times[0] > 1) { times.removeAt(0); }
        let count = ed.world.all().length;
        let some = ed.chosen().length;
        let speed = if (let p = ed.play) "une image du jeu : ${tenth(p.played + p.drawn)} ms    " else "";
        let where = if (let p = ed.codes.front) "ligne ${p.text.caret.line + 1}, colonne ${p.text.caret.column + 1}    " else "";
        let right = "${where}${speed}${times.length} images/s";
        let wide = ui.textWidth(right, SMALL);
        ui.label(area(a.right() - wide - 14, a.y, wide + 2, a.height), right, SMALL, Ink.Faint.color());
        var x = a.x + 14;
        let say = (text: string, ink: Ink) => { ui.label(area(x, a.y, max(0, a.right() - wide - 40 - x), a.height), text, SMALL, ink.color()); x += ui.textWidth(text, SMALL) + 22; };
        say(ed.name, Ink.Pale);
        say("${count} ${if (count > 1) "objets" else "objet"}${if (some == 0) "" else if (some == 1) ", 1 choisi" else ", ${some} choisis"}", Ink.Faint);
        if (let c = ed.codes.tracker.current()) { say("Le jeu est arrêté : ${c.path}, ligne ${c.line + 1}", Ink.Blue); }
        else if (ed.isRunning()) { say("Le jeu tourne : ce que tu règles maintenant ne sera pas gardé", Ink.Blue); }
    }
}

// « 3.14159 » devient « 3,1 ».
private method(string) tenth(x: double) { return "${round(x * 10) / 10.0}".replace(".", ","); }
