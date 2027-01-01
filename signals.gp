// Ce qui relie les objets : un composant qui en désigne un autre, et les signaux qu'ils s'envoient.
//
//     // Une porte. Elle dit qu'elle s'ouvre, sans savoir qui l'écoute.
//     class Door extends Component {
//         let opened: Signal = Signal { };
//         method open() { entity().rotation.y = 90; opened.send(); }
//     }
//
//     class Alarm extends Component {
//         var door: Door? = null;                 // celle qu'elle surveille : elle se choisit dans l'éditeur
//         override method start() { door?.opened.connect(() => playSound("sons/alarme.ogg")); }
//     }
//
// Un signal se branche aussi dans l'éditeur, sur une méthode d'un autre composant : Door.opened sur Alarm.ring, sans une ligne de code.
//
// Dans une scène, un objet se désigne par son numéro : `door { entity = 12 }`, et `opened { calls = ["4 Alarm.ring"] }`. Le monde met le vrai composant à la place
// du numéro dès que tous les objets sont là, et null quand l'objet s'en va.
import links;
import scene;

// Qui écoute un signal. `by` : le composant qui s'est branché ; null, quelqu'un d'autre, qui ne s'en va jamais.
private class Ear<T> { let by: Component?; let action: (T) => void; }

abstract class AnySignal<T> implements Plug {
    let calls: string[] = [];               // ce que l'on a branché dans l'éditeur : « 12 Door.open », la méthode open() de la Door de l'objet 12
    private weak var sender: Component? = null;
    private var ears: Ear<T>[] = [];        // remplacé à chaque changement : qui est en train de le suivre finit avec l'ancien

    // Ne prévient plus ce composant.
    method disconnect(who: Component) { ears = ears.filter(e => e.by != who); }

    method hear(action: (T) => void) { ears = ears + [Ear<T> { by: sender?.worldOrNull()?.actor(), action: action }]; }

    method tell(value: T) {
        let w = sender?.worldOrNull();
        let before = w?.acting;
        var isOld = false;
        for (let e in ears) {
            if (let by = e.by) { if (!by.isThere()) { isOld = true; continue; } }
            if (w != null) { w.acting = e.by; }
            let f = e.action;
            f(value);
        }
        if (isOld) { ears = ears.filter(e => e.by?.isThere() ?? true); }
        if (w == null) { return; }
        for (let c in calls.copy()) { w.call(c, value); }
        w.acting = before;
    }

    method plugTo(sender: Component) { this.sender = sender; }
    method takeOver(old: Plug) { if (old is AnySignal<T>(o)) { ears = o.ears; } }
    method clear() { ears = []; }
}

// Un signal : un composant l'envoie, et tous ceux qui s'y sont branchés le savent. Un composant qui s'en va se débranche tout seul.
class Signal extends AnySignal<Nothing> {
    // Fait cela chaque fois que le signal est envoyé.
    method connect(action: () => void) { hear(n => action()); }
    method send() { tell(Nothing { }); }
}

// Un signal qui apporte quelque chose : `let scored: SignalOf<int> = SignalOf<int> { };`, puis scored.connect(points => ...) et scored.send(3).
class SignalOf<T> extends AnySignal<T> {
    method connect(action: (T) => void) { hear(action); }
    method send(value: T) { tell(value); }
}
