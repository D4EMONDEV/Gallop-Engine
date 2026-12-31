// Le panneau « Fichiers » : ceux du projet, et ce que l'on peut en faire d'un clic.
import editor.editor;
import editor.look;
import editor.panels;
import editor.things;
import platform.input;

method(bool) isScene(f: string) { return f.startsWith("scenes/") && f.endsWith(".json"); }
method(bool) isImage(f: string) { let l = f.toLower(); return l.endsWith(".png") || l.endsWith(".jpg") || l.endsWith(".jpeg"); }
method(bool) isModel(f: string) { let l = f.toLower(); return l.endsWith(".glb") || l.endsWith(".gltf") || l.endsWith(".obj"); }

// « modeles/robot.glb » devient « robot ».
method(string) baseOf(f: string) {
    let from = (f.lastIndexOf("/") ?? -1) + 1;
    return f.substring(from, f.lastIndexOf(".") ?? f.length);
}

private let WIDE = 214.0;                   // la place d'un fichier
private let TALL = 32.0;

class Files {
    private var wanted: string = "";

    method draw(ed: Editor, a: Area) {
        let ui = ed.ui;
        let top = area(a.x + 8, a.y, a.width - 16, ROW);
        // Dans un panneau étroit, les deux boutons n'ont plus que leur signe.
        let isWide = top.width > 540;
        let now = ui.search("find file", top.atLeft(if (isWide) 230 else top.width - 62), wanted, "Chercher un fichier", s => { wanted = s; }).trim().toLower();
        let scene = if (isWide) area(top.right() - 288, top.y, 130, ROW) else area(top.right() - 58, top.y, 28, ROW);
        let code = if (isWide) area(top.right() - 152, top.y, 152, ROW) else top.atRight(28);
        if (if (isWide) ui.button(scene, Sign.Scene, "Nouvelle scène") else ui.tool(scene, Sign.Scene, "Nouvelle scène", false, true)) { ed.newScene(); }
        if (if (isWide) ui.button(code, Sign.Code, "Nouveau code") else ui.tool(code, Sign.Code, "Nouveau code", false, true)) { ed.askNewPart(); }
        let shown = ed.files.filter(f => (isScene(f) || isImage(f) || isModel(f) || f.endsWith(".gp") && f != "components.gp") && (now == "" || f.toLower().contains(now)));
        let columns = max(1, int((a.width - 16) / WIDE));
        ui.scroll("files", area(a.x + 8, a.y + 36, a.width - 12, a.height - 42), ceil(double(shown.length) / columns) * TALL, (offset, b) => {
            for (let i, f in shown) { file(ed, f, area(b.x + i % columns * WIDE, b.y + i / columns * TALL - offset, WIDE - 6, TALL - 5)); }
        });
    }

    private method file(ed: Editor, f: string, a: Area) {
        let ui = ed.ui;
        ui.put("file ${f}", a);
        let isHot = ui.isOver(a) && !ui.isBusy();
        ui.box(a, (if (f == ed.scenePath()) Ink.Chosen else if (isHot) Ink.Raised else Ink.Field).color(), 6);
        let look = if (isScene(f)) Look { sign: Sign.Scene, ink: Ink.Blue } else if (isImage(f)) Look { sign: Sign.Picture, ink: Ink.Violet }
            else if (isModel(f)) Look { sign: Sign.Model, ink: Ink.Red } else Look { sign: Sign.Code, ink: Ink.Good };
        ui.sign(look.sign, a.x + 8, a.y + 5, 17, look.ink.color());
        ui.label(a.afterLeft(34).beforeRight(8), f, NORMAL, Ink.Text.color());
        ui.explain(a, if (isScene(f)) "Un clic ouvre cette scène" else if (isImage(f)) "Un clic la colle sur la forme choisie" else if (isModel(f)) "Un clic l'ajoute à la scène" else "Un clic l'ouvre dans ton éditeur de texte");
        if (isHot) { ui.show(Pointer.Hand); }
        if (ui.wasClicked(a)) { ed.openFile(f); }
    }
}
