// Ce qu'un jeu écrit par-dessus la 3D : un score, un message, une barre de vie.
//
//     import engine;
//
//     override method paint(hud: Hud) { hud.text(20, 20, "Pièces : 3", 24, Color.Gold); }
//
// Ce qui se pose dans l'éditeur, un bouton ou un menu, est dans widgets.gp.

// La plus petite place qu'un jeu puisse compter avoir. L'écran grandit, et ce que l'on y écrit grandit avec lui : tout garde la même part de l'image.
let HUD_WIDTH = 1280.0;
let HUD_HEIGHT = 720.0;

// Ce qu'un composant dessine par-dessus la 3D. (0, 0) est en haut à gauche ; `width` et `height` valent au moins 1280 et 720, quelle que soit la fenêtre.
class Hud {
    let width: double;
    let height: double;
    let scale: double = 1;                  // combien de vrais pixels pour un des siens,
    let fromX: double = 0;                  // et où est son coin dans la fenêtre, en vrais pixels
    let fromY: double = 0;
    let write: (double, double, string, double, Color, string) => void;
    let measure: (string, double, string) => double;
    let tall: (double, string) => double;
    let fill: (double, double, double, double, double, Color) => void;
    let edge: (double, double, double, double, double, double, Color) => void;
    let stroke: (double, double, double, double, double, Color) => void;
    let paste: (string, double, double, double, double, Color) => void;
    let sizeOf: (string) => double[]?;

    method text(x: double, y: double, text: string, size: double, color: Color) { write(x, y, text, size, color, ""); }
    // `font` : un fichier .ttf du jeu ; vide, la police habituelle.
    method text(x: double, y: double, text: string, size: double, color: Color, font: string) { write(x, y, text, size, color, font); }
    method centered(y: double, text: string, size: double, color: Color) { write((width - measure(text, size, "")) / 2, y, text, size, color, ""); }
    method(double) textWidth(text: string, size: double) { return measure(text, size, ""); }
    method(double) textWidth(text: string, size: double, font: string) { return measure(text, size, font); }
    method(double) lineHeight(size: double, font: string) { return tall(size, font); }

    method box(x: double, y: double, width: double, height: double, radius: double, color: Color) { fill(x, y, width, height, radius, color); }
    // Seulement son tour.
    method frame(x: double, y: double, width: double, height: double, radius: double, thickness: double, color: Color) { edge(x, y, width, height, radius, thickness, color); }

    // Un trait, d'un point à un autre.
    method line(x1: double, y1: double, x2: double, y2: double, thickness: double, color: Color) { stroke(x1, y1, x2, y2, thickness, color); }

    // Une image du jeu, à cette taille : hud.image("images/coeur.png", 20, 20, 32, 32).
    method image(file: string, x: double, y: double, width: double, height: double) { paste(file, x, y, width, height, Color.White); }
    method image(file: string, x: double, y: double, width: double, height: double, tint: Color) { paste(file, x, y, width, height, tint); }
    // Sa largeur et sa hauteur ; null si elle ne se lit pas.
    method(double[]?) imageSize(file: string) { return sizeOf(file); }
}
