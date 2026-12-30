# Le plan de Gallop Engine

Le but : ce que fait [Devex Engine](https://github.com/D4EMONDEV/Devex-Engine), entièrement en Gallop. Devex compte environ 220 000 lignes de C++, 56 000 de tests et 16 000 de shaders ; Gallop Engine en a 8 200 aujourd'hui, essais compris.
Il ne s'agit donc pas de le recopier d'un bloc, mais d'avancer par étapes, chacune finie, essayée et utilisable.

## Les dossiers

Les mêmes noms que dans Devex, pour s'y retrouver de l'un à l'autre.

| Dossier | Ce qu'il contiendra | Dans Devex | Aujourd'hui |
|---|---|---|---|
| `core` | vecteurs, matrices, journal, signaux | `core`, `math` | vecteurs, angles, places, caméra |
| `platform/` | fenêtre, clavier, souris, manettes | `platform` (SDL3) | sans les manettes |
| `animation/` | os, mouvements, mélanges | `animation` | os et mouvements |
| `asset/` | images, modèles, sons, et ce qui en est déjà préparé | `asset` | images et modèles |
| `render/` | ce qu'il faut montrer : matières, lampes, ombres, ciel | `render` | fait |
| `render/vulkan/` | comment la carte graphique le dessine | `render/vulkan` | fait |
| `ui` | les écrans d'un jeu : textes, boutons, barres | `ui` | textes et rectangles |
| `scene` | le monde, les objets, les composants, les scènes enregistrées | `scene`, `serialization` | fait |
| `physics` | chocs, corps, articulations, en 3D puis en 2D | `physics` (Jolt), `physics2d` (Box2D) | des murs et un joueur |
| `audio/`, `particles/`, `navigation/`, `net/` | un dossier chacun | de même, `net` par ENet | |
| `runtime` | la boucle d'un jeu, sa construction | `runtime` | fait |
| `editor/` | l'éditeur : liste, vue, réglages, fichiers, journal | `tools` | fait |
| `shaders/`, `samples/`, `tests/`, `docs/` | | de même | |

Une partie qui tient en un fichier est à la racine : `scene.gp`, et non `scene/scene.gp`. Un jeu écrit alors `import engine.scene;`. Quand elle grandit, ce qu'un jeu n'a pas à connaître va dans un dossier du même nom, comme
`runtime.gp` et `runtime/`.

**Une règle** : un dossier ne se sert que de ceux qui sont au-dessus de lui dans ce tableau. `physics/` ne connaît pas l'éditeur, et un jeu terminé n'emporte rien de `editor/`. `tests/layers.gp` relit tous les `import` et le vérifie.

## Les étapes

1. **Ranger.** Fait le 30 décembre 2026. Les dossiers ci-dessus, et le dessin de l'ancien paquet `scene`, réécrit sur le paquet `native`. La photo du jeu d'exemple est la même qu'avant, au pixel près, et à la même vitesse.
2. **Le rendu.** Fait le 31 décembre 2026. Des centaines de lampes à la fois, des projecteurs, des ombres pour les lampes, celles du soleil en quatre morceaux ; ce qui ne se voit pas n'est plus dessiné, et ce qui est tout petit l'est
   plus simplement. Les matières réalistes, la lumière du ciel, le brouillard, le halo et les bords lissés y étaient déjà. Il reste, pour égaler Devex : l'ombre douce dans les recoins, et des couleurs réglées comme au cinéma.
3. **La physique.** Boîtes, boules, capsules et décors qui tombent, roulent et s'empilent ; articulations, rayons, zones. En Gallop : Jolt n'offre que du C++, que Gallop ne peut pas appeler. C'est l'étape qui
   éprouvera le plus la vitesse de Gallop.
4. **L'éditeur.** Une nouvelle interface, complète : voir plus bas. Objets modèles que l'on pose en plusieurs exemplaires, explorateur de fichiers avec images, courbes, essais dans l'éditeur.
5. **Animation, sons, particules.** Mélanger des animations, un son placé dans l'espace, du feu et de la fumée.
6. **La 2D et les écrans.** Images animées, grilles de décors, physique à plat, menus d'un jeu.
7. **Chemins et réseau.** Des personnages qui contournent les murs, une partie à plusieurs.
8. **Livrer un jeu.** Une archive prête pour Linux, et une pour Windows.

## L'éditeur que l'on veut

Celui d'aujourd'hui sert à travailler, mais son interface est provisoire. Le but est un vrai éditeur, que l'on garde ouvert toute la journée, sous Linux comme sous Windows.

- **Des panneaux à onglets**, que l'on déplace, agrandit et ferme ; chaque projet garde sa disposition.
- **Plusieurs scènes ouvertes**, une par onglet, et des vues 2D, 3D et Script.
- **Un champ de recherche partout** : objets, fichiers, réglages, messages.
- **Une icône et une couleur par sorte d'objet**, un œil pour le cacher.
- **Des réglages rangés par composant**, que l'on replie, avec des nombres que l'on fait glisser.
- **Un journal que l'on filtre**, des mesures, une ligne d'animation, sous la vue.
- **Un thème** : une couleur de fond, une couleur vive, et tout le reste s'en déduit. Une police nette, livrée avec l'éditeur.

## Sous Windows

Un programme en Gallop pour Windows ne peut pas encore appeler une bibliothèque. C'est ce qui manque en premier, et cela se règle dans Gallop :

1. **Gallop** : `extern` pour un `.exe`. Gallop sait déjà appeler les DLL de Windows pour lui-même, avec des nombres entiers. Il reste les nombres à virgule, les struct, les fonctions que l'on donne à la bibliothèque, et le nom de la DLL.
2. **Le paquet `native`** : `SDL3.dll`, `vulkan-1.dll` et `opengl32.dll` à la place des noms de Linux. `SDL3.dll` accompagne le jeu ; `vulkan-1.dll` vient avec le pilote de la carte.
3. **Le moteur**, à six endroits : le dossier personnel (`main.gp`), celui des réglages et la commande qui lance le jeu (`editor/project.gp`), les polices (`editor/panels.gp`, `render/front.gp`), et l'ouverture de VS Code
   (`editor/editor.gp`).
4. **Les essais** : sous Wine d'abord, sans fenêtre, puis sur un vrai Windows.

Il n'y a pas d'équivalent de `managed/` : Devex a C# pour écrire un jeu sans refaire le moteur. Ici, le jeu et le moteur sont dans le même langage, et tout se reconstruit en moins d'une seconde.
