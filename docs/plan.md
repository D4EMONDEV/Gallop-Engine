# Le plan de Gallop Engine

Le but : ce que fait [Devex Engine](https://github.com/D4EMONDEV/Devex-Engine), entièrement en Gallop. Devex compte environ 220 000 lignes de C++, 56 000 de tests et 16 000 de shaders ; Gallop Engine en a 32 900 aujourd'hui, essais compris.
Il ne s'agit donc pas de le recopier d'un bloc, mais d'avancer par étapes, chacune finie, essayée et utilisable.

Depuis le 1er janvier 2027, le but est plus précis : **un vrai moteur de jeu, capable comme Unity et Godot**, et qui éprouve Gallop. Chaque bug et chaque manque du langage trouvé ici est noté dans [journal-gallop.md](journal-gallop.md).

## Les dossiers

Les mêmes noms que dans Devex, pour s'y retrouver de l'un à l'autre.

| Dossier | Ce qu'il contiendra | Dans Devex | Aujourd'hui |
|---|---|---|---|
| `core` | vecteurs, matrices, journal | `core`, `math` | vecteurs, angles, places, caméra |
| `platform/` | fenêtre, clavier, souris, manettes | `platform` (SDL3) | fait |
| `animation/` | os, mouvements, mélanges | `animation` | os et mouvements |
| `asset/` | images, modèles, sons, et ce qui en est déjà préparé | `asset` | images, modèles et sons ; rien n'est préparé d'avance |
| `render/` | ce qu'il faut montrer : matières, lampes, ombres, ciel | `render` | fait |
| `render/vulkan/` | comment la carte graphique le dessine | `render/vulkan` | fait |
| `ui` | ce qu'un jeu dessine par-dessus la 3D | `ui` | textes, rectangles et images |
| `settings` | les réglages d'un projet | | fait, sans les langues |
| `scene`, `template`, `signals`, `links` | le monde, les objets, les composants, les scènes enregistrées, les modèles, ce qui relie les objets | `scene`, `serialization` | fait ; l'écriture des fichiers est dans le paquet `blocks` |
| `physics`, `vehicle` | chocs, corps, articulations, voitures, en 3D puis en 2D | `physics` (Jolt), `physics2d` (Box2D) | en 3D, avec les voitures, sans les articulations |
| `audio` | ce que l'on entend, et d'où | `audio` | fait, sans échos |
| `widgets` | les écrans d'un jeu : textes, boutons, menus | `ui` | fait |
| `particles` | le feu, la fumée, les étincelles | `particles` | fait, sans rebonds |
| `navigation/`, `net/` | un dossier chacun | de même, `net` par ENet | |
| `runtime` | la boucle d'un jeu, sa construction | `runtime` | fait |
| `editor/` | l'éditeur : liste, vue, réglages, fichiers, journal, code | `tools` | fait |
| `shaders/`, `samples/`, `tests/`, `docs/` | | de même | |

Une partie qui tient en un fichier est à la racine : `scene.gp`, et non `scene/scene.gp`. Un jeu n'a pas à le savoir : `import engine;` lui donne tout ce que la ligne `shows` de `gallop.toml` énumère. Quand elle grandit, ce qu'un jeu n'a pas à connaître va dans un dossier du même nom, comme
`runtime.gp` et `runtime/`.

**Une règle** : un dossier ne se sert que de ceux qui sont au-dessus de lui dans ce tableau. `physics/` ne connaît pas l'éditeur, et un jeu terminé n'emporte rien de `editor/`. `tests/layers.gp` relit tous les `import` et le vérifie.

## Le prochain but : un jeu de voitures et de ballon

Choisi le 1er janvier 2027, dans l'esprit de Rocket League. Sa première version se joue seul, à l'entraînement : une voiture, un ballon, deux buts et un chronomètre. Il décide de l'ordre du travail :

| | Ce qu'il faut | Pourquoi ce jeu en a besoin |
|---|---|---|
| 1 | **Nos propres fichiers.** Fait le 1er janvier 2027. Les scènes, les modèles et les commandes ne sont plus en JSON, mais dans un texte court fait de blocs. Le paquet `blocks` les lit et les écrit ; il sert aussi aux sauvegardes d'un jeu | un stade se relit, se corrige à la main et se compare dans git |
| 2 | **Les noms connus.** Fait le 1er janvier 2027. `position`, `rotation`, `scale`, `Collider`, `RigidBody`, `Trigger`, `Camera`, `Light`, `Model`, `AudioSource`, `CharacterController`, `instantiate`, `raycast`, `loadScene` | qui vient de Unity ou de Godot s'y retrouve |
| 3 | **Des signaux**, que l'on branche dans l'éditeur ; un composant qui en désigne un autre ; une scène dans une scène. Fait le 1er janvier 2027 | le but prévient le score, qui prévient l'écran et les sons |
| 4 | **Une physique de voiture** : roues et suspensions, rebonds et adhérence, un ballon rapide qui ne traverse jamais un mur. Fait le 1er janvier 2027, avec l'exemple `samples/conduite`. Depuis, `downforce` la plaque aux murs et au plafond : elle passe une courbe de 6 mètres sans qu'une roue ne s'en détache, de 8 à 36 mètres par seconde. **Restent les articulations** : une charnière, une corde | c'est le jeu |
| 5 | **Les écrans** : menus, boutons, compteurs, chronomètres, qui se posent dans l'éditeur, et la pause. Faits le 1er janvier 2027 : `samples/conduite` se joue en deux minutes, avec un but, un score et un écran de fin. L'écran d'options, avec ses cases, ses curseurs, ses listes et ses champs à écrire, est fait le même jour, et les choix du joueur sont gardés. Reste un écran où le joueur changerait ses touches | le chronomètre, le score, la pause |
| 6 | **Les particules**, et les sons qui changent de hauteur. Faits le 1er janvier 2027 : `samples/conduite` a un turbo et ses flammes, des pneus qui fument et crissent, un moteur que l'on entend monter, et un but où le ballon explose. Reste le mélange des mouvements d'un personnage, dont les voitures n'ont pas besoin | le turbo, le moteur, l'explosion d'un but |
| 7 | **Les réglages du projet**, dans une fenêtre de l'éditeur et un fichier `projet.blocks` : le nom, l'icône et la version du jeu ; la scène de départ ; la taille de la fenêtre et le plein écran ; le nombre d'images par seconde et l'attente de l'écran ; le lissage des bords (aucun, FXAA, MSAA), les ombres, le halo, la finesse de la 3D ; les pas de la physique et la pesanteur ; le volume. Faits le 1er janvier 2027, et un jeu peut en changer en jouant. **Reste le TAA** : il mélange chaque image avec la précédente, et le moteur doit d'abord savoir de combien chaque objet a bougé entre les deux, sinon ce qui va vite laisse une traînée. Restent aussi les langues | chaque joueur a son ordinateur, et ses goûts |
| 8 | **Livrer.** Un dossier et une archive, où les scènes sont en binaire, avec l'icône et le nom du jeu : faits le 1er janvier 2027 pour Windows ; pour Linux, c'est écrit, mais pas essayé. Les parties du joueur sont à part, et une nouvelle version les retrouve : fait le même jour. **Reste le moteur lui-même**, qui doit devenir une application, avec un installateur et un écran d'accueil | le donner à quelqu'un |

**La première version se joue** depuis le 1er janvier 2027 : c'est `samples/stade`, seul, en trois minutes. Il y manque le saut et le contrôle de la voiture en l'air, et du turbo à ramasser sur le terrain.

Viendront ensuite : jouer à deux sur un écran, contre l'ordinateur, puis en ligne ; et la 2D.

## Les étapes

L'ordre choisi le 31 décembre : Windows, puis la nouvelle interface de l'éditeur et son éditeur de code, puis la physique. Ce qui n'est pas fait se fera dans l'ordre ci-dessus.

1. **Ranger.** Fait le 30 décembre 2026. Les dossiers ci-dessus, et le dessin de l'ancien paquet `scene`, réécrit sur le paquet `native`. La photo du jeu d'exemple est la même qu'avant, au pixel près, et à la même vitesse.
2. **Le rendu.** Fait le 31 décembre 2026. Des centaines de lampes à la fois, des projecteurs, des ombres pour les lampes, celles du soleil en quatre morceaux ; ce qui ne se voit pas n'est plus dessiné, et ce qui est tout petit l'est
   plus simplement. Les matières réalistes, la lumière du ciel, le brouillard, le halo et les bords lissés y étaient déjà. Il reste, pour égaler Devex : l'ombre douce dans les recoins, et des couleurs réglées comme au cinéma.
3. **La physique.** Faite le 1er janvier 2027, en 3D : boîtes, boules, gélules, tubes, cônes et décors en triangles qui tombent, roulent, s'empilent et s'endorment ; zones, rayons, et un joueur qui monte les marches et pousse les caisses.
   En Gallop : Jolt n'offre que du C++, que Gallop ne peut pas appeler. Il reste les articulations : une charnière, une corde.
4. **L'éditeur.** Une nouvelle interface, un éditeur de code et une API de jeu : voir plus bas. L'interface, l'éditeur de code et le pas à pas sont faits ; il reste des courbes, et des essais dans l'éditeur.
5. **Animation, sons, particules.** Les sons sont faits le 1er janvier 2027 : placés dans l'espace, `.wav` et `.ogg`, celui-ci lu en Gallop. Le feu et la fumée aussi, le même jour. Il reste à mélanger des animations.
6. **La 2D et les écrans.** Images animées, grilles de décors, physique à plat. Les menus d'un jeu sont faits.
7. **Chemins et réseau.** Des personnages qui contournent les murs, une partie à plusieurs.
8. **Livrer un jeu.** Fait le 1er janvier 2027 pour Windows : « Projet, Exporter le jeu... ». Pour Linux, il reste à l'essayer.

## L'éditeur que l'on veut

Le but est un vrai éditeur, que l'on garde ouvert toute la journée, sous Linux comme sous Windows. **Il se range comme Godot ou Unity**, parce que c'est pratique :
des panneaux fixes autour de la scène, que l'on agrandit, déplace et ferme. Le reste est à lui : l'acier du fer à cheval, un seul bleu pour ce qui est choisi ou en marche, et le code partout où l'on en a besoin.

![Les objets à gauche, la scène au milieu, les réglages à droite, les fichiers en bas](images/interface-scene.png)

- **À gauche, les objets** de la scène. À droite de chacun, de petits signes disent de quoi il est fait : une forme, un corps solide, du code. Un clic sur le signe y va.
- **Au milieu, ce que l'on a ouvert** : des scènes et du code, dans les mêmes onglets. Les outils sont posés sur le bord de la scène.
- **À droite, les réglages** de l'objet choisi, un bloc par composant. Ceux du jeu montrent leur fichier : un clic, et le code est là. Le commentaire d'un champ, dans le code, est son explication.
- **En bas, les fichiers en images**, le journal, les erreurs, le pas à pas, les mesures et les animations.
- **Un champ cherche partout** : un objet, un fichier, un réglage, une action. Les menus restent, pour qui préfère.

Ces deux images ont été choisies le 31 décembre 2026 : l'éditeur doit leur ressembler. Une première idée, la scène dans toute la fenêtre et des cartes posées dessus, avait été écartée le même jour : jolie, mais pas pratique.

Dans l'ordre, chaque pas laissant un éditeur qui marche :

1. **Un programme à part.** Fait le 31 décembre 2026 : voir juste en dessous.
2. **Les panneaux** : couleurs, polices, icônes, onglets, que l'on agrandit, déplace et ferme, et qui reviennent à leur place au prochain lancement. Fait le 31 décembre 2026, avec les menus, les outils posés sur la scène et la boussole. Cet
   aspect coûte 0,3 ms par image.
3. **Les objets, les réglages et la scène** dans ces panneaux. Fait le 31 décembre 2026, avec les objets modèles et leurs exemplaires, plusieurs onglets, des curseurs, et les signes sur lesquels on clique.
4. **Les fichiers en images**, le journal, les erreurs, les mesures, et le champ qui cherche partout. Fait le 31 décembre 2026. Les images des fichiers se dessinent à part, par une tâche qui a son propre lien vers la carte graphique :
   l'éditeur n'attend jamais, et un fichier qui change refait aussi l'image de tous ceux qui s'en servent.
5. **L'éditeur de code**, branché sur `gallop lsp`. Fait le 31 décembre 2026.
6. **Le pas à pas.** Fait le 31 décembre 2026, sous Linux et sous Windows.

### Le jeu dans son programme

L'éditeur ne contient plus aucune classe du jeu, et ne se relance plus. Il connaît les composants par leurs sources, pour les noms, les types et les commentaires ; et par le jeu une fois construit, qui dit ce que contient un composant neuf.

Quand on joue, il lance le jeu sans fenêtre, et lui parle une fois par image (`runtime/link.gp`) :

- **L'éditeur demande** : voici ce que tape le joueur, le temps qui passe, d'où l'on regarde, et ce que l'on vient de régler.
- **Le jeu répond** : voici ce qui a changé dans mon monde, et l'état de l'objet choisi. L'éditeur en tient un reflet, que montrent la liste et les réglages.
- **L'image** passe par une mémoire que les deux programmes voient. L'autre façon essayée, par un tuyau, est deux fois plus lente : 1,4 ms au lieu de 0,7 pour 1440 × 900. Partager l'image dans la carte graphique elle-même irait plus vite
  encore, mais se fait tout autrement d'un système à l'autre : pour 0,7 ms, cela n'en vaut pas la peine.

Une tâche du jeu ne fait qu'attendre ces demandes : si l'éditeur s'en va, même tué net, le jeu s'arrête, même pris dans une boucle sans fin. Elle ne coûte rien que l'on puisse mesurer.

Mesuré le 31 décembre 2026, dans une fenêtre de 1440 × 860 : le jeu d'exemple prend 6,4 ms par image, et l'éditeur 8,8 ms en tout, contre 6 quand on ne joue pas. Chaque image du jeu arrive à temps pour être montrée tout de suite, sans retard.
Avec 5 000 objets de plus, le jeu en prend 13,6 : l'éditeur reste à 7,6 ms, et montre l'image d'avant en attendant.

## L'éditeur de code

On écrit le jeu en Gallop sans quitter le moteur.

![Le code au milieu, le pas à pas en bas, et les réglages de l'objet toujours à droite](images/interface-code.png)

Fait le 31 décembre 2026 :

- **Il parle à `gallop lsp`**, le même serveur que dans VS Code : fautes et corrections, complétion, aller à la définition, renommer. Rien à réécrire, et toute amélioration de Gallop profite aux deux. Il répond en 60 ms environ, dans un
  jeu qui importe tout le moteur ; l'éditeur ne l'attend jamais, et la faute suit son mot quand le texte bouge entre-temps.
- **Les fautes sont dites comme dans le terminal**, avec leur solution et un bouton qui l'applique.
- **La longueur d'un code ne compte pas** : seules les lignes que l'on voit se dessinent, et une lettre tapée ne recolore que ce qui la suit. En 1440 × 860, une image prend 4 ms
  avec 50 lignes comme avec 10 000, et 5 ms quand on tape. `gallop run benchmarks/code.gp` refait ces mesures.
- **Aucun gros paquet, aucune bibliothèque** : le texte, ses couleurs, la page et le dialogue tiennent en 2 300 lignes, essais compris, dans `editor/code/`, et ne servent qu'à lui.
- **Le pas à pas** s'arrête à une ligne et montre les valeurs à côté du code. C'est `gallop debug`, le même que dans VS Code : il lance le jeu, et rejoint l'éditeur par un port de l'ordinateur ; le jeu, lui, continue de parler à l'éditeur
  comme d'habitude. Il a fallu pour cela que Gallop change : il ne se laissait joindre que par une adresse qu'un programme en Gallop ne sait pas ouvrir, et n'existait pas sous Windows.
- **Rien n'attend le débogueur** : un arrêt demande cinq questions à la suite (où, par quels appels, quels noms, ce qu'ils contiennent, ce que l'on surveille), et l'éditeur continue de se dessiner entre deux réponses.
- **Un arrêt du débogueur ne touche que le jeu**, qui tourne dans son propre programme : c'est fait.

## L'API de jeu

Ce qu'un jeu voit du moteur, et rien d'autre. Un jeu s'écrit avec des **composants** : un objet n'est qu'un nom et une place, et chacun de ses composants lui apprend une chose.

Ce n'est pas obligé. En Rust, deux objets ne peuvent pas se désigner l'un l'autre librement ; les moteurs y rangent donc toutes les données dans des tableaux, à part des fonctions : c'est un ECS. Gallop compte les références, et un composant
y est une classe ordinaire, qui connaît son objet. On garde les composants parce qu'ils se mélangent : une porte qui tourne et qui sonne n'a pas besoin de sa propre classe.

Tout ceci existe : `start`, `update` et `paint` ; `entity()`, `world()`, `say` ; `world().instantiate("objets/piece.prefab", place)`, un exemplaire d'un modèle ; et

| | |
|---|---|
| `override method touched(other: Entity)`, `left(other)` | quelqu'un entre dedans, ou en sort |
| `world().raycast(from, way)` | ce que l'on vise : l'objet, le point, la distance |
| `after(2, () => ...)` | plus tard, si l'objet est encore là |
| `input().isDown("Sauter")` | une action, et non une touche : le joueur choisit la sienne, au clavier ou à la manette |
| `playSound("sons/ding.ogg")` | un son, placé dans l'espace |
| `var door: Door? = null` | un autre objet, choisi dans l'éditeur ; `null` quand il s'en va |
| `opened.send()`, `opened.connect(() => ...)` | un signal : qui l'envoie ne sait pas qui l'écoute, et il se branche aussi dans l'éditeur |

**Et pour les foules**, des tableaux. Le même calcul coûte 80 fois moins dans quatre tableaux de nombres que dans des composants : 0,1 ms au lieu de 8 pour 100 000 objets. Les particules se font ainsi ; l'herbe, une nuée d'oiseaux se feront de même,
dans un seul composant qui les tient toutes. Le reste du jeu n'a pas à le savoir.

## Sous Windows

Fait le 31 décembre 2026, avant tout le reste : Gallop appelle les DLL, le paquet `native` donne leurs noms, et le moteur garde dans un seul fichier, `platform/system.gp`, ce qui change d'un système à l'autre. Sous Wine, les essais passent
tous, l'éditeur crée un jeu, le construit, le reconstruit quand une source change, et continue quand le jeu s'arrête sur une faute ; le jeu d'exemple donne la même image que sous Linux, au pixel près.

Essayé le 1er janvier 2027 sur un vrai Windows 11, avec une GeForce RTX 5070 Ti : les 206 essais passent, le chamboule-tout est fluide et s'entend, et une image de 1280 × 720 demande 0,92 ms. Ce PC a montré un défaut du moteur, corrigé :
quitter un jeu pendant qu'un son jouait l'arrêtait sur une faute, parce que fermer la fenêtre fermait tout SDL, sons compris.

Il n'y a pas d'équivalent de `managed/` : Devex a C# pour écrire un jeu sans refaire le moteur. Ici, le jeu et le moteur sont dans le même langage, et tout se reconstruit en moins d'une seconde.
