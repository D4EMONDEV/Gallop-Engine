# Ce que le moteur apprend sur Gallop

Chaque bug, manque ou gêne rencontré en écrivant le moteur est noté ici, avec de quoi le refaire. Rien n'est corrigé dans Gallop sans ton accord.

- **Bug** : Gallop se trompe.
- **Manque** : on ne peut pas le faire, ou seulement en contournant.
- **Gêne** : cela marche, mais c'est long à écrire ou lent.

Mesures du 30 décembre 2026, avec Gallop 0.3.0, sur l'ordinateur portable branché.

Les trois bugs ci-dessous sont **corrigés** depuis le soir du 30 décembre 2026, dans le Gallop installé sur cet ordinateur. La version 0.3.0 publiée, elle, les a encore : il faudra la suivante pour construire le moteur.

## Bugs

### 17. Le compilateur plante (le plus grave) : corrigé

```gallop
method(int) one<T>(x: T) { return 1; }
class World {
    method go() { println(one("a")); }
    method(int) every<T>() { return 1; }
}
method main() { World { }.go(); }
```

`gallop check` ne trouve rien, puis `gallop run` et `gallop build` s'arrêtent sur `compiler/m_program.gp:536`, « Cette valeur est null, et « ! » disait le contraire ».

- **Quand** : une classe a une méthode générique, et une de ses méthodes appelle une méthode générique écrite en dehors. `fromJson<Spin>(...)` en est une : c'est ainsi que je suis tombé dessus.
- **Pourquoi** : en arrivant à une méthode générique, le compilateur oubliait ce que demandaient les méthodes écrites avant elle dans le même type. Mettre `every` en premier suffisait à l'éviter,
  et une struct ou un enum plantaient de même. Un essai mélange maintenant l'ordre des méthodes de tous les programmes de test de Gallop.
- **Dans le moteur** : `World` appelle de nouveau `fromJson` directement. Les petites méthodes qui contournaient le bug (`readShape`, `readWorld`...) ont disparu.

### 18. `toJson` refuse une classe `abstract` qui n'a qu'un champ `weak` : corrigé

```gallop
abstract class Part { weak var owner: Part? = null; }
class Health extends Part { var hp: int = 3; }
method main() { let p: Part = Health { }; println(toJson(p)); }
```

Il répond que ses champs sont « tous « private » ». Sans le champ `weak`, la même classe s'écrit bien : `{"hp":3}`. Elle est acceptée maintenant, puisque ce sont les champs de la vraie classe qui
comptent. Un objet qui n'a que des champs `weak` s'écrit `{}`.

### 1. Deux messages d'erreur se renvoient l'un à l'autre : corrigé

```gallop
struct Part { life: double = 1; }
method main() {
    let ps = [Part { }; 3];
    for (let p in ps) { p.life -= 1; }
}
```

Gallop répond « Solution : déclare-le avec « var » ». On écrit donc `for (var p in ps)`, et il répond « Solution : écris « for (let p in ...) » ». On tourne en rond.

Il répond maintenant : « Tu ne peux pas changer « p » : c'est une copie de l'élément. Solution : écris « for (let i, p in ps) », puis change « ps[i] ». »

## Manques

| | Ce qui manque | Pour le moteur | Contournement |
|---|---|---|---|
| 2 | `Window` ne laisse pas la carte graphique dessiner directement dedans : l'image de `scene` repasse par le processeur | 9 ms par image vide en 1280 × 720, 25,7 en 4K, sur 16 permises | **réglé** dans les paquets : `scene.front` dessine directement (5 ms, panneaux compris), `panels` ouvre la fenêtre |
| 3 | pas de manette | aucun jeu à la manette | **réglé** dans le moteur : SDL3, par le paquet `native`, et des commandes qui ont un nom (`platform/controls.gp`) |
| 4 | pas de souris capturée, et `mouseX` s'arrête au bord | pas de vue à la première personne | **réglé** dans le paquet `panels` : `screen.hold(true)` |
| 5 | `Key` ne connaît une touche que par sa lettre, pas par sa place, et confond le pavé numérique avec les chiffres | ZQSD et WASD demandent deux réglages | **réglé** dans le paquet `panels` : `Spot.Forward` |
| 6 | sons : `.wav` seulement, volume fixé au départ, ni gauche/droite, ni hauteur | musique lourde, pas de son placé dans l'espace | **réglé** dans le moteur : `audio.gp`, et un lecteur de `.ogg` écrit en Gallop |
| 7 | `fromJson` refuse un tableau d'objets de plusieurs classes (`Part[]`) | c'est la forme même d'une scène sauvée | ranger `{ kind, data }`, et donner au monde une fonction par classe : `world.know<Spin>("Spin")`, que l'éditeur écrit lui-même |
| 8 | un programme ne peut pas demander la liste des champs d'une classe, ni les cas d'un enum | un éditeur qui montre les réglages d'un objet | l'éditeur lit les sources du jeu (`guide.gp`, 150 lignes). Il y gagne les commentaires, qu'il montre en explication |
| 9 | une tâche reçoit toujours une copie | partager la physique entre les cœurs à chaque image : 1 ms pour envoyer 100 000 struct, 2 ms pour 100 000 objets, avant tout calcul | garder les tâches pour charger des fichiers ; gros calculs sur la carte |
| 16 | un programme pour Windows ne pouvait pas appeler de bibliothèque en C | le moteur restait sous Linux. `extern "libSDL3.so.0" or "SDL3.dll" { ... }` donne maintenant les deux noms — **corrigé** | aucun |
| 19 | un type générique ne se limite pas : `<T extends Component>` est refusé | `entity.add(12)` donne une erreur à l'intérieur du moteur, et non chez celui qui s'est trompé | aucun |
| 24 | une faute (place hors d'un tableau, `!` sur null...) arrête tout le programme, et ne se rattrape pas : c'est voulu | l'éditeur s'arrêtait avec le jeu | le jeu tourne dans son propre programme, et l'éditeur en montre l'image. Une boucle sans fin ne le bloque plus non plus — **réglé** dans le moteur |
| 25 | un programme ne sait pas dans quel dossier il est lui-même | le lanceur doit retrouver les sources du moteur | il retient ce dossier dans un fichier de réglages |
| 26 | `runProgram` ne rend que le code de fin, pas ce que le programme a écrit | montrer les erreurs de `gallop build` dans le journal | passer par `sh`, vers un fichier : `sh -c "gallop build ... > build.txt 2>&1"`. Et pour parler avec un programme pendant qu'il tourne, ce que demande le jeu dans l'éditeur, passer par SDL (`platform/partner.gp`, 120 lignes) |

## Gênes

| | | Mesure ou exemple |
|---|---|---|
| 10 | les calculs de vecteurs s'écrivent en méthodes | `pos.plus(speed.times(dt))`, là où l'on pense `pos + speed * dt` |
| 11 | la même ligne est plus lente que champ par champ | 0,40 ms contre 0,15 pour 100 000 struct |
| 12 | les images tournées par le processeur sont lentes | 1 000 images de 32 × 32 : 31 ms, contre 2,7 sans les tourner |
| 13 | pas de valeur par défaut pour un paramètre | `spawn(x, y, scale)` demande une seconde méthode |
| 14 | une struct ne peut pas remplir une interface | un composant est donc forcément une classe |
| 15 | pas de tableau de références `weak` | une petite classe `Link { weak var to: Node? = null; }` dans un tableau : essayé, marche ; une struct, elle, refuse `weak` |
| 20 | un constructeur ne peut pas en appeler un autre | les deux constructeurs de `Game` répètent quatre lignes |
| 21 | un import ne donne pas ce que le fichier importé importe | un jeu doit écrire `import engine; import screen; import world; import vectors;` — **corrigé**, voir 41 |
| 22 | un champ `weak` peut toujours être `null` | dans un composant, on écrit `entity().turn.y`, une méthode qui vérifie, au lieu de `entity.turn.y` |
| 23 | un objet ne sait pas dire le nom de sa classe | ce nom est écrit une fois, dans `world.know<Spin>("Spin")`, et l'éditeur s'en charge |
| 27 | `%` refuse les décimaux | ramener un angle entre 0 et 360 : `x - floor(x / 360) * 360` — **corrigé** |
| 28 | une constante ne peut pas être un dictionnaire | `let NAMES: string[string] = ["Box": "Cube"]` est refusé en dehors d'une méthode : il faut un `match` |
| 29 | une constante `let NOMS = ["a", "b"]` est un tableau de taille fixe, qu'une méthode qui attend `string[]` refuse | `choice(NOMS.copy())`. Le message donne la solution |
| 30 | une méthode nommée comme une de Gallop la cache dans toute sa classe | avec `method start()` dans `Editor`, `start(() => ...)` ne lance plus de tâche : « « start() » n'attend aucun argument ». Renommée `launch` |
| 31 | importer un paquet pour une seule exception amène tous ses noms | `import scene;` pour `SceneError` rend `Solid` ambigu ; le message le dit bien, et `engine.Solid` suffit |
| 32 | un type C mal recopié ne se voit pas | `private method(double) sqrtf(x: double);` au lieu de `float` : `sqrtf(9)` répond 9.0, sans un mot. J'y ai perdu du temps avec `SDL_GetWindowPixelDensity` |
| 37 | une bibliothèque qui plante emportait tout ce que le programme avait affiché, sans dire quelle fonction | `strlen(8)` : « Le programme s'est arrêté d'un coup », et l'affichage perdu. Il montre maintenant la fonction et sa ligne — **corrigé** |
| 38 | une classe dont on ne crée aucun objet restait dans le programme | le triangle de Vulkan pesait 1 182 Ko, et 211 après la correction — **corrigé** |
| 39 | un programme cherchait au départ toutes les fonctions annoncées, même jamais appelées | les 2 978 d'OpenGL pour en appeler 25 — **corrigé** |
| 40 | une fonction du C dont on n'a que l'adresse ne s'appelle pas | les 410 fonctions des extensions de Vulkan : lancer de rayons, messages de vérification. `extern find { ... }` les appelle maintenant, et `native` 1.1.0 les donne toutes — **corrigé** |
| 41 | un paquet ne pouvait pas montrer plusieurs fichiers par un seul `import`, ni ce qu'il prend dans un autre paquet | un composant écrivait `import engine.core;`, `import engine.scene;`, `import engine.ui;`, et le moteur gardait ses propres vecteurs, car un jeu n'aurait pas vu ceux de `maths`. Une ligne de `gallop.toml` suffit : `shows = ["scene", "maths.space"]`. Le moteur y a perdu 125 lignes, sans rien perdre en vitesse — **corrigé** |
| 42 | `indexOf` et `startsWith` partent toujours du début | pour lire un fichier, il faut couper le texte, donc le recopier |
| 43 | `char` ne sait pas s'il est une lettre ou un chiffre | `c >= 'a' && c <= 'z' \|\| ...`, réécrit dans chaque lecteur de fichier |
| 44 | un très gros paquet ralentit chaque construction | les 34 000 lignes de `native.vulkan` sont relues à chaque fois : l'éditeur se construit en 0,95 s, contre 0,7 avant, et y prend 218 Mo au lieu de 134 |
| 45 | un constructeur ne peut pas en appeler un autre de la même classe | `constructor(a: int) { this(a, false); }` donnait trois erreurs sans rapport. Gallop le dit maintenant, et propose une méthode `static` — message **corrigé** |
| 46 | `gallop publish` ne disait pas pourquoi un paquet restait sur l'ordinateur | sans fichier d'entrée du même nom, `native` n'allait pas au registre, et rien ne l'expliquait — **corrigé** |
| 47 | `gallop test`, dans un projet, donnait 0 aux champs `static` de certains fichiers | ceux que le premier fichier du projet n'importait pas : le test s'arrêtait sur une mémoire interdite. Trouvé en essayant `native` — **corrigé** |
| 48 | on ne peut pas ranger l'adresse d'une méthode dans une struct du C | Vulkan l'attend dans `pfnUserCallback`. `native` 1.1.0 l'obtient par un détour : `PFN_vkDebugUtilsMessengerCallbackEXT(hear)` |
| 49 | dans une classe, une méthode à elle cache toutes celles du projet qui portent le même nom | `along(1, 2.0)`, du fichier `core`, devient introuvable dès que la classe a un `along(ui, i)`. Pour celles de Gallop, comme `min`, le nombre d'arguments départage déjà. Désormais, il départage aussi celles du projet ; à nombre égal, comme ici, le message dit d'écrire `core.along` — **corrigé** |
| 51 | sous Windows, un programme à fenêtre lancé par un autre perdait ce qu'il écrivait dans un fichier | `jeu.exe 2> faute.txt` laissait le fichier vide, et l'éditeur revenait après une faute sans dire laquelle — **corrigé** |
| 52 | une fonction du C garde son nom dans le programme | celle que `native` cache et celle qu'il montre ne diffèrent parfois que par ce qu'elles rendent, comme `SDL_GetJoystickGUID` : il ajoute à la première un nombre que SDL ne regarde pas |
| 53 | un programme pour les deux systèmes ne peut pas appeler une fonction qui n'existe que sous l'un | tout ce qu'il appelle est cherché au départ. `native` passe donc par des fonctions que les deux ont, comme `memcpy` au lieu de `mempcpy`. Pour la mémoire partagée, qui n'a rien de commun d'un système à l'autre, `extern find { ... }` suffit : une fonction n'y est cherchée qu'au premier appel — **réglé** ainsi dans `platform/shared.gp` |
| 54 | on ne peut pas demander à un objet quelle est sa classe exacte | le monde garde une liste par sorte de composant ; il a fallu une interface cachée et une classe générique par liste, et essayer chaque composant avec chacune |
| 55 | `gallop debug --editor` n'attend qu'à une adresse que Gallop ne sait pas ouvrir | c'est une prise de fichier, faite pour VS Code. L'éditeur de code du moteur ne peut donc pas encore s'y joindre — **corrigé**, voir 66 |
| 56 | une variable qui s'appelle `new` ne peut pas être suivie de `is` | `let new = ...; if (new is Object) { }` : « « new » est de trop : le nom de la classe suffit. Solution : écris « is(...) » ». Gallop croit lire la création d'un objet d'une classe `is` ; partout ailleurs, `new` est un nom comme un autre — **corrigé** |
| 57 | `x ?? exit(0)` est refusé | « Cet appel ne renvoie aucune valeur. » `?? return`, `?? continue` et `?? throw` passent, alors que `exit` ne revient pas non plus ; il faut un `if` — **corrigé** |
| 60 | copier un tableau de struct ne copie pas les tableaux qui sont dans ces struct | `docks.copy()` : deux éditeurs partageaient la liste des panneaux de chaque côté, et fermer un panneau dans l'un le fermait dans l'autre. Rien ne le laisse voir ; il faut `docks.map(d => d with { panels: d.panels.copy() })` |
| 61 | `gallop run fichier.gp -- x` donne aussi « -- » au programme | tout ce qui suit le fichier est au programme, alors que `gallop run -- x` retire le sien. Le programme a cherché un dossier nommé « -- » — **corrigé** |
| 62 | un `pow` dont l'exposant est négatif n'arrête le programme que ce jour-là | `pow(10, floor(log10(pas)))` marche tant que le pas dépasse 1 : un essai l'a trouvé, sur un curseur qui va de 0 à 1. Le message est très bon ; `pow(10.0, ...)` suffit |
| 63 | chaque projet télécharge ses paquets, même ceux qu'un autre a déjà | un jeu neuf attendait le registre avant de se construire, et ne se construisait pas sans Internet. L'éditeur lui recopie ceux du moteur ; Gallop, lui, ne garde rien d'un projet à l'autre |
| 64 | la complétion proposait aussi ce qu'un paquet garde pour lui | dans un jeu, `ve` donnait `SavedDoc`, `leave`, `Server`, venus de l'éditeur. D'un paquet qui dit ce qu'il montre, par `shows`, elle ne propose plus que cela — **corrigé** |
| 65 | un nom inconnu était expliqué par un nom « private » d'un paquet | « Je ne connais pas la méthode « between » » ajoutait « ce nom est « private » dans packages/maths/noise.gp », un hasard, alors que le jeu avait la sienne dans un autre fichier — **corrigé** |
| 66 | `gallop debug` ne se laissait joindre que par une « socket unix » | un programme en Gallop, qui sait écouter sur un port, ne pouvait pas s'en servir ; et rien sous Windows — **corrigé** : `gallop debug --editor PORT`, sous les deux systèmes |
| 67 | le débogueur n'appelle aucune méthode | `entity().turn.y` ne se lit pas ; l'éditeur le traduit donc en `myEntity.rotation.y`, un champ qu'il connaît. Une méthode qui ne fait que rendre un champ pourrait se lire d'elle-même |
| 68 | deux tâches ne peuvent pas travailler sur les mêmes objets | chacune reçoit une copie de ce qu'on lui donne : c'est ce qui rend une tâche sûre. Mais la physique, où des centaines de chocs se calculent chacun de leur côté, ne peut donc pas se partager entre les cœurs : recopier le monde à chaque pas coûterait plus que le calcul |
| 69 | une struct ne se change pas sur place quand elle vient d'un `let` | `let size = skin.size; size.y = 0;` demande un `var`. C'est voulu, et le message le dit ; seulement noté parce que je m'y suis pris trois fois |
| 71 | le paquet `native` ne donnait ni `SDL_free`, ni `SDL_filesystem.h` | un son lu par `SDL_LoadWAV` se rend par `SDL_free`, que `platform/sound.gp` a d'abord déclaré lui-même. Ce qui écrit le paquet sautait « system.h », et « filesystem.h » finit pareil : onze fonctions manquaient — **corrigé** dans `native` 1.2.1 |
| 72 | tuer `gallop run` ne tuait pas le programme qu'il avait lancé | un essai arrêté par `timeout` laissait un jeu tourner, caché, jusqu'au redémarrage. Il s'arrête maintenant avec `gallop`, sous Linux puis sous Windows — **corrigé** |
| 73 | `gallop run` ne trouvait pas la DLL d'un paquet | `SDL3.dll` est à côté du moteur, et un jeu ne la trouvait pas, sauf si une autre traînait dans PATH. Un paquet peut maintenant apporter la sienne — **corrigé** |
| 74 | sous Windows, un programme à la mémoire abîmée s'arrêtait sans un mot | `gallop run` rendait 116. C'est ainsi que s'est montré le défaut du son à la fermeture ; il a fallu une image mémoire et `cdb` pour le trouver. Gallop dit maintenant pourquoi — **corrigé** |
| 75 | un objet ne devient un `Json` qu'en passant par un texte : `parseJson(toJson(x))` | `fromJson<T>(json)` existe, et pas l'inverse. Enregistrer une scène le fait pour chaque composant : 0,4 s pour 100 000 objets, dont une bonne part à écrire du texte pour le relire aussitôt | aucun : cela marche, en plus lent |
| 76 | dans un `Json`, le cas d'un enum et un texte sont la même chose | le paquet `blocks` ne peut pas savoir si `Box` est une forme ou un mot | un mot qui commence par une majuscule, sans espace ni accent, s'écrit sans guillemets ; les deux se relisent pareil |
| 77 | renommer un nom courant est lent : 21 s pour `Entity.place`, et 19 s pour trois `Hit.place` | Gallop réanalyse en entier, l'un après l'autre, chaque programme où le mot se trouve, essais et exemples compris, même s'il y désigne autre chose | aucun : 50 noms ont pris quatre minutes et demie |
| 79 | un champ `private` d'une classe interdit ce nom à toutes celles qui en héritent | `Component` avait un champ caché `owner` : un jeu qui écrivait `var owner: Entity?` recevait « Component, dont Bullet hérite, a déjà un champ « owner » », à propos d'un nom qu'il ne peut ni voir ni utiliser | le moteur donne à ses champs cachés des noms que personne ne prendra : `myEntity`, `amStarted` |
| 80 | un nom montré par un paquet est pris dans le jeu aussi, même quand le jeu déclare le sien | une classe `Link` ou une struct `Call` du jeu : « est déclaré dans a.gp et dans links.gp : je ne sais pas lequel choisir », à chaque emploi, dans le fichier même qui la déclare. Le moteur ne peut donc plus ajouter un nom sans risquer de casser un jeu ; avec les écrans, `Timer`, `Button`, `Counter`, `Menu` et `Panel` sont pris à leur tour | ne montrer que ce dont un jeu se sert : `signals.gp` est dans `shows`, `links.gp` non |
| 81 | une classe ne peut pas dire comment elle s'écrit en JSON | un composant qui en désigne un autre doit s'écrire `{ entity = 12 }`, et non avec tout ce que l'autre contient | vider ces champs le temps de `toJson`, puis les remettre ; et l'éditeur écrit, pour chaque classe, de quoi le faire |
| 82 | `fromJson` refuse toute classe qui a un constructeur, même sans paramètre | un signal s'écrit donc `Signal { }`, et non `Signal()` ; et `Entity` a perdu le sien, pour qu'un champ `Entity?` soit permis | aucun besoin de mieux : `X { }` va très bien |
| 83 | `Signal` et `Signal<T>` ne peuvent pas exister tous les deux | « Le type « Signal » existe déjà » | `Signal` et `SignalOf<T>` |
| 84 | rien ne peut être commun à tout le programme, sauf des constantes | un signal veut savoir quel composant est en train de s'y brancher, pour l'oublier quand il s'en va ; ni `var` ni objet hors d'une méthode | c'est le monde qui le sait, et le signal connaît le monde par celui qui l'envoie. C'est plus propre : deux mondes ne se mélangent pas |
| 85 | `a?[k]` n'existe pas, alors que `a?.b` existe | `p.ties()?["door"]` | `(p.ties() ?? [])["door"]` |
| 86 | `is` est refusé dans une méthode générique dès que son type est une classe dont personne n'hérite | `method seen<T>(...) { ... if (p is Widget(w)) ... }` se construit avec `T = Panel`, mais pas avec `T = Label` : « « is » n'a rien à distinguer : aucune classe n'hérite de « Label » ». La méthode est juste ; ici, la réponse est seulement connue d'avance. Et la même méthode cesserait de se construire le jour où l'on retire une classe ailleurs | passer par la classe de base : `let c: Component = p;`, puis `c is Widget(w)` |

### Messages d'erreur qui pourraient aider davantage

| | Ce que l'on écrit | Ce que répond Gallop |
|---|---|---|
| 33 | `"bonjour".slice(0, 3)` | « string » n'a pas de méthode « slice » ; rien sur `substring` — **corrigé** |
| 34 | `return t.sortBy(x => x);` | « Cet appel ne renvoie aucune valeur » ; rien sur le tableau, trié sur place — **corrigé** |
| 35 | `max(1, 2, 3)` | « écris « max(a, b) » » ; rien sur `[1, 2, 3].max()` — **corrigé** |
| 36 | `start(() => 12)`, caché par une méthode de la classe | rien ne dit que celui de Gallop existe aussi — **corrigé** |
| 50 | `enum Vue { Pres; Loin; }` | « Il n'y a pas de « ; » après les cas d'un enum. Solution : retire-le. » ; or, entre deux cas, il faut le remplacer par une virgule — **corrigé** |
| 58 | `t.insertAt(0, 5)` | « int[] » n'a pas de méthode « insertAt » ; rien sur `insert`, alors que `removeAt` existe — **corrigé** |
| 59 | `Ink.Hot`, quand deux fichiers importés ont un `Ink` | un cadre entier à chaque emploi du nom, jusqu'à vingt, et les autres erreurs ne se voient plus — **corrigé** : une seule fois, avec les autres lignes, et cela vaut pour toutes les erreurs |
| 70 | `t.slice(12, 5)`, en croyant donner un début et un nombre | « « slice(12, 5) » sort du tableau, qui a 34 éléments » : aucun des deux n'en sort. Il manquait de dire que la fin, 5, vient avant le début, 12 — **corrigé** : il propose aussi `t.slice(12, 17)` |
| 78 | `r.key(F9)`, où l'on attend un `int` et où `F9` n'existe pas | « Solution : écris « Key.F9 » » : ce n'est pas un `int`, et le suivre donne une autre erreur |

| 87 | `P { ...p, y: 7 }`, que Gallop n'a pas | deux erreurs pour une seule faute : « Il manque le nom d'un champ », puis, à la fin de la ligne, « Je ne comprends pas ce que tu déclares ici », qui n'a rien à voir |

Les lignes 10, 13, 14, 19, 20, 27, 28 et 85 touchent à l'écriture du langage : ce sont des constats, pas des demandes.

### Trouvé en écrivant les réglages du projet

| | | |
|---|---|---|
| 88 | **un bug** : toute commande lancée depuis un sous-dossier d'un projet arrête le compilateur | un projet avec `gallop.toml`, et `un/a.gp` : `cd un`, puis `gallop check a.gp`. « Erreur, compiler/modules.gp:82 : « substring(0, -2) » sort du texte, qui a 1 caractère ». Deux dossiers plus bas, c'est la ligne 70. Le chemin du fichier, `a.gp`, ne commence pas par celui du projet, `../`, et on lui en retire pourtant la longueur | lancer depuis le dossier du projet : `gallop check un/a.gp` |

### Trouvé en livrant un jeu

| | | |
|---|---|---|
| 89 | un tableau constant ne se compare pas à un tableau | `private let MARK = [0, 71, 69, 49];`, puis `readBytes(path, 0, 4)! != MARK` : « « != » ne s'applique pas à un « int[] » et un « int[4] » ». Écrit sur place, `!= [0, 71, 69, 49]` marche | `!= MARK.copy()` |
| 90 | un programme ne sait pas où il est, et ne peut pas changer de dossier | un jeu livré doit trouver ses fichiers à côté de lui, même lancé d'un raccourci | `SDL_GetBasePath()`, et `chdir` ou `SetCurrentDirectoryW` par `extern` |
| 91 | `gallop build` ne sait donner à un programme de Windows ni icône, ni nom, ni version | tout programme fait en Gallop a l'icône vide de Windows, et rien dans ses propriétés | `editor/stamp.gp` les ajoute au `.exe` fini, en 200 lignes de Gallop |

### Trouvé en écrivant l'écran d'options

| | | |
|---|---|---|
| 92 | un type qui n'existe pas est expliqué par une méthode du même nom | `let x: byte = 3;`, et dans un autre fichier `private method(int) byte(x: double)` : « Je ne connais pas le type « byte ». Pourquoi : ce nom est « private » dans b.gp ». Ce n'est pas un type : enlever `private` n'y changerait rien | ne pas suivre le conseil ; ici, `int[]` |

### Trouvé en faisant le stade

| | | |
|---|---|---|
| 93 | `inside("police.ttf")` retourne voir le disque à chaque appel | 19 µs, même la millième fois : Gallop vérifie que le fichier sorti de l'exécutable est toujours là, et de la même taille. C'est écrit dans la documentation, mais pas ce que cela coûte. L'éditeur l'appelait trois fois pour chaque mot affiché : 13 ms par image, au lieu de 0,8 | garder le chemin dans un champ, et ne l'appeler qu'une fois |
| 94 | un champ de `struct` nommé `in` donne une erreur juste, puis d'autres qui n'ont rien à voir | `struct Level { in: double; high: double; }` : « « in » est un mot de Gallop », ce qui suffit. Mais là où l'on s'en sert, `let l = Level { in: 1, high: 2 };`, il ajoute « Je ne comprends pas ce que tu déclares ici », et parle de `class` et d'`enum` | corriger la première, et relancer |
| 95 | un autre exemple des lignes 79 et 80 : une constante `private` heurte un nom du moteur | `private let BACK = 2.5;` dans un fichier du jeu : `BACK` est aussi une commande du moteur, que le jeu n'a jamais demandée | l'appeler autrement |

## Ce qui marche bien

- **Retrouver un composant par son type** : `e.get<Health>()`, avec `p is T(t)`, marche du premier coup.
- **Signaux** : un `Signal<T>` qui garde des fonctions tient en quatre lignes, sans fuite.
- **Parler d'un champ sans que le langage sache le faire** : `w.link<Alarm, Door>("door", p => p.door, (p, x) => { p.door = x; })`. Gallop vérifie chaque ligne avec les vraies classes : un champ qui change de nom ou de type est une faute à la
  construction, et non une surprise pendant le jeu. L'éditeur écrit ces lignes tout seul.
- **`--leak-check`, encore** : deux composants qui se désignent et s'écoutent l'un l'autre ne laissent rien derrière eux quand ils s'en vont, et la preuve tient en une commande.
- **Du calcul serré** : la physique, 3 000 lignes sans une bibliothèque, fait tomber et rouler 500 objets en 3,6 ms par image.
- **Un vrai format de fichier** : lire du `.ogg` tient en 620 lignes, donne la même chose que libvorbis à 1/32768 près, et 345 000 fichiers abîmés au hasard n'ont jamais arrêté le programme. L'arrêt sur un `int` trop grand et sur un indice hors du
  tableau y a servi : chaque oubli de vérification s'est montré tout de suite, avec sa ligne.
- **Vitesse** : 100 000 objets mis à jour en 0,3 ms, 100 000 composants par une méthode `abstract` en 0,7 ms.
- **Compilation** : un programme 3D avec `scene` se construit en 0,2 s. Relancer le jeu à chaque changement est donc réaliste.
- **Vulkan en pur Gallop** : le moteur dessine dans sa fenêtre sans une ligne de C, et la couche de vérification de Vulkan ne trouve rien à redire, même en passant en plein écran.
- **Le comptage des références range tout dans l'ordre** : chaque objet de la carte désigne `Device`, qui disparaît donc en dernier. Rien à écrire pour cela, et aucune fuite.
- **Une interface entière en fonctions** : boutons, champs, listes et menus tiennent en 700 lignes, et les fonctions `s => ...` s'y prêtent très bien.
- **L'éditeur ne fuit pas** : mémoire stable après 800 images, 100 parties, 400 changements et 200 annulations, alors qu'un monde et ses objets se tiennent l'un l'autre.
- **`--leak-check` dit où** : « Template.home → World.templates[...] → Template ». Une fuite des modèles, restée invisible, trouvée et corrigée en cinq minutes.
- **Le JSON** : 12 Mo relus en 70 ms.
- **Lire et écrire un format à soi** : le paquet `blocks`, 400 lignes sans ses essais, relit une scène de 100 000 objets en 0,27 s, deux fois plus vite que l'ancien JSON, parce que le texte est trois fois plus court. Lire un texte lettre par
  lettre, `text[pos]`, va aussi vite que lire des octets, accents compris. Annuler un changement, c'est relire toute la scène, et cela ne se voit pas.
- **Deux paquets, un même nom** : `engine.Lamp` et `scene.Lamp` cohabitent dans un fichier.
- **Renommer** : 50 noms de l'API, près de 950 endroits dans 78 fichiers, par `gallop lsp`. Tout s'est construit du premier coup, et les photos des jeux sont les mêmes à l'octet près. Un nom qui tomberait sur un autre est refusé, en
  disant lequel. Il ne restait à la main que les noms écrits dans des textes, des commentaires et des scènes.
- **Les messages d'import** : « ce nom vient de screen.gp, ajoute « import screen; » ».
