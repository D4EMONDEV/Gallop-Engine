// Ce qui se pose à l'écran d'un jeu, tout prêt : un menu de pause, un écran d'options, un score... Chacun se règle ensuite comme on veut.
import editor.editor;
import editor.files;
import editor.look;
import editor.things;
import links;
import maths.space;
import scene;
import settings;
import widgets;
import widgets.options;

private let OPTIONS = "Écran d'options";

method(string[]) screens() {
    return ["Menu de pause", "Écran d'accueil", OPTIONS, "", "Texte", "Bouton", "Case à cocher", "Curseur", "Liste de choix", "Champ à écrire", "", "Compteur", "Chronomètre", "Barre", "Image", "", "Panneau", "Groupe"];
}

// Un menu se pose sur tout l'écran, à moins qu'on ne le demande ailleurs.
private method(T) put<T>(ed: Editor, name: string, to: Entity?, kind: string) {
    let e = ed.added(name, to, vec(1, 1, 1), [kind]);
    e.position = vec(0, 0, 0);
    return e.get<T>()!;
}
private method(Button) button(ed: Editor, menu: Entity, text: string, action: ButtonAction) {
    let b = put<Button>(ed, text, menu, "Button");
    b.text = text;
    b.action = action;
    b.width = 300;
    b.height = 56;
    return b;
}
private method title(ed: Editor, menu: Entity, text: string, size: double) {
    let t = put<Label>(ed, "Titre", menu, "Label");
    t.text = text;
    t.size = size;
}

method addWidget(ed: Editor, name: string, parent: Entity?) {
    // Un score se voit pendant le jeu : il n'entre pas de lui-même dans un menu.
    let isScore = name is "Compteur" or "Chronomètre" or "Barre";
    let near = holderNear(ed);
    let home = parent ?? (if (isScore && near?.get<Menu>() != null) null else near);
    let option = (o: OptionWidget, text: string) => { o.text = text; o.width = 400; o.height = 44; };
    match (name) {
        "Menu de pause", "Écran d'accueil" => {
            let isHome = name == "Écran d'accueil";
            let m = put<Menu>(ed, name, parent, "Menu");
            let menu = m.entity();
            m.layout = Layout.Column;
            m.gap = 14;
            title(ed, menu, if (isHome) ed.name else "Pause", if (isHome) 72 else 44);
            if (isHome) {
                m.isOpen = true;
                m.control = "";
                m.pausesGame = false;
                m.radius = 0;
                m.color = rgb(18, 22, 30);
                button(ed, menu, "Jouer", ButtonAction.LoadScene).scene = ed.files.find(f => isScene(f) && f != ed.doc.path) ?? "";
            } else {
                m.width = 400;
                m.height = 340;
                button(ed, menu, "Reprendre", ButtonAction.CloseMenu);
                button(ed, menu, "Recommencer", ButtonAction.Restart);
            }
            button(ed, menu, "Quitter", ButtonAction.Quit);
            ed.choose(menu, false);
        }
        OPTIONS => { addOptions(ed, parent, near); }
        "Texte" => { put<Label>(ed, "Texte", home, "Label"); }
        "Bouton" => { let b = put<Button>(ed, "Bouton", home, "Button"); b.width = 240; b.height = 56; }
        "Case à cocher" => { option(put<CheckBox>(ed, "Case", home, "CheckBox"), "Case"); }
        "Curseur" => { option(put<Slider>(ed, "Curseur", home, "Slider"), "Curseur"); }
        "Liste de choix" => { let d = put<Dropdown>(ed, "Liste", home, "Dropdown"); option(d, "Difficulté"); d.options.pushAll(["Facile", "Normal", "Difficile"]); d.value = 1; }
        "Champ à écrire" => { let f = put<TextField>(ed, "Champ", home, "TextField"); option(f, "Nom"); f.placeholder = "Ton nom"; }
        "Compteur" => { let c = put<Counter>(ed, "Score", home, "Counter"); c.prefix = "Score : "; if (home == null) { c.anchor = Anchor.TopLeft; c.x = 30; c.y = 24; } }
        "Chronomètre" => { let t = put<Timer>(ed, "Chronomètre", home, "Timer"); t.size = 44; if (home == null) { t.anchor = Anchor.Top; t.y = 20; } }
        "Barre" => { let b = put<ProgressBar>(ed, "Barre", home, "ProgressBar"); if (home == null) { b.anchor = Anchor.BottomLeft; b.x = 30; b.y = -30; } }
        "Image" => { put<Picture>(ed, "Image", home, "Picture").file = ed.files.find(f => isImage(f)) ?? ""; }
        "Panneau" => { let p = put<Panel>(ed, "Panneau", home, "Panel"); p.width = 480; p.height = 320; }
        else => { put<Widget>(ed, "Groupe", home, "Widget"); }
    }
}

// Ce qu'un joueur cherche dans des options : le son et l'image. Le menu choisi, ou le seul de la scène, gagne un bouton pour l'ouvrir.
private method addOptions(ed: Editor, parent: Entity?, near: Entity?) {
    let others = ed.world.group<Menu>().copy();
    let m = put<Menu>(ed, OPTIONS, parent, "Menu");
    let menu = m.entity();
    m.control = "";
    m.layout = Layout.Column;
    m.gap = 14;
    m.width = 640;
    m.height = 500;
    m.color = rgb(18, 22, 30);              // rien ne se lit au travers : il s'ouvre par-dessus un autre menu
    title(ed, menu, "Options", 44);
    let line = (o: OptionWidget, text: string) => { o.text = text; o.width = 560; o.height = 44; };
    let volume = put<Slider>(ed, "Volume", menu, "Slider");
    volume.setting = GameSetting.Volume;
    line(volume, "Volume");
    let full = put<CheckBox>(ed, "Plein écran", menu, "CheckBox");
    full.setting = GameSetting.Fullscreen;
    line(full, "Plein écran");
    for (let text, setting in ["Lissage des bords": GameSetting.Antialiasing, "Ombres": GameSetting.Shadows, "Images par seconde": GameSetting.MaxFps]) {
        let d = put<Dropdown>(ed, text, menu, "Dropdown");
        d.setting = setting;
        line(d, text);
    }
    button(ed, menu, "Retour", ButtonAction.CloseMenu);
    var host: Entity? = near;
    while (host != null && host!.get<Menu>() == null) { host = host!.parent(); }
    if (host == null && others.length == 1) { host = others[0].entity(); }
    if (let h = host) {
        // Avant le dernier, qui est souvent « Quitter ».
        let last = h.children().length - 1;
        let b = button(ed, h, "Options", ButtonAction.None);
        b.clicked.calls.push(Order { entity: menu.id, kind: "Menu", act: "open" }.text());
        ed.world.put(b.entity(), h, max(0, last));
        let p = h.get<Menu>()!;
        if (p.layout == Layout.Column && p.height > 0) { p.height += b.height + p.gap; }
        ed.note("Le bouton « Options » de « ${h.name} » l'ouvre", false);
    } else { ed.note("Pour l'ouvrir, branche le « clicked » d'un bouton sur « Menu, ouvrir »", false); }
    ed.choose(menu, false);
}

// Celui qui recevra un nouvel élément : le panneau choisi, ou celui qui porte ce que l'on a choisi.
private method(Entity?) holderNear(ed: Editor) {
    if (ed.chosen().length == 0) { return null; }
    let e = ed.chosen().last();
    let w = e.get<Widget>() ?? return null;
    if (w is Panel || lookOf(e).sign == Sign.Screen) { return e; }
    return if (let p = e.parent()) (if (p.get<Widget>() != null) p else null) else null;
}
