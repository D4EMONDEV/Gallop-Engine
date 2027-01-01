// Ce que l'on a copié. Celui-ci ne sort pas du programme ; celui d'une fenêtre est celui de l'ordinateur : voir platform/screen.gp.
class Clipboard {
    var text: string = "";
    var hasNew: bool = false;               // on vient d'y mettre quelque chose

    method(string) read() { return text; }
    method write(text: string) { this.text = text; hasNew = true; }
}
