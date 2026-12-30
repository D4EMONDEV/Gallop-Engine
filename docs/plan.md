# Le plan de Gallop Engine

Le but : ce que fait [Devex Engine](https://github.com/D4EMONDEV/Devex-Engine), entièrement en Gallop. Devex compte environ 220 000 lignes de C++, 56 000 de tests et 16 000 de shaders ; Gallop Engine en a 3 200 aujourd'hui.
Il ne s'agit donc pas de le recopier d'un bloc, mais d'avancer par étapes, chacune finie, essayée et utilisable.

## Les dossiers

Les mêmes noms que dans Devex, pour s'y retrouver de l'un à l'autre.

| Dossier | Ce qu'il contient | Dans Devex | Aujourd'hui |
|---|---|---|---|
| `core/` | vecteurs, matrices, journal, signaux | `core`, `math` | dans `engine.gp` |
| `platform/` | fenêtre, clavier, souris, manettes | `platform` (SDL3) | paquet `panels` |
| `render/` | ce qu'il faut montrer : matières, lampes, ombres, ciel | `render` | `view.gp`, paquet `scene` |
| `render/vulkan/` | comment la carte graphique le dessine | `render/vulkan` | paquet `scene` |
| `asset/` | images, modèles, sons, et ce qui en est déjà préparé | `asset` | paquet `scene` |
| `scene/` | le monde, les objets, les composants, les scènes enregistrées | `scene`, `serialization` | `engine.gp` |
| `physics/` | chocs, corps, articulations, en 3D puis en 2D | `physics` (Jolt), `physics2d` (Box2D) | `Solid`, dans `engine.gp` |
| `animation/`, `audio/`, `particles/`, `navigation/` | un dossier chacun | de même | l'animation, dans `scene` |
| `ui/` | les écrans d'un jeu : textes, boutons, barres | `ui` | `Hud`, dans `engine.gp` |
| `net/` | jouer à plusieurs | `net` (ENet) | |
| `runtime/` | la boucle d'un jeu, sa construction | `runtime` | `game.gp` |
| `editor/` | l'éditeur : liste, vue, réglages, fichiers, journal | `tools` | `editor.gp`, `stage.gp`, `inspector.gp`, `guide.gp`, `project.gp` |
| `shaders/`, `samples/`, `tests/`, `docs/` | | de même | |

**Une règle** : un dossier ne se sert que de ceux qui sont au-dessus de lui dans ce tableau. `physics/` ne connaît pas l'éditeur, et un jeu terminé n'emporte rien de `editor/`.

## Les étapes

1. **Ranger.** Les dossiers ci-dessus, et le dessin repris du paquet `scene`, écrit sur le nouveau paquet `native`. À la fin, l'éditeur fait exactement ce qu'il fait aujourd'hui, et `scene` ne sert plus.
2. **Le rendu.** Des centaines de lampes à la fois, ombres du soleil en plusieurs morceaux, matières réalistes, lumière du ciel, brouillard, halo, bords lissés.
3. **La physique.** Boîtes, boules, capsules et décors qui tombent, roulent et s'empilent ; articulations, rayons, zones. En Gallop : Jolt n'offre que du C++, que Gallop ne peut pas appeler. C'est l'étape qui
   éprouvera le plus la vitesse de Gallop.
4. **L'éditeur.** Objets modèles que l'on pose en plusieurs exemplaires, explorateur de fichiers avec images, courbes, essais dans l'éditeur.
5. **Animation, sons, particules.** Mélanger des animations, un son placé dans l'espace, du feu et de la fumée.
6. **La 2D et les écrans.** Images animées, grilles de décors, physique à plat, menus d'un jeu.
7. **Chemins et réseau.** Des personnages qui contournent les murs, une partie à plusieurs.
8. **Livrer un jeu.** Une archive prête pour Linux, puis Windows quand Gallop y appellera des bibliothèques.

Il n'y a pas d'équivalent de `managed/` : Devex a C# pour écrire un jeu sans refaire le moteur. Ici, le jeu et le moteur sont dans le même langage, et tout se reconstruit en moins d'une seconde.
