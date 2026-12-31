import asset.files;
import platform.system;

test "un chemin s'écrit pareil sous tous les systèmes" {
    check(isWholePath("/jeux/salle"));
    check(!isWholePath("modeles/robot.glb") && !isWholePath(""));
    check(slashed("jeux/salle") == "jeux/salle");
    // Sous Linux, « \ » est une lettre comme une autre.
    check(slashed("C:\\jeux\\salle") == (if (onWindows()) "C:/jeux/salle" else "C:\\jeux\\salle"));
    check(isWholePath("C:/jeux/salle") == onWindows());
    check(!settingsFolder().contains("\\") || !onWindows());
}

test "l'éditeur d'un jeu se construit et se lance, même dans un dossier au nom compliqué" {
    let folder = slashed(createTempFolder()!) + "/Mes jeux (essai)/Salle d'été";
    createFolder(folder + "/.engine");
    writeFile(folder + "/gallop.toml", "name = \"salle\"\nversion = \"0.1.0\"\n");
    let write = (line: string) => writeFile(folder + "/edit.gp", "method(int) main(args: string[]) { writeFile(\"vu.txt\", args[0]); eprintln(\"aïe\"); ${line} }\n");
    write("return 7;");
    check(!hasEditor(folder));
    check(buildEditor(folder) == 0 && hasEditor(folder));
    check(runEditor(folder) == 7);
    check(slashed(readFile(folder + "/vu.txt")!) == slashed(fullPath(folder)!));
    check(readFile(folder + "/.engine/fault.txt")!.contains("aïe"));
    // Une faute : celui d'avant reste là, et build.txt dit laquelle.
    write("return x;");
    check(buildEditor(folder) != 0 && readFile(folder + "/.engine/build.txt")!.contains("« x »"));
    check(runEditor(folder) == 7);
    write("return 8;");
    check(buildEditor(folder) == 0 && runEditor(folder) == 8);
}
