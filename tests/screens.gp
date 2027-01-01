// L'écran d'options que l'éditeur pose tout prêt, puis dont on se sert en jouant.
import core;
import platform.input;
import scene;
import settings;
import tests.robot;
import widgets;
import widgets.options;

private method add(r: Robot, name: string) {
    r.tap("Ajouter un objet");
    r.tap("menu Élément d'écran...");
    r.tap("menu ${name}");
    r.wait(2);
}
private method press(r: Robot, key: int, place: int) { r.step(i => i.setKey(key, place, true, false)); r.follow(3); r.step(i => i.setKey(key, place, false, false)); r.follow(3); }
private method(T) chosen<T>(r: Robot) { return r.ed.chosen().last().get<T>()!; }

// Un clic dans le jeu, à cet endroit de l'écran du joueur, compté depuis son milieu.
private method clickAt(r: Robot, x: double, y: double) {
    let a = r.ed.stage.place;
    let s = min(a.width / 1280, a.height / 720);
    r.go(a.x + a.width / 2 + x * s, a.y + a.height / 2 + y * s);
    r.follow(3);
    r.press(1, 1);
    r.follow(3);
    r.release(1);
    r.follow(3);
}
// Où est cet élément, dans ces mesures.
private method(double[]) middleOf(r: Robot, name: string, part: double) { let b = r.named(name).get<Widget>()!.rect(); return [b.x + b.width * part - 640, b.y + b.height / 2 - 360]; }

test "un écran d'options se pose avec son bouton, règle le jeu, et le joueur le retrouve" {
    robot(r => {
        add(r, "Menu de pause");
        add(r, "Écran d'options");
        let menu = r.named("Écran d'options");
        check(r.ed.chosen() == [menu] && menu.parent() == null && menu.get<Menu>()!.control == "");
        let pause = r.named("Menu de pause");
        check(pause.children().map(e => e.name) == ["Titre", "Reprendre", "Recommencer", "Options", "Quitter"] && pause.get<Menu>()!.height == 410);
        check(r.named("Options").get<Button>()!.clicked.calls == ["${menu.id} Menu.open"]);
        r.wait(1);
        let box = middleOf(r, "Plein écran", 0.5);
        let list = middleOf(r, "Ombres", 0.7);
        let volume = middleOf(r, "Volume", 0.46);
        r.tap("object Options");
        r.wait(2);
        let open = middleOf(r, "Options", 0.5);
        r.tap("object Cube");
        let said = r.journal();
        check(r.launch());
        press(r, 27, 41);
        clickAt(r, open[0], open[1]);
        clickAt(r, volume[0], volume[1]);               // tout à gauche du curseur
        clickAt(r, box[0], box[1]);
        clickAt(r, list[0], list[1]);
        clickAt(r, list[0], list[1] + 48);              // « Aucune », la première ligne
        check(r.ed.play!.freesMouse && r.journal() == said);
        r.ed.stop();
        let kept = readFile(r.folder + "/.engine/saves/settings/settings.blocks")!;
        check(kept.contains("volume = 0") && kept.contains("isFullscreen = true") && kept.contains("shadows = None") && kept.contains("antialiasing = null"));
        // Les réglages du projet disent que ceux-là passent avant.
        check(r.launch());
        press(r, 27, 41);
        r.ed.choose(r.named("Plein écran"), false);
        r.follow(4);
        check(r.ed.chosen()[0].get<CheckBox>()!.isChecked);
    });
}

test "une liste de choix se remplit ligne par ligne, et ne règle que ce qu'elle sait régler" {
    robot(r => {
        add(r, "Liste de choix");
        check(chosen<Dropdown>(r).options == ["Facile", "Normal", "Difficile"]);
        r.tap("plus 0 options");
        r.wait(3);
        r.control('a');
        r.type("Impossible");
        r.key(13);
        check(chosen<Dropdown>(r).options == ["Facile", "Normal", "Difficile", "Impossible"]);
        r.tap("none 0 options 0");
        r.wait(1);
        check(chosen<Dropdown>(r).options == ["Normal", "Difficile", "Impossible"]);
        check(r.sees("0 keepAs"));
        r.tap("0 setting");
        r.wait(1);
        check(r.sees("menu Les ombres") && !r.sees("menu Le volume"));
        r.tap("menu Les ombres");
        r.wait(1);
        check(chosen<Dropdown>(r).setting == GameSetting.Shadows && !r.sees("0 keepAs"));
    });
}

test "on écrit dans un champ du jeu, depuis l'éditeur, et on y colle" {
    robot(r => {
        add(r, "Champ à écrire");
        let at = middleOf(r, "Champ", 0.8);
        r.tap("object Cube");
        check(r.launch());
        clickAt(r, at[0], at[1]);
        check(r.ed.play!.isTyping && r.ed.play!.pointer == Pointer.Text);
        r.type("Zoé");
        r.follow(3);
        press(r, 27, 41);                               // Échap y renonce, et le jeu continue
        check(r.ed.isRunning() && !r.ed.play!.isTyping);
        clickAt(r, at[0], at[1]);
        let old = r.ed.screen.copied();
        r.ed.screen.copy("Ana");
        r.step(i => i.setKey(0x400000E0, 224, true, false));
        press(r, int('v'), 25);
        r.step(i => i.setKey(0x400000E0, 224, false, false));
        r.type("ïs");
        r.follow(3);
        r.ed.screen.copy(old);
        r.ed.choose(r.named("Champ"), false);
        r.follow(4);
        check(chosen<TextField>(r).value == "Anaïs" && r.journal() == "");
    });
}
