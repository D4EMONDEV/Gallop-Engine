// Gallop Engine : un moteur de jeu en 3D et son éditeur, entièrement en Gallop.
//
//     gallop run                          les derniers jeux, et de quoi en commencer un
//     gallop run -- ~/Jeux/labyrinthe     ouvre celui-ci dans l'éditeur
//     gallop run -- --new ~/Jeux/labyrinthe
import core;
import editor.panels;
import editor.project;
import platform.input;
import platform.screen;
import platform.system;
import runtime;

method(int) main(args: string[]) { return guarded(() => {
    if (args.length == 2 && args[0] == "--new") { createProject(args[1]); return launch(fullPath(args[1])!); }
    if (args.length == 1 && !args[0].startsWith("-")) {
        let folder = fullPath(args[0]) ?? throw EngineError { message: "le dossier « ${args[0]} » n'existe pas" };
        if (!isProject(folder)) { throw EngineError { message: "« ${folder} » n'est pas un jeu : son gallop.toml ne se sert pas du paquet engine" }; }
        return launch(folder);
    }
    if (args.length == 2 && args[0] == "--photo") { Welcome(true).photo(args[1]); return 0; }
    if (args.length > 0) { eprintln("gallop-engine [dossier du jeu] | --new dossier"); return 1; }
    writeSettings(readSettings());
    let folder = Welcome(false).run() ?? return 0;
    return launch(folder);
}); }

// La première fenêtre : les jeux que l'on a ouverts, et de quoi en commencer un.
private class Welcome {
    private let screen: Screen;
    private let ui: Ui;
    private var chosen: string? = null;
    private var name: string = "";
    private var place: string = homeFolder() + "/Jeux";
    private var other: string = "";
    private var problem: string = "";

    constructor(isHidden: bool) {
        let s = Screen("Gallop Engine", 860, 560, isHidden);
        screen = s;
        ui = Ui(s);
    }

    method(string?) run() {
        while (screen.isOpen && chosen == null) { screen.read(); frame(); }
        return chosen;
    }

    private method frame() {
        for (let f in screen.dropped) { choose(f); }
        ui.begin();
        let all = area(0, 0, ui.width, ui.height);
        ui.rect(all, Ink.Panel.color());
        ui.shoe(46, 48, 17);
        ui.text(82, 22, "Gallop Engine", 26, Ink.Text.color());
        ui.text(83, 56, "Un moteur de jeu entièrement en Gallop", SMALL, Ink.Pale.color());

        let inner = area(28, 100, ui.width - 56, ui.height - 128);
        let left = inner.share(0, 2, 28);
        ui.label(left.atTop(ROW), "Tes jeux", NORMAL, Ink.Pale.color());
        let recent = readSettings().projects.filter(p => folderExists(p));
        if (recent.length == 0) { ui.label(area(left.x, left.y + 34, left.width, ROW), "Aucun pour l'instant.", NORMAL, Ink.Faint.color()); }
        ui.scroll("recent", left.belowTop(32), recent.length * 54.0, (offset, b) => {
            for (let i, p in recent) {
                let a = area(b.x, b.y + i * 54 - offset, b.width - 10, 48);
                let isHot = ui.isOver(a) && !ui.isBusy();
                ui.box(a, (if (isHot) Ink.Hover else Ink.Raised).color(), 6);
                if (isHot) { ui.show(Pointer.Hand); }
                ui.label(area(a.x + 14, a.y + 5, a.width - 28, 20), nameOf(p), 14, Ink.Text.color());
                ui.label(area(a.x + 14, a.y + 25, a.width - 28, 18), p, SMALL, Ink.Faint.color());
                if (ui.wasClicked(a)) { choose(p); }
            }
        });

        let right = inner.share(1, 2, 28);
        var y = right.y;
        let line = (tall: double) => { let a = area(right.x, y, right.width, tall); y += tall + 8; return a; };
        ui.label(line(ROW), "Un nouveau jeu", NORMAL, Ink.Pale.color());
        ui.field("name", line(28), name, "Son nom", s => { name = s; });
        let title = ui.valueOf("name", name).trim();
        ui.field("place", line(28), place, "Le dossier où le ranger", s => { place = s; });
        let b = line(32);
        if (ui.button(b, "Créer", true, title != "")) {
            let folder = "${place}/${title}";
            try { createFolder(place); createProject(folder); chosen = fullPath(folder); } catch (e: EngineError) { problem = e.message; }
        }
        y += 24;
        ui.label(line(ROW), "Un jeu qui existe", NORMAL, Ink.Pale.color());
        ui.field("other", line(28), other, "Son dossier, ou dépose-le dans la fenêtre", s => { other = s; });
        let old = ui.valueOf("other", other);
        if (ui.button(line(32), "Ouvrir", false, old != "")) { choose(old); }
        y += 10;
        ui.within(area(right.x, y, right.width, 60), () => ui.text(right.x, y, problem, SMALL, Ink.Bad.color()));
        ui.end();
    }

    private method choose(folder: string) {
        let f = fullPath(folder) ?? { problem = "Ce dossier n'existe pas"; return; };
        if (isProject(f)) { chosen = f; } else { problem = "Ce dossier ne contient pas de jeu fait avec Gallop Engine"; }
    }

    // Une image de cette fenêtre, sans l'ouvrir : « gallop run -- --photo accueil.png ».
    method photo(path: string) { for (let i in 1..2) { screen.read(); frame(); } ui.front.photo(path); frame(); }
}

