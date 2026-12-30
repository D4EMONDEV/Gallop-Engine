# Gallop Engine

Un moteur de jeu en 3D et son éditeur, entièrement en [Gallop](https://github.com/D4EMONDEV/Gallop-Language) : la fenêtre par SDL3, le dessin par Vulkan, sans une ligne de C. Linux seulement.

![L'éditeur : les objets à gauche, la scène au milieu, les réglages de la boule choisie à droite](editeur.png)

```bash
gallop run
```

ouvre les derniers jeux, et de quoi en commencer un. `gallop run -- ~/Jeux/labyrinthe` ouvre celui-là directement ; `gallop run -- examples/premiere-salle` ouvre l'exemple.

## L'éditeur

| | |
|---|---|
| clic droit tenu | voler : ZQSD ou les flèches, E pour monter, A pour descendre, la molette pour la vitesse |
| clic du milieu, molette | glisser la vue, avancer |
| D, T, G | déplacer, tourner, agrandir par les poignées ; Ctrl avance par pas |
| F | se rapprocher de l'objet choisi |
| Ctrl + clic, Maj + clic | choisir plusieurs objets |
| F2, Ctrl + D, Suppr | renommer, dupliquer, effacer |
| Ctrl + Z, Ctrl + Y, Ctrl + S | annuler, refaire, enregistrer |
| F5 | jouer, ou arrêter : la scène revient telle quelle. Échap rend la souris |
| F12 | photographier la fenêtre, dans `captures/` |

Un objet déposé sur un autre, dans la liste, est porté par lui. Une image, un modèle ou un son déposé dans la fenêtre rejoint le projet.

Un fichier `.gp` qui change relance l'éditeur en moins d'une seconde, là où il en était. S'il contient une erreur, le journal la montre, et un clic dessus ouvre le fichier à cette ligne. Si le jeu s'arrête sur une faute, l'éditeur
revient avec le message.

## Écrire un jeu

Un jeu est un projet Gallop ordinaire. Un objet est vide ; on lui ajoute des composants, ceux du moteur ou les siens :

```gallop
import engine;

// Tourne sur lui-même, comme une toupie.
class Spin extends Component {
    var speed: double = 90;                 // en degrés par seconde

    override method update(seconds: double) {
        entity().turn.y += speed * seconds;
    }
}
```

C'est tout : l'éditeur trouve la classe, montre `speed` parmi les réglages, avec son commentaire pour explication, et l'enregistre dans la scène. Il écrit pour cela `components.gp`, à ne pas changer.

| Composant | |
|---|---|
| `Shape` | ce que l'on voit : un cube, une boule, un cylindre, un cône ou un sol, sa couleur, sa matière, une image collée dessus |
| `Figure` | un modèle `.glb`, `.gltf` ou `.obj`, et son animation |
| `Lamp` | une lampe |
| `Solid` | ce qui arrête les autres |
| `Eye` | la caméra |
| `Walker` | marcher, courir, sauter, regarder autour de soi |

Un composant connaît son objet par `entity()`, le monde par `world()` : `world().every<Coin>()` rend toutes les pièces, `world().find("Porte")` un objet par son nom, `world().open("scenes/niveau 2.json")` passe à une autre scène, et
`say("...")` écrit au journal. `start()` vient une fois, avant la première image ; `update(seconds)` à chaque pas ; `paint(hud)` écrit par-dessus la 3D. [L'exemple](examples/premiere-salle/pieces.gp) montre des pièces à ramasser et un score.

`gallop run`, dans le dossier du jeu, le lance sans l'éditeur, et `gallop build` en fait un programme. `gallop run main.gp --photo vue.png` en fait une image, `--mesure` donne sa vitesse.

## La vitesse

Sur la puce graphique d'un portable de 2020, en 1440 × 860, une image de l'éditeur entier :

| Objets, chacun avec trois composants | Une image | Un pas de jeu | Relire la scène |
|---:|---:|---:|---:|
| 100 | 6 ms | 0,02 ms | 1 ms |
| 2 000 | 10 ms | 0,2 ms | 14 ms |
| 10 000 | 15 ms | 1,9 ms | 79 ms |

Il faut 16 ms pour 60 images par seconde. Le jeu et l'éditeur se construisent en 0,6 s.

## Les fichiers

| | |
|---|---|
| `engine.gp` | le monde, les objets, les composants, les chocs, les scènes : tout ce qu'un jeu importe |
| `view.gp` | montre un monde avec le paquet `scene` |
| `game.gp` | un jeu dans sa fenêtre |
| `editor.gp`, `stage.gp`, `inspector.gp` | l'éditeur, sa vue 3D et ses poignées, ses réglages |
| `guide.gp` | lit les composants dans les sources : champs, types, commentaires |
| `project.gp` | crée, construit et relance un jeu |
| `main.gp` | l'écran d'accueil |

La 3D vient du paquet `scene`, la fenêtre et les boutons du paquet `panels` ; pour l'instant, le moteur les prend dans `../gallop-scene` et `../gallop-panels`.

`gallop test tests.gp` essaie l'éditeur avec un robot qui clique, tire et tape dans une fenêtre cachée. `./prepare.sh` prépare les shaders après un changement ; il faut `glslc`.

Ce que ce moteur révèle de Gallop, bugs compris, est dans [JOURNAL-GALLOP.md](JOURNAL-GALLOP.md).
