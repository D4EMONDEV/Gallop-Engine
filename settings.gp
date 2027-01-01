// Les réglages d'un projet : le nom du jeu, sa première scène, sa fenêtre, ses images. Ils sont dans projet.blocks, à côté de main.gp, et l'éditeur les
// montre par « Projet, Réglages du projet ».
//
// Le jeu part de là, et peut en changer en jouant, pour un écran d'options :
//
//     world().graphics.antialiasing = Antialiasing.FXAA;
//     world().window.isFullscreen = true;
//     world().volume = 0.5;
//     world().keepSetting(GameSetting.Volume);            // et le joueur le retrouvera la prochaine fois
import blocks;
import core;

let PROJECT_FILE = "projet.blocks";

// Ce qui adoucit le bord des objets. MSAA calcule chaque pixel en plusieurs points : c'est le plus net. FXAA retouche l'image finie : il coûte très peu, et
// adoucit aussi ce que contient une image collée, mais tout y est un peu moins net.
enum Antialiasing { None, FXAA, MSAA2, MSAA4, MSAA8 }

enum ShadowQuality { None, Low, Medium, High }

// Ceux que l'on montre souvent au joueur : une case, un curseur ou une liste s'en charge sans une ligne de code. Voir widgets/options.gp.
enum GameSetting { None, Volume, Fullscreen, Vsync, MaxFps, Antialiasing, Shadows, Halo, RenderScale }

struct WindowSettings {
    width: int = 1280;                      // de la fenêtre, à l'ouverture, en pixels
    height: int = 720;                      // de la fenêtre, à l'ouverture, en pixels
    isFullscreen: bool = false;             // remplit l'écran dès le début ; F11 en sort, et y revient
    isResizable: bool = true;               // le joueur peut changer la taille de la fenêtre
}

struct GraphicsSettings {
    antialiasing: Antialiasing = Antialiasing.MSAA4;        // MSAA est le plus net, FXAA le plus léger
    shadows: ShadowQuality = ShadowQuality.Medium;          // leur finesse ; aucune, même là où le ciel ou une lampe en demande
    hasHalo: bool = true;                   // ce qui éblouit déborde, autant que le dit le ciel de la scène
    renderScale: double = 1;                // de 0.25 à 2 : la finesse de la 3D. 0.5 va bien plus vite, 2 est plus beau. Les textes restent nets
    hasVsync: bool = true;                  // une image à chaque passage de l'écran : sans cela, une image se coupe parfois en deux
    maxFps: int = 0;                        // jamais plus d'images par seconde que cela ; 0, autant que possible
}

struct PhysicsSettings {
    gravity: double = 9.81;                 // de combien tombe plus vite, à chaque seconde, ce qui tombe : 1.6 sur la Lune, 0 dans l'espace
    ticksPerSecond: int = 60;               // de 30 à 240 : en combien de pas se calcule une seconde. Plus, et ce qui va très vite est plus juste
}

struct AudioSettings {
    volume: double = 1;                     // de 0 à 1, pour tous les sons ensemble
}

struct ProjectSettings {
    name: string = "";                      // celui du jeu, en haut de sa fenêtre
    version: string = "1.0";                // celle que l'on donne aux joueurs
    icon: string = "";                      // une image carrée, pour la fenêtre et la barre des tâches
    scene: string = "";                     // celle par laquelle le jeu commence
    saves: string = "";                     // celui où vont les parties, chez le joueur. Le premier export le choisit ; le changer ensuite les fait perdre
    window: WindowSettings = WindowSettings { };
    graphics: GraphicsSettings = GraphicsSettings { };
    physics: PhysicsSettings = PhysicsSettings { };
    audio: AudioSettings = AudioSettings { };
}

// Ce que le joueur a choisi lui-même ; null : il n'y a pas touché, et le projet en décide. Une nouvelle version du jeu peut donc changer le reste.
struct PlayerSettings {
    volume: double? = null;
    isFullscreen: bool? = null;
    hasVsync: bool? = null;
    maxFps: int? = null;
    antialiasing: Antialiasing? = null;
    shadows: ShadowQuality? = null;
    hasHalo: bool? = null;
    renderScale: double? = null;
}

// Ceux de ce fichier. Un réglage qu'il ne dit pas, ou un fichier qui manque, garde sa valeur de départ.
method(ProjectSettings) readProject(path: string) {
    let text = readFile(path) ?? return ProjectSettings { };
    try { return fromBlocks<ProjectSettings>(text); }
    catch (e: BlocksError) { throw EngineError { message: "« ${path} » ne se lit pas : ${e.message}" }; }
}
method saveProject(path: string, s: ProjectSettings) {
    if (!writeFile(path, toBlocks(s))) { throw EngineError { message: "impossible d'écrire « ${path} »" }; }
}

test "les réglages d'un projet se relisent, et ceux qui manquent gardent leur valeur de départ" {
    let path = createTempFolder()! + "/" + PROJECT_FILE;
    check(readProject(path) == ProjectSettings { });
    var s = ProjectSettings { name: "Conduite", scene: "scenes/terrain.scene" };
    s.graphics.antialiasing = Antialiasing.FXAA;
    s.window.isFullscreen = true;
    saveProject(path, s);
    check(readProject(path) == s);
    writeFile(path, "name = \"Essai\"\ngraphics {\n    maxFps = 144\n}\n");
    let few = readProject(path);
    check(few.name == "Essai" && few.graphics.maxFps == 144 && few.graphics.antialiasing == Antialiasing.MSAA4 && few.window.width == 1280);
    writeFile(path, "graphics {\n    antialiasing = Beaucoup\n}\n");
    var said = "";
    try { readProject(path); } catch (e: EngineError) { said = e.message; }
    check(said.contains(PROJECT_FILE) && said.contains("antialiasing"));
}
