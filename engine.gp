// Tout ce dont un jeu se sert, d'un seul import :
//
//     import engine;
//
//     class Spin extends Component {
//         var speed: double = 90;                 // en degrés par seconde
//         override method update(seconds: double) { entity().rotation.y += speed * seconds; }
//     }
//
// Ce qu'il donne est écrit dans gallop.toml : le monde et ses objets (scene), les chocs (physics), les sons (audio), l'écran d'un jeu (ui), les commandes, au
// clavier, à la souris ou à la manette (platform.controls, platform.input), et du paquet maths, les vecteurs, le mouvement et le hasard sans à-coups.
