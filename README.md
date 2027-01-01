# Gallop Engine

Un moteur de jeu en 3D et son éditeur, entièrement en [Gallop](https://github.com/D4EMONDEV/Gallop-Language) : la fenêtre par SDL3, le dessin par Vulkan, sans une ligne de C. Il marche sous Linux et sous Windows.

![L'éditeur : les objets à gauche, la scène au milieu, les réglages d'une pièce à droite, les fichiers en bas](docs/images/editeur.png)

Il faut [Gallop](https://github.com/D4EMONDEV/Gallop-Language), plus récent que la 0.3.0, et un pilote de carte graphique qui connaît Vulkan 1.3.

```bash
git clone https://github.com/D4EMONDEV/Gallop-Engine
cd Gallop-Engine
gallop run
```

ouvre les derniers jeux, et de quoi en commencer un. `gallop run -- ~/Jeux/labyrinthe` ouvre celui-là directement ; `gallop run -- samples/premiere-salle` ouvre un exemple ; `samples/chamboule-tout`, `samples/conduite` et `samples/stade` en sont trois autres.

![Un stand de fête dans l'éditeur : une balle vient de renverser une pile de boîtes](docs/images/chamboule-tout.png)

## L'éditeur

Ce que l'on a ouvert est au milieu, scènes, modèles et codes, chacun dans son onglet. Des panneaux l'entourent : les objets, les réglages, les fichiers, le journal, les erreurs et les mesures. **On les range comme on veut** : on tire un onglet
vers un autre côté, on tire un bord pour agrandir, un clic droit sur l'onglet le ferme, et le menu Affichage le rouvre ou remet tout en place. Chaque jeu retrouve les siens comme on les a laissés.

- **Les objets.** De petits signes disent de quoi chacun est fait ; un clic sur l'un d'eux mène à ce composant. La scène elle-même, le soleil et le ciel ont leur ligne, en haut.
- **Les réglages.** Un bloc par composant, avec un curseur quand un nombre a des bornes, et seulement ce qui sert : la rugosité ne se montre pas pour une matière mate. Un champ qui attend un autre objet se choisit dans une liste, ou se tire
  depuis celle des objets ; un signal se branche de même : voir [Relier les objets](#relier-les-objets).
- **Les fichiers.** Chaque modèle, chaque scène et chaque image se voit tel qu'il est. Un double clic l'ouvre ; tiré dans la scène, un modèle ou une autre scène s'y pose, et une image se colle sur l'objet qu'elle touche. Renommer un fichier corrige les
  scènes, les modèles et les codes qui s'en servent ; l'effacer le met à la corbeille, après avoir dit qui s'en sert encore.
- **Les erreurs.** Une ligne par faute, avec sa solution ; un clic mène au code.
- **Les mesures.** Ce que prend chaque image, le jeu et son dessin à part, contre le trait des 60 images par seconde.
- **Chercher partout**, par Ctrl + K : un objet, un fichier, un réglage, une action d'un menu, un composant à ajouter. Les accents ne comptent pas.

Dans le coin de la scène, la boussole la montre d'un côté ou d'un autre : un clic sur Y, et on la voit du dessus.

| | |
|---|---|
| clic droit tenu | voler : ZQSD ou les flèches, E pour monter, A pour descendre, la molette pour la vitesse |
| clic du milieu, molette | glisser la vue, avancer |
| D, T, G | déplacer, tourner, agrandir par les poignées ; Ctrl avance par pas |
| F | se rapprocher de l'objet choisi |
| Ctrl + clic, Maj + clic, Ctrl + A | choisir plusieurs objets, ou tous |
| F2, Ctrl + D, Suppr | renommer, dupliquer, effacer |
| Ctrl + C, Ctrl + X, Ctrl + V | copier, couper, coller, même dans un autre onglet |
| Ctrl + K, Ctrl + W | chercher partout, fermer l'onglet, quel qu'il soit |
| Ctrl + Z, Ctrl + Y, Ctrl + S | annuler, refaire, enregistrer |
| F5 | jouer, ou arrêter : la scène revient telle quelle. Échap rend la souris |
| F12 | photographier la fenêtre, dans `captures/` |

Un objet déposé sur un autre, dans la liste, est porté par lui. Une image, un modèle ou un son déposé dans la fenêtre rejoint le projet ; un son tiré dans la scène s'y pose, et s'entend de là.

### Les modèles

Neuf pièces identiques, c'est une seule pièce posée neuf fois. Un clic droit sur un objet, « En faire un modèle... », et il est gardé dans `objets/` avec tout ce qu'il porte ; il n'y a plus qu'à le tirer dans la scène.

Le modèle s'ouvre dans son onglet, par un double clic : on y change une couleur, on enregistre, et tous ses exemplaires changent. **Chacun peut pourtant avoir ses différences** : une pièce qui tourne plus vite garde sa vitesse, et suit le
modèle pour le reste. Une flèche, à côté du réglage, y renonce ; un clic droit sur l'objet le rend tout entier pareil au modèle, donne au contraire ses différences au modèle, ou l'en détache. La scène n'enregistre que ces différences.

Un modèle peut en contenir d'autres, mais pas lui-même. S'il manque, l'exemplaire se voit en rouge dans la liste, et rien de lui n'est perdu : il revient avec son fichier.

**Une scène se pose dans une autre** de la même façon : une tribune, une maison meublée, un coin de forêt. On la tire depuis les fichiers, autant de fois que l'on veut, et elle se règle, s'ouvre et se met à jour comme un modèle. Son ciel ne
compte pas : c'est celui de la scène où elle est posée.

### Les réglages du projet

« Projet, Réglages du projet » ouvre une fenêtre où tout est expliqué : le nom du jeu, son icône et sa version, **la scène par laquelle il commence**, la taille de sa fenêtre et le plein écran, le lissage des bords (aucun, FXAA, MSAA 2x, 4x ou 8x),
les ombres, le halo, la finesse de la 3D, l'attente de l'écran et le nombre d'images par seconde, la pesanteur, les pas de la physique et le volume. La scène ouverte les montre aussitôt. Tout est dans `projet.blocks`, à côté de `main.gp`.

« Projet, Jouer depuis la première scène » joue comme le fera le joueur ; F5 joue la scène que l'on a devant soi.

### Jouer

**Le jeu tourne dans son propre programme**, et l'éditeur en montre l'image. Une faute ou une boucle sans fin n'arrête donc que lui : l'éditeur continue, et le journal dit à quelle ligne ; un clic y mène. Pendant que l'on joue, la liste
des objets et les réglages montrent le jeu lui-même : on y change une couleur ou une vitesse pour voir, et la scène revient telle quelle.

Un fichier `.gp` qui change reconstruit le jeu en une seconde, sans que l'on ait à attendre, et un champ ajouté à un composant apparaît parmi ses réglages. Ce que le jeu affiche par `println` va aussi dans le journal.

L'éditeur retient les onglets ouverts, leurs caméras et la place des panneaux. S'il s'arrête sans prévenir, il retrouve à la prochaine ouverture la scène que l'on n'avait pas enregistrée, à vingt secondes près.

### Écrire du code

![Un code ouvert au milieu de l'éditeur : une faute soulignée, son explication, et le bouton qui la corrige](docs/images/code.png)

Un double clic sur un fichier `.gp`, un clic sur une erreur ou sur le nom d'un composant dans les réglages, et le code s'ouvre à côté de la scène. **Gallop suit ce que l'on écrit** : c'est `gallop lsp`, le même que dans VS Code.

- **Une faute** est soulignée aussitôt. La souris dessus, elle dit ce qui ne va pas, pourquoi, et la solution ; quand Gallop sait la corriger, un bouton le fait. Ce qui ne sert à rien se lit en plus pâle.
- **Ce qui peut suivre** se propose après un point ou dès les premières lettres, avec son explication. Prendre un nom d'un autre fichier ajoute aussi son `import`. Dans une parenthèse, une bulle dit ce qu'attend la méthode.
- **Un nom** mène à sa déclaration, même dans le moteur : ses fichiers s'ouvrent alors pour être lus, sans se laisser changer. Renommer un nom le change partout où il sert, dans tous les fichiers du jeu.
- **F5 enregistre, joue et revient** au code quand on arrête.
- **Un fichier changé ailleurs**, dans VS Code par exemple, se relit tout seul. Si l'on y avait aussi écrit ici, l'éditeur demande lequel garder.

| | |
|---|---|
| Ctrl + espace, puis Entrée ou Tab | ce qui peut s'écrire ici, et le prendre |
| Ctrl + clic | aller à la déclaration d'un nom |
| F2, F8 | renommer partout, la faute suivante |
| Ctrl + F, Ctrl + H, F3 | chercher, remplacer, le suivant |
| Ctrl + G | aller à une ligne |
| Ctrl + /, Ctrl + D, Alt + haut ou bas | mettre en commentaire, recopier la ligne, la déplacer |
| Ctrl + molette | agrandir les lettres |

### Avancer pas à pas

![Le jeu est arrêté à la ligne 14 : ce que valent les noms, derrière la ligne et dans le panneau du bas](docs/images/steps.png)

**Un clic à gauche du numéro d'une ligne** y pose un point rouge. Quand le jeu y arrive, il s'arrête, et l'on voit tout : par quels appels il est passé, ce que vaut chaque nom, ce qui vient de changer. On avance alors ligne par ligne.

- **Seulement le code du jeu** : « Entrer » ne mène jamais dans le moteur, et à la fin d'une méthode que le moteur appelle, le jeu continue jusqu'au prochain point.
- **Un clic droit sur un point** lui donne une condition, `turns == 3`, ou un message à écrire dans le journal, `vitesse : {speed}`, sans arrêter le jeu.
- **La souris sur un nom** dit ce qu'il vaut. « Surveiller autre chose » garde sous les yeux ce que l'on veut, comme `entity().rotation.y`.
- **Une faute** arrête le jeu sur sa ligne, avant qu'il ne finisse : on voit donc d'où elle vient.
- **Une boucle sans fin** se retrouve avec « Voir où il en est ».
- On peut continuer d'écrire pendant ce temps : les points et l'arrêt suivent leurs lignes.

| | |
|---|---|
| F9 | mettre un point ici, ou l'enlever |
| F5, Maj + F5 | reprendre le jeu, l'arrêter |
| F10 | la ligne suivante |
| F11, Maj + F11 | entrer dans ce qu'appelle cette ligne, en sortir |

Dès qu'il y a un point, F5 lance le jeu ainsi ; sans point, « Projet, Jouer pas à pas ». Le jeu va aussi vite que d'habitude : 7,6 ms par image au lieu de 7,5 dans `samples/premiere-salle`.

Ce que l'on n'a pas enregistré se retrouve aussi à la prochaine ouverture. Qui préfère VS Code l'y ouvre par un clic droit sur le fichier, « Ouvrir dans un autre éditeur ».

## Écrire un jeu

Un jeu est un projet Gallop ordinaire. Un objet est vide ; on lui ajoute des composants, ceux du moteur ou les siens :

```gallop
import engine;

// Tourne sur lui-même, comme une toupie.
class Spin extends Component {
    var speed: double = 90;                 // en degrés par seconde

    override method update(seconds: double) {
        entity().rotation.y += speed * seconds;
    }
}
```

`import engine;` donne tout ce dont un jeu se sert : le monde, les composants, les murs et le joueur, les touches, de quoi écrire à l'écran, et du paquet [`maths`](https://gallop-packages.darklash.fr/maths), les vecteurs, les rotations,
le mouvement et le bruit. Un nom déjà pris par le jeu reste joignable : `engine.Shape`.

C'est tout : « Nouveau script... », dans le panneau d'un objet, écrit ce fichier et le donne aussitôt à cet objet. L'éditeur trouve la classe, montre `speed` parmi les réglages, avec son commentaire pour explication, et l'enregistre dans la scène. Il écrit pour cela `components.gp`, à ne pas changer.

| Composant | |
|---|---|
| `Shape` | ce que l'on voit : un cube, une boule, un cylindre, un cône ou un sol, sa couleur, sa matière, une image collée dessus |
| `Model` | un fichier 3D, `.glb`, `.gltf` ou `.obj`, et son animation |
| `Light` | une lumière qui éclaire tout autour, ou un projecteur : sa force, sa couleur, son faisceau, sa portée, et si elle fait de l'ombre |
| `Collider` | ce qui arrête les autres : un mur, un sol, une porte que le jeu déplace |
| `RigidBody` | ce qui tombe, roule, s'empile et se pousse |
| `WheelCollider` | une roue et sa suspension, sous un `RigidBody` |
| `VehicleController` | le volant, l'accélérateur et les freins d'une voiture |
| `Trigger` | un endroit qui n'arrête rien, mais sait qui y entre et qui en sort |
| `Camera` | la caméra |
| `AudioSource` | un son que l'on entend de là : une rivière, une radio, la musique |
| `ParticleSystem` | du feu, de la fumée, des étincelles, de la pluie, une explosion |
| `CharacterController` | marcher, courir, sauter, regarder autour de soi, monter un escalier, pousser une caisse |
| `Label`, `Counter`, `Timer` | à l'écran : un texte, un score, un chronomètre |
| `Button`, `Menu`, `Panel` | à l'écran : un bouton, un menu qui met le jeu en pause, un panneau qui range ce qu'il porte |
| `CheckBox`, `Slider`, `Dropdown`, `TextField` | à l'écran : une case, un curseur, une liste de choix, un champ à écrire, dont le choix du joueur est gardé |
| `Picture`, `ProgressBar`, `Widget` | à l'écran : une image, une barre de vie, un groupe |

Un composant connaît son objet par `entity()`, le monde par `world()` : `world().every<Coin>()` rend toutes les pièces, `world().find("Porte")` un objet par son nom, `world().instantiate("objets/piece.prefab", place)` pose un exemplaire d'un modèle,
`world().loadScene("scenes/niveau 2.scene")` passe à une autre scène, `world().restart()` recommence celle-ci, `world().quit()` ferme le jeu, et `say("...")` écrit au journal. `start()` vient une fois, avant la première image ; `update(seconds)` à chaque pas ; `paint(hud)` écrit par-dessus la 3D. `after(2, () => { ... })` fait quelque chose dans deux secondes, si l'objet est encore là. [Un exemple](samples/premiere-salle/pieces.gp) montre des pièces à ramasser et un score, [l'autre](samples/chamboule-tout/stand.gp) tout ce qui suit.

`gallop run`, dans le dossier du jeu, le lance sans l'éditeur, et `gallop build` en fait un programme. `gallop run main.gp --photo vue.png` en fait une image, `--mesure` donne sa vitesse, et le chemin d'une scène commence par elle.

### Qui vient de Godot ou de Unity

| Godot | Unity | Gallop Engine |
|---|---|---|
| un nœud | un GameObject | un **objet**, `Entity` : un nom, une place, et ce qu'il porte |
| le type d'un nœud, et son script | des composants | des **composants**, autant que l'on veut par objet : ceux du moteur, et ceux du jeu |
| un script sur la racine d'une scène | un objet vide, « GameManager » | un composant sur **la scène elle-même** |
| une scène dans une scène | un prefab | un **modèle** (`.prefab`), ou une scène dans une autre |
| un signal | un `UnityEvent` | un **signal**, `Signal`, branché dans l'éditeur ou par `connect` |
| `@export` | un champ `public` | un champ ordinaire, `var` : il se règle tout seul dans l'éditeur |
| `_ready`, `_process` | `Start`, `Update` | `start`, `update` |
| un fichier dans `user://` | `PlayerPrefs`, `persistentDataPath` | `world().saves` : voir [la partie du joueur](#garder-la-partie-du-joueur) |
| `project.godot` | Project Settings | `projet.blocks` |

### Un script pour toute la scène

Les règles d'une partie, sa musique ou son chronomètre ne sont à aucun objet en particulier. Un clic sur la ligne « Scène », en haut de la liste, puis « Ajouter un script » : le composant est alors à la scène elle-même. Il se règle, envoie et reçoit
des signaux comme les autres ; il commence avant eux, et s'en va avec la scène.

```gallop
import engine;

// Les règles de la partie.
class Rules extends Component {
    var goal: int = 5;                      // de 1 à 20 : combien de buts pour gagner
    let won: Signal = Signal { };
    private var count: int = 0;

    method score() {
        count++;
        if (count == goal) { won.send(); }
    }
}
```

De n'importe où, `world().scene().get<Rules>()` le retrouve. Dans une scène posée dans une autre, il est porté par l'objet qui la tient.

### Un écran d'options

« + », « Élément d'écran... », « Écran d'options » en pose un tout prêt : le volume, le plein écran, le lissage des bords, les ombres et le nombre d'images par seconde. Il marche sans une ligne de code. S'il y a déjà un menu, comme celui de pause, un bouton « Options » s'y ajoute
pour l'ouvrir.

![Les options de l'exemple « conduite », en plein jeu, avec la liste des ombres ouverte](docs/images/options.png)

On en retire, on en change l'ordre, et l'on y ajoute les siennes. Il y a quatre éléments : une case, un curseur, une liste de choix et un champ à écrire. À la souris, au clavier ou à la manette, sauf le champ, qui demande un clavier.

- **« Règle »** : il change le jeu lui-même, aussitôt. Il part de ce que disent les réglages du projet.
- **« Gardé sous »** : un choix propre au jeu, sous le nom que l'on veut, comme une difficulté ou le nom d'un pilote.
- **« S'il change »** : un signal, à brancher sur une méthode. Il part à chaque changement, et au début du jeu si le joueur avait déjà choisi. Dans `samples/conduite`, le curseur « Recul de la caméra » appelle ainsi `moveBack(meters: double)`.

**Le joueur retrouve ses choix la fois d'après**, même dans une nouvelle version du jeu : ils sont avec ses parties. Ce qu'il n'a pas touché continue de suivre le projet.

Un choix se relit de n'importe quelle scène, et un réglage se change aussi par le code :

```gallop
import engine;

class Race extends Component {
    override method start() {
        let level = world().options().load<int>("difficulté") ?? 1;     // une liste garde le rang de la ligne : la première est 0
        let pilot = world().options().load<string>("pilote") ?? "Sans nom";
        say("${pilot}, niveau ${level}");
    }
    method light() {
        world().graphics.shadows = ShadowQuality.Low;                   // dès l'image suivante
        world().keepSetting(GameSetting.Shadows);                       // et les prochaines fois
    }
}
```

Une liste garde un rang : une ligne ajoutée plus tard se met donc à la fin. Dans l'éditeur, « Plein écran » se coche et se garde, mais ne se voit que dans la fenêtre du jeu. « Effacer les parties d'essai » oublie aussi les options que l'on a essayées.

### Relier les objets

Un composant désigne un objet, ou le composant d'un autre, par un champ ordinaire ; et il dit ce qui lui arrive par un **signal**, sans savoir qui l'écoute :

```gallop
import engine;

class Door extends Component {
    let opened: Signal = Signal { };

    method open() {
        entity().rotation.y = 90;
        opened.send();
    }
}

class Alarm extends Component {
    var door: Door? = null;                 // celle qu'elle surveille

    override method start() { door?.opened.connect(() => ring()); }

    method ring() { playSound("sons/alarme.ogg"); }
}
```

`door` se choisit dans l'éditeur, parmi les objets qui ont une `Door`. Il vaut `null` tant que l'on n'a rien choisi, et le redevient si la porte s'en va : le `?` oblige à y penser. `Entity?` désigne n'importe quel objet, et `Door[]` ou
`Entity[]` plusieurs. Ces champs s'écrivent tels quels dans le composant, et non dans une struct qu'il contiendrait.

**Un signal se branche aussi sans code.** À côté de `opened`, dans les réglages, un clic sur « + » montre tout ce que savent faire les objets de la scène : chaque méthode qui ne rend rien et ne reçoit rien, comme `Alarm.ring`. L'alarme
ci-dessus n'a alors plus besoin ni de `door`, ni de `start`.

![Le score du chamboule-tout : il désigne le joueur, et sa victoire fait jouer la fanfare](docs/images/signaux.png)

| | |
|---|---|
| `Signal { }` | `opened.connect(() => ...)`, `opened.send()` |
| `SignalOf<int> { }` | il apporte une valeur : `scored.connect(points => ...)`, `scored.send(3)`. L'éditeur propose alors aussi les méthodes qui la reçoivent |
| `opened.disconnect(this)` | ne plus écouter. Un composant qui s'en va le fait tout seul |
| `Trigger` | `entered` et `exited` apportent l'objet qui entre ou qui sort |
| `AudioSource` | sait `play` et `stop` : une porte fait sonner une cloche sans une ligne de code |
| `ParticleSystem` | sait `play`, `stop` et `emit`, et envoie `finished` quand la dernière particule a disparu |

### Les scènes

Une scène est un fichier `.scene`, un modèle un `.prefab`. Ce n'est pas du JSON, mais une écriture à nous, courte, qui se relit, se corrige à la main et se compare dans git :

```
scene 1

sky {
    sunHeight = 7
    ambient = 0.55
}

entity 2 "Comptoir" {
    position = 0, 0.5, 0
    scale = 5.4, 1, 0.5

    Shape {
        color = #96663E
        roughness = 0.8
    }
    Collider { }
}

copy 33 "objets/boite.prefab" {
    name = "Boîte"
    position = -0.18, 1.21, -5

    change "Shape" { color = #ECE8E0 }
}
```

- **Seul ce que vous avez réglé est écrit.** Le reste suit la classe du composant : si vous y changez une valeur de départ, tous les objets qui ne l'ont pas réglée à part la suivent.
- **Un exemplaire d'un modèle** (`copy`) ne dit que ce qu'il a de différent : `change` pour un composant du modèle, `piece` pour un objet qu'il porte. Une scène posée dans une autre s'écrit pareil : `copy 5 "scenes/tribune.scene"`.
- **Les composants de la scène** sont à côté de son ciel, hors de tout objet : `Rules { goal = 3 }`.
- **Un objet se désigne par son numéro** : `door { entity = 12 }`, et un signal garde ce qu'il appelle : `opened { calls = ["4 Alarm.ring"] }`. Une copie et un exemplaire d'un modèle désignent leurs propres objets.
- **Une faute se dit**, avec sa ligne : « ligne 12, Shape : « tiling » devrait être un double ».
- Une `//` commence un commentaire, que l'éditeur ne garde pas quand il enregistre.

Le paquet `blocks` lit et écrit ces fichiers, et un jeu peut s'en servir pour les siens : `gallop add blocks`. Pour la partie du joueur, il y a plus simple : voir [plus bas](#garder-la-partie-du-joueur).

### Ce qui tombe

Un `RigidBody` tombe et se pose, sans une ligne de code. Son contour est celui de la forme que l'on voit, ou une boîte autour d'un fichier 3D ; on peut en choisir un autre. S'il porte d'autres objets qui ont un `Collider`, le tout tombe d'un seul
morceau : une table et ses pieds. Un décor `.glb` immobile, avec un `Collider`, arrête par ses vrais triangles.

```gallop
import engine;

// Une mine : elle attend qu'on la touche, et souffle tout ce qui est à moins de quatre mètres.
class Mine extends Component {
    override method touched(other: Entity) {
        let middle = entity().worldPosition();
        for (let e in world().near(middle, 4)) {
            if (let body = e.get<RigidBody>()) { body.push(e.worldPosition().minus(middle).unit().times(9)); }
        }
        entity().remove();
    }
}
```

- **`touched(other)` et `left(other)`** disent à chacun des deux qui le touche, une fois au début et une fois à la fin. Il faut que l'un des deux bouge. Même un choc trop rapide pour durer une image s'entend.
- **`world().raycast(place, way)`** rend le premier objet que rencontre un rayon, en quel point et à quelle distance ; **`world().near(place, 4)`**, ceux qui tombent ou qui arrêtent, à moins de quatre mètres.
- **`body.push(way)`** lui ajoute de la vitesse, et `body.push(way, at)` le frappe à un endroit : il tourne aussi. `velocity`, `angularVelocity`, `mass`, `bounce`, `friction` se règlent dans l'éditeur ou pendant le jeu.
- **Ce que le jeu déplace** emmène ce qu'il porte et pousse ce qu'il touche : un ascenseur, une porte, un tapis roulant.
- **Ce qui ne bouge plus s'endort**, et ne coûte plus rien jusqu'à ce qu'on y touche.

- **Ce qui va très vite** ne traverse ni un mur, ni un sol, ni une porte : un ballon lancé à 300 mètres par seconde dans une pièce aux murs de 5 centimètres y reste. Un petit objet aussi rapide peut encore passer à travers un autre
  que l'on peut pousser, comme une caisse.

La physique est écrite en Gallop, dans `physics/`, sans aucune bibliothèque. Il n'y a pas encore de charnières ni de cordes.

### Les voitures

« Objet, Ajouter..., Voiture » en pose une qui roule tout de suite : une carrosserie, un habitacle et quatre roues. On la conduit au clavier, avec ZQSD ou les flèches, et Espace pour le frein à main ; ou à la manette, avec les gâchettes et le manche gauche.

![Une voiture qui s'envole d'un tremplin, dans l'éditeur, à 80 kilomètres à l'heure](docs/images/voiture.png)

Une voiture est un `RigidBody` qui porte des objets munis d'un `WheelCollider`. Chacun se place là où la roue se tient quand la voiture est posée ; le moteur la fait ensuite monter, descendre, tourner et braquer. Il en faut quatre pour une
voiture, mais trois ou six marchent aussi. `samples/conduite` a un tremplin, un pont, des bosses, un turbo, et un gros ballon à pousser dans un but.

```gallop
import engine;

// Le bruit du moteur, et la fumée des pneus.
class CarEffects extends Component {
    var motor: AudioSource? = null;
    var smoke: ParticleSystem? = null;

    override method update(seconds: double) {
        let car = entity().get<VehicleController>() ?? return;
        motor?.pitch = 0.5 + 1.7 * car.engineSpeed();
        for (let wheel in car.wheels()) {
            if (wheel.slip() > 3) { smoke?.emit(1, wheel.entity().worldPosition()); }
        }
    }
}
```

- **`VehicleController`** : `maxSpeed`, `acceleration`, `braking`, `steerAngle`. Sans `hasTractionControl`, les roues patinent et se bloquent. Sans `usesInput`, c'est le jeu qui conduit, par `throttle`, `steering` et `handbrake`.
- **`downforce`**, dans le `VehicleController`, la plaque contre ce sur quoi elle roule : avec 25, elle monte aux murs et passe au plafond. Elle n'y tient que lancée, à partir du quart de sa vitesse : plus lente, elle retombe. Il lui faut des
  courbes assez larges, des suspensions un peu raides, et des murs dont le `bounce` est à 0. `samples/stade` montre tous ces réglages.
- **`WheelCollider`** : ce que la suspension a de course, de raideur et d'amorti, et ce que le pneu accroche. Une roue dit si elle touche (`isGrounded()`), sur quoi (`ground()`), ce qu'elle porte (`load()`) et de combien elle glisse (`slip()`).
- **`engineSpeed()`** dit de 0 à 1 à quel régime tourne le moteur, et `gear()` la vitesse que la boîte a passée. Il monte, retombe à chaque vitesse, et remonte : il n'y a plus qu'à le donner à la hauteur d'un son.
- **`centerOfMass`**, dans le `RigidBody`, descend le poids de la voiture : plus il est bas, moins elle se renverse.
- **Une voiture garée** ne glisse pas, même sur une pente de 30 degrés, et s'endort comme le reste.

#### Le stade, un vrai jeu

![La voiture grimpe au mur du stade à 103 kilomètres à l'heure, et la caméra garde le ballon en vue](docs/images/stade.png)

`samples/stade` est une première partie dans l'esprit de Rocket League, seul à l'entraînement : trois minutes, une voiture, un ballon, deux buts, et un stade où l'on roule partout, murs et plafond compris.

| | Clavier et souris | Manette |
|---|---|---|
| Rouler, freiner, tourner | ZQSD ou les flèches | gâchettes et manche gauche |
| Turbo | Majuscule ou clic gauche | B |
| Frein à main | Espace | X |
| Regarder le ballon, ou devant soi | C | Y |
| Recommencer, pause | R, Échap | Back, Start |

Son code tient en quatre fichiers courts : `voiture.gp`, `ballon.gp`, `camera.gp` et `partie.gp`. Le stade lui-même est bâti par un programme, `batir.gp` : changez-y une mesure, puis `gallop run batir.gp` dans ce dossier refait ses modèles,
qui servent aussi aux chocs. C'est un bon point de départ pour un autre terrain.

### Les particules

« + », « Particules... » pose un feu, une fumée, des étincelles, une explosion, des confettis, de la pluie ou de la neige. **Ils brûlent tout de suite dans la scène**, et suivent chaque réglage pendant qu'on le tire. Ce qui ne part qu'une fois,
comme une explosion, se montre quand on le choisit, et recommence.

![Un but dans l'exemple « conduite » : le ballon explose, la voiture est repoussée](docs/images/particules.png)

```gallop
import engine;

// Un baril : au moindre choc, il laisse une explosion à sa place.
class Barrel extends Component {
    override method touched(other: Entity) {
        world().instantiate("objets/explosion.prefab", entity().worldPosition());
        entity().remove();
    }
}
```

- **Elles partent vers le haut de l'objet** : on le tourne pour les diriger. `rate` en fait naître tant par seconde, `burst` tant d'un coup, et `spread` les écarte.
- **`emission`** les fait briller, et déborder comme un feu. À 0, c'est la scène qui les éclaire : une fumée est claire au soleil, sombre à l'ombre, et rougit près d'une lampe rouge.
- **Elles se fondent** dans le sol et les murs qu'elles touchent, sans trait. Elles ne rebondissent pas dessus.
- **Une explosion** en est souvent plusieurs, portées l'une par l'autre : l'éclair, les éclats, la fumée. `play()` les lance ensemble ; avec `removesEntity`, l'objet s'en va quand la dernière a disparu.
- **Derrière un objet rapide**, la traînée n'a pas de trous, quelle que soit sa vitesse. `inheritVelocity` leur donne son élan, `followsEntity` les garde avec lui.

La carte graphique calcule seule où est chacune, à partir de sa naissance : 100 000 étincelles prennent 1,2 ms par image.

### Les écrans

« + », « Élément d'écran... » pose un texte, un bouton, un compteur, un chronomètre, une barre, une image, un panneau, une case, un curseur, une liste ou un champ à écrire ; et, tout faits, un menu de pause et un [écran d'options](#un-écran-doptions). Dès qu'on en choisit un, la scène laisse la place à **ce que verra le joueur** : on y
déplace et on y agrandit les éléments à la souris. Un clic à côté revient à la scène.

![Le menu de pause de l'exemple « conduite », posé par-dessus ce que voit le joueur](docs/images/ecrans.png)

- **Chacun s'accroche** à un coin, à un bord ou au milieu de ce qui le porte, et y reste quelle que soit la fenêtre. L'écran compte toujours au moins 1280 sur 720 : plus la fenêtre est grande, plus tout s'agrandit.
- **Un panneau ou un menu range ce qu'il porte**, de haut en bas ou côte à côte. L'ordre est celui de la liste des objets.
- **Un menu** s'ouvre et se ferme par une commande, « Pause » : Échap, P, ou Start à la manette. Le jeu s'arrête tant qu'il est ouvert, avec les sons du monde ; la musique continue. Sans commande, c'est un signal qui l'ouvre.
- **Un bouton** reprend le jeu, recommence, ouvre une autre scène ou quitte, sans une ligne de code ; et son signal `clicked` se branche sur tout le reste. On le choisit à la souris, au clavier ou à la manette.
- **Tout se branche** : un but envoie `scored`, et le compteur sait `add` ; le chronomètre envoie `finished`, et le menu de fin sait `open`. C'est ainsi que se joue `samples/conduite` : deux minutes pour pousser le ballon dans le but.

La souris se libère toute seule quand il y a un bouton à cliquer, et revient au jeu ensuite. Un menu prend Échap ; sans menu, Échap rend la souris, puis ferme le jeu. `world().isPaused = true` met aussi le jeu en pause : `update` ne vient plus, mais
`updatePaused` à sa place.

Un jeu peut écrire son propre élément. Il se place dans l'éditeur comme les autres, qui n'en montre que le contour :

```gallop
import engine;

// Un viseur, au milieu de l'écran.
class Crosshair extends Widget {
    var color: Color = Color.White;

    override method paint(hud: Hud) {
        let r = rect();
        hud.box(r.x, r.y + r.height / 2 - 1, r.width, 2, 1, color);
        hud.box(r.x + r.width / 2 - 1, r.y, 2, r.height, 1, color);
    }
}
```

### Garder la partie du joueur

```gallop
import engine;

struct Progress { level: int = 1; coins: int = 0; }

class Player extends Component {
    private var progress: Progress = Progress { };

    override method start() { progress = world().saves.load<Progress>("partie") ?? Progress { }; }
    method win(coins: int) { progress.coins += coins; }
    override method beforeQuit() { world().saves.save("partie", progress); }
}
```

`save` garde une valeur sous un nom : un nombre, une liste, un `enum`, une `struct` entière. `load` la rend, ou `null` s'il n'y a rien. `names()` les énumère, `date("partie")` dit quand, `delete("partie")` l'efface : de quoi faire un écran « Charger une partie ». Le nom peut
venir du joueur, quoi qu'il y écrive.

**Une nouvelle version du jeu la retrouve.** Elle n'est pas à côté du jeu, mais chez le joueur : dans `%APPDATA%/Gallop Engine/` sous Windows, et `~/.local/share/Gallop Engine/` sous Linux. Un champ ajouté depuis prend sa valeur de départ : il faut donc en donner une à chacun.
Le jeu peut aussi changer de nom : son premier export choisit le dossier des parties, et le note dans les réglages du projet.

**Rien ne se perd en silence.** Une coupure de courant pendant l'écriture laisse la partie d'avant. Ce que le jeu ne sait pas lire reste dans un fichier à part, et le journal dit pourquoi.

`beforeQuit` vient quand le jeu se ferme, par sa croix, par son menu, ou parce que l'on arrête l'essai dans l'éditeur ; pas s'il s'arrête sur une faute, ni pas à pas. Ce qui compte vraiment s'enregistre donc aussi en jouant, à chaque niveau par exemple.

Pendant que l'on fait le jeu, ses parties restent dans son projet, dans `.engine/saves`, sans se mêler à celles du jeu fini. « Projet, Voir les parties d'essai » les montre : c'est du texte. « Effacer les parties d'essai » les met à la corbeille, pour recommencer comme un nouveau
joueur. `samples/conduite` garde ainsi son record.

### Les commandes

Un jeu demande une commande, et non une touche : `input().isDown("Sauter")` tant qu'on la tient, `input().wasPressed("Sauter")` au moment où l'on appuie. Le même code marche au clavier, à la souris et à la manette.

![La fenêtre « Commandes du jeu » : chaque commande, et les touches, boutons et manches qui la donnent](docs/images/commandes.png)

« Projet, Commandes du jeu... » les montre et les change : on clique sur +, puis on appuie sur ce que l'on veut. Elles se gardent dans `commandes.blocks`. Avancer, reculer, sauter, courir et regarder y sont déjà, et `CharacterController` s'en sert, comme « Pause », « Valider » et « Retour », pour les menus ; le
jeu ajoute les siennes, comme « Lancer ». Une commande qui n'existe pas arrête le jeu, en disant lesquelles existent.

`input().strength("Avancer")` dit de combien, de 0 à 1 : un manche à moitié poussé fait marcher deux fois moins vite. Les touches se retiennent par leur place : ce qui est « W » sur un clavier américain est « Z » sur un clavier français, au
même endroit.

### Les sons

```gallop
playSound("sons/boite.ogg");                        // de là où est l'objet, une fois
playSound("sons/boite.ogg", 0.5);                   // deux fois moins fort
playSound("sons/boite.ogg", 1, 30, 1.4);            // jusqu'à 30 mètres, et plus aigu
world().playSound("sons/gagne.ogg");                // partout pareil
entity().get<AudioSource>()?.stop();
```

Un son s'entend du côté où il est, et de moins en moins fort en s'éloignant ; ce sont les oreilles de la `Camera`. Ce qui dure est une `AudioSource`, posée dans la scène : son volume, sa hauteur, jusqu'où il porte, et s'il recommence. À 0 mètre, sa
portée est partout : une musique. « Projet, Jouer sans le son » le coupe dans l'éditeur, et un bouton, à côté du nom d'un son, le fait écouter sans jouer.

**La hauteur d'un son se règle**, même pendant qu'il joue : `pitch` vaut 1, ou 2 pour une octave de plus. Un peu de hasard, `0.9 + 0.2 * random()`, et dix chocs de suite ne se ressemblent plus. Et ce qui passe vite s'entend comme en vrai, plus
aigu en arrivant et plus grave en s'éloignant ; `dopplerLevel` règle de combien, et 0 l'enlève.

Il lit les `.wav` et les `.ogg`. Le lecteur de `.ogg` est écrit en Gallop, comme le reste : une minute se décode en 0,1 s, au fur et à mesure.

## Donner son jeu

« Projet, Exporter le jeu... » prépare un dossier à donner. Celui qui le reçoit le range où il veut et lance le programme : il n'a rien à installer.

![La fenêtre « Exporter le jeu » : le nom, l'icône et la première scène, l'archive, et ce qui a été fait](docs/images/export.png)

```
export/Conduite 1.0.zip             le même dossier, à envoyer
export/Conduite/Conduite.exe        le jeu, avec son icône, son nom et sa version : ceux des réglages du projet
export/Conduite/SDL3.dll            sous Windows
export/Conduite/data/               ses scènes, ses modèles, ses images, ses sons, et tout autre fichier du projet
```

Son code n'y est pas, et les scènes et les modèles sont en binaire, presque deux fois plus courts que leur texte. L'export lance ensuite le jeu une fois, sans le montrer, et dit s'il démarre et s'il lui manque un fichier. Chez le joueur, un jeu qui ne peut
pas commencer le dit dans une petite fenêtre.

- **Les chemins ne changent pas.** Le jeu livré se place dans `data/` en partant : `world().loadScene("scenes/fin.scene")` et `readFile("textes/aide.txt")` marchent comme dans le projet, d'où qu'on le lance.
- **Une nouvelle version** remplace tout le dossier, `data/` compris. Les parties du joueur n'y sont pas : elles restent, tant que le jeu les garde par [`world().saves`](#garder-la-partie-du-joueur) et non par `writeFile`.
- **Windows se méfie d'un programme qui n'est pas signé** : il peut dire « Windows a protégé votre ordinateur ». Il faut cliquer sur « Informations complémentaires », puis sur « Exécuter quand même ». Une signature s'achète.
- **Chaque système fait le jeu pour lui** : sous Windows, pour Windows ; sous Linux, pour Linux. Là, ce n'est pas encore essayé.

Sans ouvrir de fenêtre : `gallop run -- --export ~/Jeux/labyrinthe`, depuis le dossier du moteur.

## Sous Windows

Tout se fait pareil, sans rien installer de plus : `SDL3.dll`, dont le moteur se sert, est ici, et chaque nouveau jeu en reçoit une copie.

Un jeu peut aussi se faire pour Windows depuis Linux : `gallop build --windows main.gp`. Il faut alors donner avec lui `SDL3.dll`, et tous ses fichiers dans un dossier `data`. Le jeu d'exemple y dessine exactement la même
image. Essayé le 1er janvier 2027 sur un vrai Windows 11, avec une GeForce RTX 5070 Ti : tous les essais passent, et le chamboule-tout demande moins d'une milliseconde par image.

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

Il faut 16 ms pour 60 images par seconde. Créer 100 000 objets prend 21 ms, et relire une scène de 10 000, 68 ms.

Et une ville de 2 000 formes, avec le soleil et ses ombres :

| Lampes, ombres comprises | Une image |
|---:|---:|
| aucune | 11 ms |
| 10 | 14 ms |
| 50 | 17 ms |
| 200 | 22 ms |
| 1 000, la nuit | 53 ms |

`gallop run benchmarks/images.gp` et `gallop run benchmarks/world.gp` refont ces mesures, sauf celles de la ville.

Et la physique, pour des caisses, des boules, des tubes et des cônes jetés en tas, pendant qu'ils tombent et roulent les uns sur les autres :

| Objets en tas | Un pas, en moyenne | Le pire |
|---:|---:|---:|
| 250 | 1,5 ms | 4 ms |
| 500 | 3,6 ms | 7 ms |
| 1 000 | 10 ms | 17 ms |
| 2 000 | 28 ms | 48 ms |

Une fois posés, ils ne coûtent presque plus rien : une pyramide de 210 caisses prend 0,3 ms par pas en se posant, puis 0,02. Un seul cœur du processeur calcule tout. C'est `benchmarks/physics.gp`.

Une voiture qui roule coûte 0,01 ms par pas, et 100 voitures 1,5 ms. Ces deux mesures viennent d'un autre PC, plus rapide : 1 000 objets en tas y prennent 6,8 ms.

Les sons placés dans la scène coûtent 0,2 ms par image pour 10 à la fois, 0,4 pour 50 et 1,5 pour 200 : c'est `benchmarks/sounds.gp`.

1 000 particules ajoutent 0,03 ms par image, 10 000 0,1 ms, et 100 000 1,2 ms, ou 1,6 pour de la fumée, sur ce même PC plus rapide : c'est `benchmarks/particles.gp`.

Un écran de 100 éléments ajoute 0,1 ms par image, et de 1 000, 0,6 ms, sur ce même PC plus rapide.

Le stade de `samples/stade`, 28 000 triangles avec ses ombres et ses lampes, prend 1 ms par image, toujours sur ce PC plus rapide.

Dans l'éditeur, en 1440 × 860 et sur ce même PC, un jeu neuf se montre en 1 ms par image, avec 1 000 formes en 1,2 ms, et avec 5 000 en 2 ms ; en jouant, 2,4, 2,5 et 3,5 ms. Quand un jeu prend plus de temps, l'éditeur garde le sien : il
montre l'image d'avant en attendant la suivante. `gallop run benchmarks/editor.gp` refait ces mesures. Un code prend 0,8 ms par image, et 1 ms quand on y tape, qu'il ait 50 lignes ou 10 000 : c'est `benchmarks/code.gp`.

Un jeu se construit en 0,8 s quand le portable est branché. Sur batterie, il lui faut 1,1 s, et 1,7 s pour l'éditeur.

## Les fichiers

À la racine, un fichier par partie du moteur : ce qu'un jeu importe. Dans les dossiers, ce qui la fait marcher. **Chacune ne se sert que de celles qui la précèdent** dans ce tableau, et un essai y veille.

| | |
|---|---|
| `core.gp` | vecteurs, angles, places, caméra |
| `platform/` | la fenêtre, le clavier, la souris, les manettes et le son, par SDL3 ; les commandes d'un jeu (`controls.gp`) ; une ligne que l'on écrit (`line.gp`), et ce que l'on copie (`clipboard.gp`) ; un autre programme à qui parler (`partner.gp`), et de la mémoire à partager avec lui (`shared.gp`) ; ce qui change d'un système à l'autre (`system.gp`), et où un jeu livré trouve ses fichiers (`shipped.gp`) |
| `animation/` | les os et les mouvements d'un personnage |
| `asset/` | les images et les modèles : `.glb`, `.gltf`, `.obj`, et les formes simples ; les sons, `.wav` et `.ogg` (`vorbis.gp`) ; les scènes en binaire d'un jeu livré (`packed.gp`) |
| `render/` | ce qu'une image doit montrer (`frame.gp`), et le dessin à plat (`front.gp`) |
| `render/vulkan/` | comment la carte graphique le dessine : la seule partie qui parle Vulkan |
| `ui.gp` | ce qu'un jeu dessine lui-même par-dessus la 3D |
| `settings.gp` | les réglages d'un projet : `projet.blocks` |
| `saves.gp` | les parties du joueur, et tout ce qu'un jeu garde d'une fois à l'autre |
| `scene.gp`, `template.gp` | le monde, les objets, les composants, les scènes enregistrées ; les modèles, et ce qu'un exemplaire a de différent |
| `signals.gp`, `links.gp` | les signaux ; ce que le monde sait de chaque classe, et les objets qui se désignent par leur numéro |
| `physics.gp`, `physics/` | ce qui arrête, ce qui tombe et ce qui marche ; dans le dossier, les solides (`hull.gp`, `piece.gp`, `mesh.gp`), qui est près de qui (`tree.gp`), l'écart entre deux solides (`gap.gp`), où ils se touchent (`clash.gp`), et ce que cela change à leurs vitesses (`solver.gp`), le tout mené par `rigid.gp` |
| `vehicle.gp` | les roues et la conduite ; le calcul des suspensions et des pneus est dans `physics/wheel.gp` |
| `audio.gp` | ce que l'on entend, de quel côté, de combien et à quelle hauteur |
| `particles.gp` | le feu, la fumée, les étincelles : quand et d'où elles partent ; leur dessin est dans `shaders/specks.vert` |
| `widgets.gp`, `widgets/` | les écrans d'un jeu : textes, boutons, menus, compteurs ; ceux d'un écran d'options (`options.gp`) ; leur place, et ce que leur font la souris, le clavier et la manette (`desk.gp`) |
| `runtime.gp`, `runtime/` | un jeu dans sa fenêtre, une image après l'autre ; ou sans fenêtre, quand l'éditeur le fait tourner (`guest.gp`), et ce que les deux se disent (`link.gp`) |
| `editor/` | l'éditeur : un fichier par panneau (`things`, `inspector`, `files`, `journal`, `faults`, `meter`), leur rangement (`docks.gp`), ce que contient un onglet (`doc.gp`), les menus (`bar.gp`), les particules et les écrans tout prêts (`effects.gp`, `screens.gp`), la recherche (`search.gp`), les images des fichiers (`pictures.gp`), les commandes (`controls.gp`) et les réglages du projet (`options.gp`), le jeu que l'on donne (`export.gp`, sa fenêtre `shipping.gp`, son icône et son nom `stamp.gp`), l'écoute d'un son (`hearing.gp`), la vue 3D et ses poignées (`stage.gp`), l'écran du joueur (`overlay.gp`), le jeu que l'on essaie (`play.gp`), l'éditeur de code (`code/` : le texte, ses couleurs, ce que l'on y tape, la page, et le dialogue avec `gallop lsp`), son aspect (`look.gp`), et la création d'un jeu |
| `main.gp` | l'écran d'accueil |
| `benchmarks/` | de quoi mesurer sa vitesse, et refaire les images de l'éditeur que montre cette page (`photos.gp`) |
| `SDL3.dll` | SDL 3.4.16 pour Windows, faite depuis ses sources ; sa licence, zlib, permet de la donner avec un jeu |
| `editor/fonts/` | Inter et JetBrains Mono, libres sous la licence SIL OFL, jointe |
| `shaders/`, `samples/`, `tests/`, `docs/` | |

Vulkan et SDL3 viennent du paquet [`native`](https://gallop-packages.darklash.fr/native), et les archives du paquet [`zip`](https://gallop-packages.darklash.fr/zip), que Gallop télécharge tout seul. Un jeu terminé n'emporte rien de l'éditeur.

`gallop test` lance les 358 essais, en deux minutes et demie : des images dessinées puis relues, et un robot qui clique, tire, tape et écrit du code dans l'éditeur, le tout dans des fenêtres cachées. `./prepare.sh` prépare les shaders après un
changement ; il faut `glslc`.

La suite est dans [le plan](docs/plan.md). Ce que ce moteur révèle de Gallop, bugs compris, est dans [le journal](docs/journal-gallop.md).
