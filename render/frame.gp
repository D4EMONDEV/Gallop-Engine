// Tout ce qu'une image doit montrer : d'où l'on regarde, le ciel, les lampes et les objets. Rien ici ne sait comment une carte graphique le dessine : c'est
// l'affaire de render/vulkan.
//
//     let f = Frame { camera: camera, hasSky: true };
//     f.lights.push(Light { place: vec(0, 2, 0), power: 3, color: Color.Gold });
//     f.add(cube, pose, Color.Orange).glass(0);
import animation.skeleton;
import asset.model;
import core;
import maths.space;

class Frame {
    var camera: Viewpoint = Viewpoint { };
    var time: double = 0;                   // en secondes : ce que « time » donne aux shaders
    var background: Color = Color.Black;    // derrière tout le reste
    var hasSky: bool = false;               // ou un vrai ciel, dont la couleur suit la hauteur du soleil
    var panorama: Image? = null;            // ou une image deux fois plus large que haute, qui fait le tour
    var sun: Vec3 = vec(0, 1, 0);           // vers où il est
    var hasShadows: bool = true;
    var ambient: double = 0.35;             // la part de lumière qui reste à l'ombre, de 0 à 1
    var fog: double = 0;                    // 0.02 en met un peu, 0.2 cache tout à vingt pas
    var halo: double = 0;                   // de combien déborde ce qui est plus clair que le blanc
    var shadowSide: int = 2048;             // la finesse des ombres : en pixels, le côté de ce que voit le soleil
    var isSmoothed: bool = false;           // les bords de l'image finie sont adoucis, par FXAA
    var exposure: double = 1;               // 5 éclaire ce qui est sombre, et le blanc reste blanc ; 0.5 assombrit tout
    let lights: FrameLight[] = [];
    let items: Item[] = [];
    let clouds: Cloud[] = [];
    var spare: Item[] = [];                 // ceux d'une image d'avant, qui peuvent resservir

    method(Item) add(model: ModelData, pose: Pose, color: Color) {
        let i = if (spare.length > 0) spare.pop() else Item { model: model, pose: pose, color: color };
        i.become(model, pose, color);
        items.push(i);
        return i;
    }
}

// Une lampe. À un mètre d'elle, elle éclaire de `power` ; deux fois plus loin, quatre fois moins.
struct FrameLight {
    place: Vec3;
    power: double;
    color: Color;
    reach: double = 0;                      // jusqu'où elle éclaire, en mètres ; 0 : aussi loin que cela se voit
    way: Vec3 = Vec3 { x: 0, y: -1, z: 0 };         // pour un projecteur, vers où il éclaire,
    beam: double = 0;                       // et de combien il s'ouvre, en degrés ; 0 : elle éclaire tout autour
    hasShadows: bool = true;                // seules les plus proches en font : il y a 64 images pour elles, dont 6 par lampe et 1 par projecteur

    method(double) end() { return if (reach > 0) reach else sqrt(max(power, 0) * 225); }
    method(double) opening() { return if (beam <= 0) 0 else max(1, min(beam, 160)); }
}

// Un modèle quelque part, et ce qui l'habille.
class Item {
    var model: ModelData;
    var pose: Pose;
    var color: Color;                       // elle teinte celles du modèle
    var picture: Image? = null;             // collée dessus,
    var tiles: double = 1;                  // et répétée autant de fois de chaque côté
    var isLit: bool = true;                 // sinon il garde sa couleur partout, sans lumière ni ombre,
    var light: double = 1;                  // et brille avec cette force
    var hasShadow: bool = true;             // il fait de l'ombre, s'il ne brille pas
    var metallic: double = 0;               // de 0 à 1
    var rough: double = -1;                 // de 0, un miroir, à 1, tout mat ; -1 pour une matière ordinaire
    var glassy: double = -1;                // en verre : à quel point il est dépoli ; -1 s'il ne l'est pas
    var paint: Shader? = null;              // ce qui calcule sa couleur
    let plays: Play[] = [];                 // les mouvements d'un personnage, et leur part à chacun
    var reach: double = 0;                  // le rayon d'une boule qui le contient : le dessin le calcule

    // Repart de rien, pour montrer autre chose.
    method become(model: ModelData, pose: Pose, color: Color) {
        this.model = model;
        this.pose = pose;
        this.color = color;
        picture = null;
        tiles = 1;
        isLit = true;
        light = 1;
        hasShadow = true;
        metallic = 0;
        rough = -1;
        glassy = -1;
        paint = null;
        if (plays.length > 0) { plays.clear(); }
    }

    method metal(rough: double) { metallic = 1; this.rough = part(rough); }
    method polish(rough: double) { metallic = 0; this.rough = part(rough); }
    method glass(rough: double) { glassy = part(rough); }
    method glow(power: double) { isLit = false; light = max(0, power); }

    // Fait ce mouvement du modèle. `time` dit où il en est, en secondes ; il recommence quand il est fini.
    method play(name: string, time: double) {
        let k = model.skeleton ?? throw EngineError { message: "ce modèle n'a aucun mouvement" };
        plays.push(Play { what: k.named(name), time: time, share: 1, isOnce: false });
    }
}

// À quoi ressemble une particule : un rond flou, une bouffée de fumée, une étincelle qui s'étire, ou un petit papier qui tourne sur lui-même.
enum Speck { Soft, Smoke, Spark, Square }

// Des milliers de petites choses qui naissent, volent et disparaissent : du feu, de la fumée, des étincelles. La carte graphique calcule elle-même où est chacune,
// d'après sa naissance : elle n'en demande rien d'autre, et le programme n'a jamais à les déplacer.
class Cloud {
    var births: float[] = [];               // pour chacune, 8 nombres : où elle est née, quand, sa vitesse, et combien de temps elle vit
    var gone: int = 0;                      // combien des premières ne sont plus là
    var now: double = 0;                    // l'heure qu'il est pour lui, en secondes
    var pose: Pose? = null;                 // si ses particules suivent un objet : où il est
    var pull: Vec3 = Vec3 { };              // ce qui les tire : la pesanteur
    var drag: double = 0;                   // ce que l'air les freine
    var form: Speck = Speck.Soft;
    var picture: Image? = null;             // à la place de cette forme
    var start: Color = Color.White;         // leur couleur en naissant, puis en disparaissant
    var end: Color = Color.White;
    var size: double = 0.2;                 // de même, leur taille, en mètres
    var endSize: double = 0.2;
    var emission: double = 1;               // la force de leur lumière ; 0 : la scène les éclaire
    var turbulence: double = 0;             // de combien elles s'écartent en tourbillons, en mètres
    var spin: double = 0;                   // en degrés par seconde
    var randomness: double = 0;             // de combien elles diffèrent, de 0 à 1

    method(int) count() { return births.length / BIRTH - gone; }
}
let BIRTH = 8;

private method(double) part(x: double) { return max(0, min(x, 1)); }

// Un petit programme de la carte graphique, qui calcule la couleur de chaque point d'une forme : un fichier .frag de shaders/, préparé par prepare.sh.
class Shader {
    let code: int[];
    var values: double[] = [];              // jusqu'à 16 nombres, qu'il lit dans « values »
}
