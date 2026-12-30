// Ce qu'un jeu écrit par-dessus la 3D : un score, un message, une barre de vie.
//
//     import engine.ui;
//
//     override method paint(hud: Hud) { hud.text(20, 20, "Pièces : 3", 24, Color.Gold); }

// Ce qu'un composant dessine par-dessus la 3D. (0, 0) est en haut à gauche.
class Hud {
    let width: double;
    let height: double;
    let write: (double, double, string, double, Color) => void;
    let measure: (string, double) => double;
    let fill: (double, double, double, double, double, Color) => void;

    method text(x: double, y: double, text: string, size: double, color: Color) { write(x, y, text, size, color); }
    method centered(y: double, text: string, size: double, color: Color) { write((width - measure(text, size)) / 2, y, text, size, color); }
    method box(x: double, y: double, width: double, height: double, radius: double, color: Color) { fill(x, y, width, height, radius, color); }
}
