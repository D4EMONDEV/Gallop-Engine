// Le jeu, sans l'éditeur : « gallop run » le lance, « gallop build » en fait un programme.
import engine.runtime;
import components;

method(int) main(args: string[]) { return runGame(args, w => know(w)); }
