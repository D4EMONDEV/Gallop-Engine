// Ce qu'un jeu garde d'une fois à l'autre : la partie du joueur, son record, ses options.
//
//     struct Progress { level: int = 1; coins: int = 0; }
//
//     world().saves.save("partie", Progress { level: 3, coins: 12 });
//     let p = world().saves.load<Progress>("partie") ?? Progress { };
//
// Cela n'est pas avec le jeu, mais chez le joueur : une nouvelle version du jeu, ou le même jeu rangé ailleurs, le retrouve. Un champ ajouté depuis prend sa
// valeur de départ : chacun doit donc en avoir une. Pendant que l'on fait le jeu, c'est dans son projet, dans .engine/saves.
import blocks;
import platform.system;

let TRIALS = ".engine/saves/";              // celles de qui fait le jeu

private let FILE = ".blocks";
private let BEFORE = ".before";             // la fois d'avant, si le fichier s'abîme
private let NEW = ".new";                   // ce que l'on écrit, avant de prendre la place de l'autre
private let LOST = ".unreadable";           // ce que ce jeu n'a pas su lire : gardé, pour ne rien perdre
private let FORBIDDEN = "/\\:*?\"<>|%";     // ce que l'un des systèmes refuse dans un nom de fichier, et ce qui l'y remplace

class Saves {
    let folder: string;                     // où elles sont ; il finit par un /

    // Garde cette valeur sous ce nom, à la place de celle qui y était. false, et la raison dans le journal, si c'est impossible : un disque plein, par exemple.
    // Une coupure de courant au milieu ne perd rien : l'ancienne est là jusqu'à ce que la nouvelle soit entière.
    method(bool) save<T>(name: string, value: T) {
        let path = pathOf(name);
        let data = parseJson(toJson(value));
        createFolder(folder);
        let isDone = writeFile(path + NEW, Block { fields: if (data is Object) data.fields() else ["value": data] }.text())
            && (!fileExists(path + FILE) || replaceFile(path + FILE, path + BEFORE)) && replaceFile(path + NEW, path + FILE);
        if (!isDone) { eprintln("« ${name} » n'a pas pu s'enregistrer dans « ${folder} »"); }
        return isDone;
    }

    // Ce qui est gardé sous ce nom ; null s'il n'y a rien, ou rien que l'on sache lire. Le journal dit alors pourquoi, et le fichier reste, à côté.
    method(T?) load<T>(name: string) {
        let path = pathOf(name);
        var problem = "";
        for (let end in [FILE, BEFORE]) {
            let text = readFile(path + end) ?? continue;
            try {
                let found = valueOf<T>(text);
                if (problem != "") { eprintln("« ${name} » ne se lit pas : ${problem}. C'est la fois d'avant qui est reprise"); }
                return found;
            }
            catch (e: BlocksError) { if (problem == "") { problem = e.message; } }
            catch (e: JsonError) { if (problem == "") { problem = e.message; } }
        }
        if (problem == "") { return null; }
        deleteFile(path + LOST);
        copyFile(path + (if (fileExists(path + FILE)) FILE else BEFORE), path + LOST);
        eprintln("« ${name} » ne se lit pas : ${problem}. Ce qu'il contenait reste dans « ${path}${LOST} »");
        return null;
    }

    method(bool) has(name: string) { return names().contains(name); }

    // Les noms de tout ce qui est gardé, dans l'ordre : de quoi montrer une liste de parties.
    method(string[]) names() {
        let all: string[] = [];
        for (let f in listFolder(folder) ?? []) {
            let at = f.lastIndexOf(".") ?? continue;
            if (!(f.substring(at, f.length) is FILE or BEFORE)) { continue; }
            let name = plain(f.substring(0, at));
            if (!all.contains(name)) { all.push(name); }
        }
        all.sort();
        return all;
    }

    // Quand cela a été gardé ; null s'il n'y a rien sous ce nom.
    method(DateTime?) date(name: string) { let path = pathOf(name); return fileDate(path + FILE) ?? fileDate(path + BEFORE); }

    // Oublie pour toujours ce qui est gardé sous ce nom. false s'il n'y avait rien.
    method(bool) delete(name: string) {
        let isThere = has(name);
        for (let end in [FILE, BEFORE, NEW, LOST]) { deleteFile(pathOf(name) + end); }
        return isThere;
    }

    private method(string) pathOf(name: string) { return folder + safe(name); }
}

// Un nombre ou une liste n'a pas de nom à écrire devant : il est sous « value ».
private method(T) valueOf<T>(text: string) {
    let data = parseBlocks(text).data();
    try { return fromJson<T>(data); } catch (e: JsonError) { if (data.fields().keys() != ["value"]) { throw e; } }
    return fromJson<T>(data["value"]);
}

// Ce nom, tel que tous les systèmes l'acceptent pour un fichier : un joueur a pu y écrire « 1/2 ». Ce qui gêne s'écrit %2F, comme dans l'adresse d'un site.
private method(string) safe(name: string) {
    var out = "";
    for (let i, c in name) { out += if (FORBIDDEN.contains(c) || int(c) < 32 || i == 0 && (c == '.' || isTaken(name))) "%${HEX[int(c) / 16]}${HEX[int(c) % 16]}" else "${c}"; }
    return if (out == "") "%" else out;
}
private method(string) plain(file: string) {
    var out = "";
    var i = 0;
    while (i < file.length) {
        let code = if (file[i] == '%' && i + 2 < file.length) (HEX.indexOf("${file[i + 1]}") ?? 0) * 16 + (HEX.indexOf("${file[i + 2]}") ?? 0) else 0;
        if (code > 0) { out += "${char(code)}"; i += 3; } else { if (file[i] != '%') { out += "${file[i]}"; } i++; }
    }
    return out;
}
private let HEX = "0123456789ABCDEF";

private struct Progress { level: int = 1; name: string = ""; }
private struct Later { level: int = 1; name: string = ""; coins: int = 7; }         // la même, dans une version d'après
private enum Rank { Silver, Gold }
private struct Changed { level: bool = false; }

test "ce que l'on garde se retrouve, et un champ ajouté depuis prend sa valeur de départ" {
    let s = Saves { folder: createTempFolder()! + "/parties/" };
    check(s.load<Progress>("partie") == null && s.names() == [] && !s.has("partie") && s.date("partie") == null);
    check(s.save("partie", Progress { level: 3, name: "Zoé" }));
    check(s.load<Progress>("partie") == Progress { level: 3, name: "Zoé" });
    check(s.load<Later>("partie") == Later { level: 3, name: "Zoé", coins: 7 });
    check(s.save("record", 12) && s.load<int>("record") == 12);
    check(s.save("liste", [1.5, 2]) && s.load<double[]>("liste") == [1.5, 2]);
    check(s.save("touches", ["a": 1]) && s.load<int[string]>("touches") == ["a": 1]);
    check(s.save("teinte", Color.Rgb(1, 2, 3, 255)) && s.load<Color>("teinte") == Color.Rgb(1, 2, 3, 255));
    check(s.save("rang", Rank.Gold) && s.load<Rank>("rang") == Rank.Gold && s.delete("teinte") && s.delete("rang"));
    check(s.names() == ["liste", "partie", "record", "touches"] && s.date("partie") != null);
    check(s.delete("partie") && !s.delete("partie") && s.load<Progress>("partie") == null);
}

test "une partie abîmée laisse sa place à celle d'avant, et rien ne se perd" {
    let s = Saves { folder: createTempFolder()! + "/" };
    s.save("partie", Progress { level: 1 });
    s.save("partie", Progress { level: 2 });
    writeFile(s.folder + "partie.blocks", "level = ");
    check(s.load<Progress>("partie") == Progress { level: 1 });
    // Coupé entre les deux écritures : il ne reste que l'ancienne.
    deleteFile(s.folder + "partie.blocks");
    check(s.has("partie") && s.load<Progress>("partie") == Progress { level: 1 });
    // Un jeu qui a changé du tout au tout n'y comprend rien : il repart de zéro, et le fichier reste.
    s.save("partie", Progress { level: 9 });
    check(s.load<Changed>("partie") == null && readFile(s.folder + "partie.unreadable")!.contains("level = 9"));
}

test "un joueur peut donner n'importe quel nom à sa partie" {
    let s = Saves { folder: createTempFolder()! + "/" };
    let names = ["1/2", "..", "../ailleurs", "con", "a.b", "100 % été ?", "", ".", "%2F"];
    for (let i, n in names) { check(s.save(n, i)); }
    for (let i, n in names) { check(s.load<int>(n) == i); }
    names.sort();
    check(s.names() == names);
    check(listAllFiles(s.folder)!.length == names.length);
}
