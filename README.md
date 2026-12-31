# Gallop Engine

Un moteur de jeu en 3D et son éditeur, entièrement en [Gallop](https://github.com/D4EMONDEV/Gallop-Language) : la fenêtre par SDL3, le dessin par Vulkan, sans une ligne de C. Il marche sous Linux et sous Windows.

![L'éditeur : les objets à gauche, la scène au milieu, les réglages d'une pièce à droite, les fichiers en bas](docs/images/editeur.png)

```bash
gallop run
```

ouvre les derniers jeux, et de quoi en commencer un. `gallop run -- ~/Jeux/labyrinthe` ouvre celui-là directement ; `gallop run -- samples/premiere-salle` ouvre l'exemple.

## L'éditeur

La scène est au milieu, et quatre panneaux l'entourent : les objets, les réglages, les fichiers et le journal. **On les range comme on veut** : on tire un onglet vers un autre côté, on tire un bord pour agrandir, un clic droit sur l'onglet le
ferme, et le menu Affichage le rouvre ou remet tout en place. Chaque jeu retrouve les siens comme on les a laissés.

Dans le coin de la scène, la boussole la montre d'un côté ou d'un autre : un clic sur Y, et on la voit du dessus.

| | |
|---|---|
| clic droit tenu | voler : ZQSD ou les flèches, E pour monter, A pour descendre, la molette pour la vitesse |
| clic du milieu, molette | glisser la vue, avancer |
| D, T, G | déplacer, tourner, agrandir par les poignées ; Ctrl avance par pas |
| F | se rapprocher de l'objet choisi |
| Ctrl + clic, Maj + clic, Ctrl + A | choisir plusieurs objets, ou tous |
| F2, Ctrl + D, Suppr | renommer, dupliquer, effacer |
| Ctrl + Z, Ctrl + Y, Ctrl + S | annuler, refaire, enregistrer |
| F5 | jouer, ou arrêter : la scène revient telle quelle. Échap rend la souris |
| F12 | photographier la fenêtre, dans `captures/` |

Un objet déposé sur un autre, dans la liste, est porté par lui. Une image, un modèle ou un son déposé dans la fenêtre rejoint le projet.

**Le jeu tourne dans son propre programme**, et l'éditeur en montre l'image. Une faute ou une boucle sans fin n'arrête donc que lui : l'éditeur continue, et le journal dit à quelle ligne ; un clic y mène. Pendant que l'on joue, la liste
des objets et les réglages montrent le jeu lui-même : on y change une couleur ou une vitesse pour voir, et la scène revient telle quelle.

Un fichier `.gp` qui change reconstruit le jeu en une seconde, sans que l'on ait à attendre, et un champ ajouté à un composant apparaît parmi ses réglages. Ce que le jeu affiche par `println` va aussi dans le journal.

L'éditeur retient la scène ouverte, la caméra et la taille des panneaux. S'il s'arrête sans prévenir, il retrouve à la prochaine ouverture la scène que l'on n'avait pas enregistrée, à vingt secondes près.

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

`import engine;` donne tout ce dont un jeu se sert : le monde, les composants, les murs et le joueur, les touches, de quoi écrire à l'écran, et du paquet [`maths`](https://gallop-packages.darklash.fr/maths), les vecteurs, les rotations,
le mouvement et le bruit. Un nom déjà pris par le jeu reste joignable : `engine.Shape`.

C'est tout : l'éditeur trouve la classe, montre `speed` parmi les réglages, avec son commentaire pour explication, et l'enregistre dans la scène. Il écrit pour cela `components.gp`, à ne pas changer.

| Composant | |
|---|---|
| `Shape` | ce que l'on voit : un cube, une boule, un cylindre, un cône ou un sol, sa couleur, sa matière, une image collée dessus |
| `Figure` | un modèle `.glb`, `.gltf` ou `.obj`, et son animation |
| `Lamp` | une lampe qui éclaire tout autour, ou un projecteur : sa force, sa couleur, son faisceau, sa portée, et si elle fait de l'ombre |
| `Solid` | ce qui arrête les autres |
| `Eye` | la caméra |
| `Walker` | marcher, courir, sauter, regarder autour de soi |

Un composant connaît son objet par `entity()`, le monde par `world()` : `world().every<Coin>()` rend toutes les pièces, `world().find("Porte")` un objet par son nom, `world().open("scenes/niveau 2.json")` passe à une autre scène, et
`say("...")` écrit au journal. `start()` vient une fois, avant la première image ; `update(seconds)` à chaque pas ; `paint(hud)` écrit par-dessus la 3D. [L'exemple](samples/premiere-salle/pieces.gp) montre des pièces à ramasser et un score.

`gallop run`, dans le dossier du jeu, le lance sans l'éditeur, et `gallop build` en fait un programme. `gallop run main.gp --photo vue.png` en fait une image, `--mesure` donne sa vitesse.

## Sous Windows

Tout se fait pareil. Il faut Gallop pour Windows, un pilote de carte graphique qui connaît Vulkan 1.3, et rien d'autre : `SDL3.dll`, dont le moteur se sert, est ici, et chaque nouveau jeu en reçoit une copie.

Un jeu peut aussi se faire pour Windows depuis Linux : `gallop build --windows main.gp`. Il faut alors donner avec lui `SDL3.dll`, ses scènes, ses images et ses modèles, dans le même dossier. Le jeu d'exemple y dessine exactement la même
image. Tout cela a été essayé sous Wine, pas encore sur un vrai Windows.

## La lumière

![Deux lampes, une orange et une bleue, et les ombres d'un cube, d'une boule, d'un cylindre et de dix piquets](docs/images/lampes.png)

- **Le soleil** fait des ombres jusqu'à 160 mètres, dans quatre images : la plus précise pour ce qui est tout près.
- **Les lampes** peuvent être des centaines. L'image est découpée en petites boîtes, et chaque pixel ne regarde que les lampes de la sienne : 127 au plus, les autres n'y éclairent pas.
- **Leurs ombres** se partagent 64 images : 6 pour une lampe, 1 pour un projecteur. Les plus grandes à l'écran passent d'abord, et les autres éclairent sans faire d'ombre. Une ombre peut donc apparaître quand on approche.
- **Ce qui ne se voit pas** n'est pas dessiné, et ce qui est tout petit l'est avec moins de triangles, que le moteur choisit seul.

## La vitesse

Sur la puce graphique d'un portable de 2020, en 1280 × 720, avec le soleil, ses ombres et des formes de quatre sortes qui tournent :

| Objets | Une image entière | dont le processeur | Un pas de jeu |
|---:|---:|---:|---:|
| 100 | 6 ms | 0,5 ms | 0,01 ms |
| 1 000 | 9 ms | 1,5 ms | 0,07 ms |
| 5 000 | 18 ms | 6 ms | 0,5 ms |
| 10 000 | 26 ms | 10 ms | 1 ms |
| 20 000 | 37 ms | 15 ms | 2 ms |

Il faut 16 ms pour 60 images par seconde. Créer 100 000 objets prend 15 ms, et relire une scène de 10 000, 68 ms.

Et une ville de 2 000 formes, avec le soleil et ses ombres :

| Lampes, ombres comprises | Une image |
|---:|---:|
| aucune | 11 ms |
| 10 | 14 ms |
| 50 | 17 ms |
| 200 | 22 ms |
| 1 000, la nuit | 53 ms |

`gallop run benchmarks/images.gp` et `gallop run benchmarks/world.gp` refont ces mesures, sauf celles de la ville.

Dans l'éditeur, en 1440 × 860, un jeu neuf se montre en 8 ms par image, et avec 1 000 formes en 10 ms. Avec 5 000, le jeu prend plus de temps, et l'éditeur garde le sien : il montre l'image d'avant en attendant la suivante. `gallop run
benchmarks/editor.gp` refait ces mesures.

Un jeu se construit en 0,8 s, et l'éditeur avec lui en 1 s.

## Les fichiers

À la racine, un fichier par partie du moteur : ce qu'un jeu importe. Dans les dossiers, ce qui la fait marcher. **Chacune ne se sert que de celles qui la précèdent** dans ce tableau, et un essai y veille.

| | |
|---|---|
| `core.gp` | vecteurs, angles, places, caméra |
| `platform/` | la fenêtre, le clavier et la souris, par SDL3 ; un autre programme à qui parler (`partner.gp`), et de la mémoire à partager avec lui (`shared.gp`) ; ce qui change d'un système à l'autre (`system.gp`) |
| `animation/` | les os et les mouvements d'un personnage |
| `asset/` | les images et les modèles : `.glb`, `.gltf`, `.obj`, et les formes simples |
| `render/` | ce qu'une image doit montrer (`frame.gp`), et le dessin à plat (`front.gp`) |
| `render/vulkan/` | comment la carte graphique le dessine : la seule partie qui parle Vulkan |
| `ui.gp` | ce qu'un jeu écrit par-dessus la 3D |
| `scene.gp` | le monde, les objets, les composants, les scènes enregistrées |
| `physics.gp` | ce qui arrête, et ce qui marche |
| `runtime.gp`, `runtime/` | un jeu dans sa fenêtre, une image après l'autre ; ou sans fenêtre, quand l'éditeur le fait tourner (`guest.gp`), et ce que les deux se disent (`link.gp`) |
| `editor/` | l'éditeur : un fichier par panneau (`things`, `inspector`, `files`, `journal`), leur rangement (`docks.gp`), les menus (`bar.gp`), la vue 3D et ses poignées (`stage.gp`), le jeu que l'on essaie (`play.gp`), son aspect (`look.gp`), et la création d'un jeu |
| `main.gp` | l'écran d'accueil |
| `benchmarks/` | de quoi mesurer sa vitesse |
| `SDL3.dll` | SDL 3.4.16 pour Windows, faite depuis ses sources ; sa licence, zlib, permet de la donner avec un jeu |
| `editor/fonts/` | Inter et JetBrains Mono, libres sous la licence SIL OFL, jointe |
| `shaders/`, `samples/`, `tests/`, `docs/` | |

Vulkan et SDL3 viennent du paquet [`native`](https://gallop-packages.darklash.fr/native), que Gallop télécharge tout seul. Un jeu terminé n'emporte rien de l'éditeur.

`gallop test` lance les 83 essais, en 20 secondes : des images dessinées puis relues, et un robot qui clique, tire et tape dans l'éditeur, le tout dans des fenêtres cachées. `./prepare.sh` prépare les shaders après un
changement ; il faut `glslc`.

La suite est dans [le plan](docs/plan.md). Ce que ce moteur révèle de Gallop, bugs compris, est dans [le journal](docs/journal-gallop.md).
