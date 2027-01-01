// L'aspect de l'éditeur : ses couleurs, ses polices, et ses signes.

// L'acier du fer à cheval, et un seul bleu, pour ce qui est choisi ou en marche. Les autres couleurs disent de quelle sorte est une chose.
enum Ink {
    Deep, Panel, Raised, Hover, Card, Field, Line, Text, Pale, Faint, Dark, Steel,
    Blue, Chosen, Good, Bad, Red, Green, Yellow, Violet, Sky, Hot

    method(Color) color() {
        return match (this) {
            Deep => rgb(18, 21, 26);        // derrière les panneaux
            Panel => rgb(32, 37, 45); Raised => rgb(47, 54, 65); Hover => rgb(60, 69, 82);
            Card => rgb(26, 30, 37, 225);   // posé sur la scène
            Field => rgb(21, 25, 31); Line => rgb(62, 70, 83);
            Text => rgb(228, 232, 238); Pale => rgb(160, 170, 184); Faint => rgb(110, 120, 135);
            Dark => rgb(12, 18, 28);        // écrit sur du bleu
            Steel => rgb(176, 190, 208);
            Blue => rgb(92, 160, 255); Chosen => rgb(38, 58, 90);
            Good => rgb(122, 208, 150); Bad => rgb(244, 112, 108);
            Red => rgb(240, 104, 100); Green => rgb(130, 214, 96); Yellow => rgb(246, 200, 92); Violet => rgb(184, 146, 244); Sky => rgb(120, 200, 232); Hot => rgb(250, 150, 84);
        };
    }
}

let SMALL = 11.5;                           // les tailles du texte
let NORMAL = 13.0;
let ROW = 26.0;                             // la hauteur d'une ligne

// Emportées dans le programme. Elles sont libres, sous la licence SIL OFL, que leur dossier contient.
enum Face {
    Plain, Bold, Code

    method(string) file() {
        return match (this) { Plain => inside("fonts/Inter-Regular.ttf"); Bold => inside("fonts/Inter-Bold.ttf"); Code => inside("fonts/JetBrainsMono-Regular.ttf"); };
    }
}

// Les signes, en traits sur une grille de 24 : M va, L trace, Z referme, O fait un rond (son milieu, son rayon).
enum Sign {
    Cube, Sun, Sky, Lamp, Spot, Camera, Player, Folder, File, Scene, Eye, Search, Plus, Close, Arrow, Move, Turn, Size, Globe, Magnet, Grid, Play, Pause, Stop,
    Code, Picture, Check, Down, Right, Fine, Warning, Wrong, Dots, Shape, Solid, Broom, Axes, Sound, Model, Undo, Redo, Empty,
    Ball, Tube, Cone, Plane, Template, List, Up, Letters, Next, Into, Out, Fall, Zone, Pad, Wheel, Steer, Tap, Clock, Gauge, Hash, Board, Screen, Flame,
    Tick, Slide, Choice, Field

    method(string) path() {
        return match (this) {
            Cube => "M12 3 L20 7.5 L20 16.5 L12 21 L4 16.5 L4 7.5 Z M4 7.5 L12 12 L20 7.5 M12 12 L12 21";
            Sun => "O12 12 4 M12 2 L12 4.5 M12 19.5 L12 22 M2 12 L4.5 12 M19.5 12 L22 12 M5 5 L6.7 6.7 M17.3 17.3 L19 19 M5 19 L6.7 17.3 M17.3 6.7 L19 5";
            Sky => "O9 9 3 M9 3.5 L9 4.5 M3.5 9 L4.5 9 M5 5 L5.8 5.8 M13 5 L12.3 5.8 M8 19 L17 19 L19 18 L20 16 L19 14 L17 13.2 L15.5 11.5 L13 11 L11 12 L10 14 L8 14.4 L6.6 16 L6.8 18 Z";
            Lamp => "M9 18 L15 18 M10 21 L14 21 M8.6 15 L7 12.6 L6.4 10 L7.2 7 L9.3 4.8 L12 4 L14.7 4.8 L16.8 7 L17.6 10 L17 12.6 L15.4 15 Z";
            Spot => "M9 3 L15 3 L16.5 9 L7.5 9 Z M7 12 L4 20 M12 12 L12 21 M17 12 L20 20";
            Wheel => "O12 12 8.5 O12 12 3.2 M12 3.5 L12 8.8 M12 15.2 L12 20.5 M3.5 12 L8.8 12 M15.2 12 L20.5 12";
            Steer => "O12 12 8.5 O12 12 2.2 M12 14.2 L12 20.5 M3.9 10 L10 11.3 M20.1 10 L14 11.3";
            Camera => "M3 7 L15 7 L15 17 L3 17 Z M15 11 L21 7.5 L21 16.5 L15 13";
            Player => "O12 5 2.4 M12 8 L12 14 M6.5 10 L17.5 10 M12 14 L8.5 21 M12 14 L15.5 21";
            Folder => "M3 6 L9.5 6 L11.5 8.5 L21 8.5 L21 19 L3 19 Z";
            File => "M6 3 L14 3 L19 8 L19 21 L6 21 Z M14 3 L14 8 L19 8";
            Scene => "M4 9 L20 9 L20 20 L4 20 Z M4 9 L3.4 5.6 L19 3 L19.6 6.2 L4 9 M8.5 4.8 L10.5 7.6 M13.5 4 L15.5 6.8";
            Eye => "M2.5 12 L5.5 8.2 L9 6.3 L12 5.8 L15 6.3 L18.5 8.2 L21.5 12 L18.5 15.8 L15 17.7 L12 18.2 L9 17.7 L5.5 15.8 Z O12 12 2.8";
            Search => "O10.5 10.5 6 M15 15 L20.5 20.5";
            Plus => "M12 5 L12 19 M5 12 L19 12";
            Close => "M6.5 6.5 L17.5 17.5 M17.5 6.5 L6.5 17.5";
            Arrow => "M6 3.5 L19 12.5 L12.8 13.6 L9.6 19.6 Z";
            Move => "M12 3 L12 21 M3 12 L21 12 M9 6 L12 3 L15 6 M9 18 L12 21 L15 18 M6 9 L3 12 L6 15 M18 9 L21 12 L18 15";
            Turn => "M19.5 9 L17 5.8 L13.4 4.2 L9.6 4.4 L6.4 6.4 L4.4 9.8 L4.3 13.4 L6 16.9 L9 19.2 L12.7 19.8 L16.3 18.6 L18.8 16 M20.5 4.5 L19.6 9.2 L15 8.4";
            Size => "M4 20 L20 4 M13 4 L20 4 L20 11 M4 13 L4 20 L11 20";
            Globe => "O12 12 8.5 M3.5 12 L20.5 12 M12 3.5 L9 7 L8 12 L9 17 L12 20.5 L15 17 L16 12 L15 7 Z";
            Magnet => "M5 4 L9 4 L9 12.5 L10 14.6 L12 15.4 L14 14.6 L15 12.5 L15 4 L19 4 L19 13 L17.2 17.6 L12 20 L6.8 17.6 L5 13 Z M5 8 L9 8 M15 8 L19 8";
            Grid => "M4 4 L20 4 L20 20 L4 20 Z M4 9.3 L20 9.3 M4 14.6 L20 14.6 M9.3 4 L9.3 20 M14.6 4 L14.6 20";
            Play => "M7 4.5 L19 12 L7 19.5 Z";
            Pause => "M8 5 L8 19 M16 5 L16 19";
            Stop => "M6 6 L18 6 L18 18 L6 18 Z";
            Code => "M8.5 7 L3.5 12 L8.5 17 M15.5 7 L20.5 12 L15.5 17";
            Picture => "M4 5 L20 5 L20 19 L4 19 Z M4 16 L9 11 L13 15 L15 13 L20 17 O15.5 9 1.4";
            Check => "M5 12.5 L10 17.5 L19.5 7";
            Down => "M7 10 L12 15 L17 10";
            Right => "M10 7 L15 12 L10 17";
            Fine => "O12 12 8.5 M8 12.4 L11 15.2 L16.2 9.2";
            Warning => "M12 4 L21 19.5 L3 19.5 Z M12 10 L12 14.5 M12 16.8 L12 17.2";
            Wrong => "O12 12 8.5 M9 9 L15 15 M15 9 L9 15";
            Dots => "M12 5.5 L12 6 M12 11.7 L12 12.3 M12 18 L12 18.5";
            Shape => "M3.5 14 L12 9 L20.5 14 L12 19 Z M7 9.5 L12 4 L17 9.5";
            Solid => "M12 3 L20 6 L19 14 L16 18.4 L12 21 L8 18.4 L5 14 L4 6 Z";
            Broom => "M12 3 L12 10 M7 10 L17 10 L18.5 20 L5.5 20 Z M9.5 20 L9.5 16 M14 20 L14 16";
            Axes => "M7 4 L7 17 L20 17 M7 17 L3 21 M5 6 L7 4 L9 6 M18 15 L20 17 L18 19";
            Sound => "M4 9.5 L8 9.5 L13 5 L13 19 L8 14.5 L4 14.5 Z M16 9 L17.4 12 L16 15 M18.6 6.5 L20.8 12 L18.6 17.5";
            Model => "M12 3 L20 7.5 L20 16.5 L12 21 L4 16.5 L4 7.5 Z O12 12 3.4";
            Undo => "M8.5 5 L4.5 9 L8.5 13 M4.5 9 L14.5 9 L18 10.6 L19.5 14 L18 17.4 L14.5 19 L9 19";
            Redo => "M15.5 5 L19.5 9 L15.5 13 M19.5 9 L9.5 9 L6 10.6 L4.5 14 L6 17.4 L9.5 19 L15 19";
            Empty => "O12 12 7";
            Ball => "O12 12 8.5 M3.5 12 L6 13.8 L9 14.8 L12 15.1 L15 14.8 L18 13.8 L20.5 12";
            Tube => "M5 6 L7 4.2 L12 3.4 L17 4.2 L19 6 L17 7.8 L12 8.6 L7 7.8 Z M5 6 L5 18 L7 19.8 L12 20.6 L17 19.8 L19 18 L19 6";
            Cone => "M12 3 L19.5 18 L17 20 L12 20.8 L7 20 L4.5 18 Z";
            Plane => "M2.5 13.5 L10 7.5 L21.5 10.5 L14 17.5 Z";
            Template => "M9 3.5 L15 7 L15 14 L9 17.5 L3 14 L3 7 Z M3 7 L9 10.5 L15 7 M9 10.5 L9 17.5 M18 8.5 L21 10.3 L21 17 L15 20.5 L11.5 18.6";
            Up => "M7 14 L12 9 L17 14";
            Letters => "M3 18 L8 6 L13 18 M4.8 14 L11.2 14 M20 18 L20 11.5 M20 15 L18 17.8 L15.6 17 L15 15 L15.6 13 L18 12 L20 14.6";
            Next => "M6 5 L15 12 L6 19 Z M18.5 5 L18.5 19";
            Into => "M12 4 L12 14.5 M7.5 10.5 L12 15 L16.5 10.5 M5 20 L19 20";
            Out => "M12 15 L12 4.5 M7.5 8.5 L12 4 L16.5 8.5 M5 20 L19 20";
            Fall => "M7 3 L17 3 L17 11 L7 11 Z M12 14 L12 21 M8.5 17.5 L12 21 L15.5 17.5";
            Tap => "M3 7 L21 7 L21 17 L3 17 Z M8 12 L16 12";
            Clock => "O12 12 8.5 M12 6.5 L12 12 L15.8 14";
            Gauge => "M3 9 L21 9 L21 15 L3 15 Z M6 12 L13 12";
            Hash => "M9.5 4 L7.5 20 M16.5 4 L14.5 20 M4.5 9 L20 9 M4 15 L19.5 15";
            Board => "M4 5 L20 5 L20 19 L4 19 Z M4 9 L20 9";
            Screen => "M3 4 L21 4 L21 16 L3 16 Z M8 20 L16 20 M12 16 L12 20";
            Tick => "M4 4 L20 4 L20 20 L4 20 Z M8 12.2 L11 15.2 L16.2 9";
            Slide => "M3 12 L9 12 M15 12 L21 12 O12 12 3";
            Choice => "M3 7 L21 7 L21 17 L3 17 Z M13.5 10.8 L16 13.4 L18.5 10.8";
            Field => "M3 7 L21 7 L21 17 L3 17 Z M7 9.5 L7 14.5";
            Flame => "M12 3 L15.5 8 L18 12 L18 15.5 L15.6 19 L12 20.5 L8.4 19 L6 15.5 L6.4 12 L8.6 9.4 L9.6 12 L11.6 8 Z M12 14 L13.8 16.4 L12 20.5 L10.2 16.4 Z";
            Pad => "M7 7 L17 7 L21 16 L18 18 L15 14 L9 14 L6 18 L3 16 Z M8 9 L8 12 M6.5 10.5 L9.5 10.5 M15.5 10.5 L16.5 10.5";
            Zone => "M4 9 L4 4 L9 4 M15 4 L20 4 L20 9 M20 15 L20 20 L15 20 M9 20 L4 20 L4 15 M12 11.5 L12 12.5";
            List => "M8 6 L20 6 M8 12 L20 12 M8 18 L20 18 M4 6 L4.5 6 M4 12 L4.5 12 M4 18 L4.5 18";
        };
    }
}

// Un trait d'un signe ; ou un rond : son milieu, et son rayon dans `x2`.
struct Stroke { x1: double; y1: double; x2: double; y2: double; isRound: bool; }

// Les traits de ce signe, lus une fois pour toutes par celui qui le dessine.
method(Stroke[]) strokesOf(s: Sign) {
    let all: Stroke[] = [];
    let words = s.path().split(" ");
    var x = 0.0;                            // où est la plume, et où elle s'est posée
    var y = 0.0;
    var startX = 0.0;
    var startY = 0.0;
    var i = 0;
    while (i < words.length) {
        let kind = words[i][0];
        if (kind == 'Z') { all.push(Stroke { x1: x, y1: y, x2: startX, y2: startY, isRound: false }); i++; continue; }
        let a = words[i].substring(1).toDouble()!;
        let b = words[i + 1].toDouble()!;
        if (kind == 'O') { all.push(Stroke { x1: a, y1: b, x2: words[i + 2].toDouble()!, y2: 0, isRound: true }); i += 3; continue; }
        if (kind == 'L') { all.push(Stroke { x1: x, y1: y, x2: a, y2: b, isRound: false }); } else { startX = a; startY = b; }
        x = a;
        y = b;
        i += 2;
    }
    return all;
}

test "les traits d'un signe" {
    let s = strokesOf(Sign.Play);
    check(s.length == 3 && s[2] == Stroke { x1: 7, y1: 19.5, x2: 7, y2: 4.5, isRound: false });
    check(strokesOf(Sign.Search)[0] == Stroke { x1: 10.5, y1: 10.5, x2: 6, y2: 0, isRound: true });
}
