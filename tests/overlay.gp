// Les écrans d'un jeu, posés et réglés dans l'éditeur, puis joués.
import editor.overlay;
import maths.space;
import platform.input;
import scene;
import tests.robot;
import widgets;

private method add(r: Robot, name: string) {
    r.tap("Ajouter un objet");
    r.tap("menu Élément d'écran...");
    r.tap("menu ${name}");
    r.wait(2);
}
private method(double[]) spot(w: Widget) { let b = w.rect(); return [b.x, b.y, b.width, b.height]; }

// Une touche du jeu, qui se reconnaît à sa place.
private method press(r: Robot, key: int, place: int) { r.step(i => i.setKey(key, place, true, false)); r.follow(3); r.step(i => i.setKey(key, place, false, false)); r.follow(3); }
private method(T) chosen<T>(r: Robot) { return r.ed.chosen().last().get<T>()!; }

test "un bouton se pose, se déplace et s'agrandit à la souris" {
    robot(r => {
        add(r, "Bouton");
        let s = r.at("screen").width / 1280;
        check(r.names() == "Sol, Cube, Joueur, Bouton" && spot(chosen<Button>(r)) == [520, 332, 240, 56]);
        r.pull("widget Bouton", 100 * s, -50 * s);
        check(chosen<Button>(r).x == 100 && chosen<Button>(r).y == -50 && spot(chosen<Button>(r)) == [620, 282, 240, 56]);
        // Par le côté gauche : le droit ne bouge pas ; par un coin, les deux côtés suivent.
        r.pull("widget side -1 0", -60 * s, 0);
        check(spot(chosen<Button>(r)) == [560, 282, 300, 56]);
        r.pull("widget side 1 1", 40 * s, 30 * s);
        check(spot(chosen<Button>(r)) == [560, 282, 340, 86]);
        r.control('z');
        r.control('z');
        check(spot(chosen<Button>(r)) == [620, 282, 240, 56]);
        r.control('z');
        check(spot(chosen<Button>(r)) == [520, 332, 240, 56]);
        // Par pas : des dizaines.
        r.tap("object Cube");
        check(!r.sees("screen"));
        r.ed.isStepped = true;
        r.tap("object Bouton");
        r.pull("widget Bouton", 33 * s, 27 * s);
        check(chosen<Button>(r).x == 30 && chosen<Button>(r).y == 30);
        r.tap("0 anchor TopLeft");
        check(chosen<Button>(r).anchor == Anchor.TopLeft && spot(chosen<Button>(r)) == [20, 20, 240, 56]);
        r.tap("0 anchor BottomRight");
        check(spot(chosen<Button>(r)) == [1020, 644, 240, 56]);
        // Un clic à côté, dans l'écran du joueur, revient à la scène.
        let a = r.at("screen");
        r.click(a.x + 30, a.y + 200);
        check(r.ed.chosen().length == 0 && !r.sees("screen"));
    });
}

test "un menu range ce qu'on y ajoute, et ne se voit que si on le choisit" {
    robot(r => {
        add(r, "Menu de pause");
        check(r.names() == "Sol, Cube, Joueur, Menu de pause, Titre, Reprendre, Recommencer, Quitter" && r.ed.chosen() == [r.named("Menu de pause")]);
        // Un clic choisit ce qui est devant : le bouton, et non son menu.
        let screen = r.at("screen");
        r.click(screen.x + screen.width / 2, screen.y + screen.height / 2 - 36 * screen.width / 1280);
        check(r.ed.chosen() == [r.named("Reprendre")]);
        let b = r.ed.chosen().last();
        let from = spot(b.get<Button>()!);
        r.pull("widget ${b.name}", 50, 20);
        check(spot(b.get<Button>()!) == from && !r.sees("0 x") && r.sees("0 width"));
        add(r, "Bouton");
        check(r.named("Bouton").parent() == r.named("Menu de pause"));
        r.tap("object Bouton");
        r.key(127);
        add(r, "Texte");
        check(r.named("Texte").parent() == null);
        check(deskOf(r.ed.world)!.shown().length == 1);
        r.tap("object Quitter");
        r.wait(1);
        check(deskOf(r.ed.world)!.shown().length == 6);
        // Ce qui ne sert à rien ne se montre pas.
        check(!r.sees("0 scene"));
        r.tap("0 action");
        r.tap("menu Ouvre une scène");
        check(r.sees("0 scene"));
    });
}

test "le menu de pause marche dans le jeu, et la souris se libère pour cliquer" {
    robot(r => {
        add(r, "Menu de pause");
        r.tap("object Cube");
        check(r.launch() && r.ed.screen.isHolding());
        let p = r.ed.play!;
        check(!p.freesMouse && p.keepsEscape);
        press(r, 27, 41);
        check(r.ed.isRunning() && p.freesMouse && !r.ed.screen.isHolding());
        // « Reprendre » est le premier bouton.
        let a = r.ed.stage.place;
        let s = min(a.width / 1280, a.height / 720);
        let middle = (y: double) => a.y + a.height / 2 + y * s;
        r.go(a.x + a.width / 2, middle(-36));
        r.follow(3);
        check(p.pointer == Pointer.Hand);
        r.press(1, 1);
        r.follow(2);
        r.release(1);
        r.follow(3);
        check(!p.freesMouse && r.ed.screen.isHolding());
        // « Quitter » arrête le jeu, et l'éditeur revient à la scène.
        press(r, 27, 41);
        check(p.freesMouse);
        r.go(a.x + a.width / 2, middle(104));
        r.follow(3);
        r.press(1, 1);
        r.follow(2);
        r.release(1);
        check(r.until(() => !r.ed.isRunning()) && r.journal().contains("fermé"));
    });
}

test "un score ou un chronomètre se pose à côté du menu choisi, et se règle" {
    robot(r => {
        add(r, "Menu de pause");
        add(r, "Chronomètre");
        check(r.named("Chronomètre").parent() == null && chosen<Timer>(r).anchor == Anchor.Top);
        r.tap("plus 0 finished");
        r.wait(2);
        r.type("Menu, ouvrir");
        r.wait(2);
        r.key(13);
        r.wait(2);
        check(chosen<Timer>(r).finished.calls == ["${r.named("Menu de pause").id} Menu.open"]);
        // La couleur d'un élément peut laisser voir ce qui est derrière.
        r.tap("object Menu de pause");
        let clear = chosen<Menu>(r).color.alpha();
        r.tap("0 color");
        r.wait(1);
        check(clear == 215 && r.sees("alpha"));
    });
}

test "un écran d'accueil se joue sans caméra" {
    robot(r => {
        r.tap("object Joueur");
        r.key(127);
        add(r, "Écran d'accueil");
        check(r.launch() && r.ed.stage.isGame && r.ed.play!.freesMouse && !r.ed.screen.isHolding());
        press(r, 27, 41);
        check(r.ed.isRunning());
        press(r, 27, 41);
        r.key(F5);
        check(!r.ed.isRunning());
    });
}

test "l'élément qu'écrit un jeu se place et se règle comme les autres" {
    robot(r => {
        writeFile(r.folder + "/viseur.gp", """
            import engine;

            // Un viseur.
            class Crosshair extends Widget {
                var arms: double = 12;          // la longueur de ses branches
                override method paint(hud: Hud) { let b = rect(); hud.box(b.x, b.y, arms, 2, 0, Color.White); }
            }

            // Un bouton qui grandit.
            class BigButton extends Button { method grow() { width += 10; } }
            """);
        check(r.until(() => r.ed.guide.kinds["Crosshair"] != null) && r.help());
        add(r, "Groupe");
        r.ed.addPart("Crosshair");
        r.ed.addPart("BigButton");
        r.wait(2);
        let e = r.ed.chosen().last();
        check(e.all().length == 3 && r.ed.world.dataOf(e.all()[1])["arms"].toDouble() == 12);
        e.replace(0, null);
        r.wait(2);
        let s = r.at("screen").width / 1280;
        r.pull("widget side 1 1", -200 * s, -100 * s);
        r.pull("widget Groupe", 60 * s, 40 * s);
        let data = r.ed.world.dataOf(e.all()[0]);
        check(r.ed.world.kindOf(e.all()[0]) == "Crosshair" && data["width"].toDouble() == 1080 && data["arms"].toDouble() == 12);
        check(r.launch() && r.follow(5) && r.ed.play!.freesMouse && r.ed.faults.count() == 0);
    });
}
