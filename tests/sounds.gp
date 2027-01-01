// Les sons et les commandes dans l'éditeur : les choisir, les régler, et les retrouver pendant le jeu.
import audio;
import core;
import native.sdl;
import platform.controls;
import tests.robot;

private method give(r: Robot, name: string) { createFolder(r.folder + "/sons"); copyFile("tests/sons/la.ogg", "${r.folder}/sons/${name}"); r.ed.look(); r.wait(1); }

test "poser un son dans la scène, le choisir et l'écouter" {
    robot(r => {
        r.tap("Objet");
        r.tap("menu Ajouter...");
        r.tap("menu Son");
        let e = r.named("Son");
        let kind = e.all()[0];
        check(kind is AudioSource && r.ed.isChosen(e));
        check(!r.sees("hear"));                         // il n'a pas encore de fichier
        // Sans aucun son dans le projet, l'éditeur dit quoi faire.
        r.tap("choose 0 file");
        check(r.journal().contains(".ogg"));
        give(r, "cloche.ogg");
        r.tap("choose 0 file");
        r.tap("menu sons/cloche.ogg");
        check(e.get<AudioSource>()!.file == "sons/cloche.ogg");
        r.tap("hear");
        check(r.ed.hearing.isPlaying("sons/cloche.ogg"));
        r.tap("hear");
        check(!r.ed.hearing.isPlaying("sons/cloche.ogg"));
    });
}

test "un fichier de son s'écoute d'un double clic, et se tire dans la scène" {
    robot(r => {
        give(r, "vent.ogg");
        r.ed.fileList.reveal("sons/vent.ogg");
        r.wait(1);
        r.doubleTap("file sons/vent.ogg");
        check(r.ed.hearing.isPlaying("sons/vent.ogg"));
        r.doubleTap("file sons/vent.ogg");
        check(!r.ed.hearing.isPlaying("sons/vent.ogg"));
        let a = r.at("file sons/vent.ogg");
        let b = r.ed.stage.place;
        r.drag(a.x + 40, a.y + 40, b.x + b.width / 2, b.y + b.height / 2);
        check(r.named("vent").get<AudioSource>()!.file == "sons/vent.ogg");
    });
}

test "régler les commandes du jeu" {
    robot(r => {
        let open = () => { r.tap("Projet"); r.tap("menu Commandes du jeu..."); };
        let saved = () => readControls("${r.folder}/${CONTROLS_FILE}");
        open();
        r.tap("bind Sauter");
        r.wait(3);
        r.step(i => i.setKey(SDLK_J, SDL_SCANCODE_J, true, false));
        r.step(i => i.setKey(SDLK_J, SDL_SCANCODE_J, false, false));
        check(saved()[JUMP] == ["Space", "Pad A", "J"]);
        r.tap("drop Sauter Space");
        check(saved()[JUMP] == ["Pad A", "J"]);
        // Une nouvelle commande attend aussitôt sa touche ; ici, un clic. Il ne sert qu'à cela.
        r.tap("new control");
        r.type("Tirer");
        r.key(13);
        check(saved()["Tirer"] == []);
        r.tap("drop Sauter J");
        check(saved()["Tirer"] == ["Mouse Left"] && saved()[JUMP] == ["Pad A", "J"]);
        // Échap renonce, sans fermer.
        r.tap("bind Tirer");
        r.step(i => i.setKey(27, SDL_SCANCODE_ESCAPE, true, false));
        r.step(i => i.setKey(27, SDL_SCANCODE_ESCAPE, false, false));
        check(saved()["Tirer"] == ["Mouse Left"] && r.ed.ui.hasPopup());
        r.tap("forget Tirer");
        check(saved()["Tirer"] == null && !r.sees("forget Sauter"));
        r.tap("Remettre comme au début");
        check(saved() == usualControls());
        r.tap("Fermer");
        check(!r.ed.ui.hasPopup());
    });
}

test "un jeu lit ses commandes, fait des choses plus tard, et dit quel son manque" {
    robot(r => {
        saveControls("${r.folder}/${CONTROLS_FILE}", ["Tirer": ["J", "Pad RT"]]);
        writeFile(r.folder + "/gun.gp", "import engine;\n\nclass Gun extends Component {\n    override method update(seconds: double) {\n"
            + "        if (input().wasPressed(\"Tirer\")) {\n            say(\"pan\");\n            playSound(\"sons/rien.ogg\");\n            after(0.1, () => say(\"écho\"));\n        }\n    }\n}\n");
        r.ed.look();
        r.wait(1);
        r.ed.build();
        check(r.until(() => !r.ed.isBuilding()));
        r.tap("object Cube");
        r.ed.addPart("Gun");
        r.ed.isMuted = false;                           // le fichier manque : rien ne s'entendra
        check(r.launch());
        check(!r.journal().contains("pan"));
        r.step(i => i.setStick(SDL_GAMEPAD_AXIS_RIGHT_TRIGGER, 1));
        r.step(i => i.setStick(SDL_GAMEPAD_AXIS_RIGHT_TRIGGER, 0));
        check(r.until(() => r.journal().contains("écho")));
        check(r.journal().indexOf("pan")! < r.journal().indexOf("écho")! && r.journal().contains("« sons/rien.ogg » n'existe pas"));
    });
}
