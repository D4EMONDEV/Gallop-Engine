# Gallop Engine

Un moteur de jeu en 3D à la première personne, entièrement en Gallop : la fenêtre par SDL3, le dessin par Vulkan, sans une ligne de C. Linux seulement.

![La première salle : des marches, des pièces et trois boules](premiere-salle.png)

```bash
gallop run
```

ZQSD ou les flèches pour marcher, la souris pour regarder, Espace pour sauter, Maj pour courir, F11 pour remplir l'écran. Échap libère la souris, puis ferme.

| | |
|---|---|
| `gallop run -- --photo vue.png` | une image, sans ouvrir de fenêtre |
| `gallop run -- --mesure 10000` | la vitesse, avec autant de cubes en plus |
| `gallop run -- --garde salle.json` | écrit la scène dans un fichier, que `world.load` relit |
| `gallop test` | les tests |
| `./prepare.sh` | prépare les shaders après un changement ; il faut `glslc` |

## Écrire un jeu

Un objet est vide ; on lui ajoute des composants :

```gallop
class Spin extends Component {
    var speed: double = 90;
    override method(string) kind() { return "Spin"; }
    override method update(seconds: double) { entity().turn.y += speed * seconds; }
}

let coin = game.world.add("Pièce", vec(0, 1, -3));
coin.add(Shape { form: Form.Ball, color: Color.Gold });
coin.add(Spin { speed: 180 });
```

Le moteur apporte `Shape` (ce que l'on voit), `Solid` (ce qui arrête), `Eye` (la caméra) et `Walker` (marcher, sauter, courir). [main.gp](main.gp) est un exemple complet.

## Les fichiers

| | |
|---|---|
| `engine.gp` | la boucle du jeu |
| `world.gp` | le monde, les objets, les composants, les chocs, les scènes sauvées |
| `gpu.gp` | Vulkan |
| `screen.gp` | la fenêtre, le clavier et la souris |
| `vectors.gp` | les vecteurs et la caméra |

Ce que ce moteur révèle de Gallop, bugs compris, est dans [JOURNAL-GALLOP.md](JOURNAL-GALLOP.md).
