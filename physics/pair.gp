// Deux morceaux assez proches pour se toucher, et ce qui les retient l'un l'autre.
import maths.space;
import physics.piece;

// Un point où deux masses se touchent.
class Spot {
    var mark: int = 0;                      // d'où il vient : voir Bag
    var place: Vec3 = Vec3 { };
    var gap: double = 0;                    // l'écart au début du pas
    var push: double = 0;                   // ce qui l'empêche de se fermer, gardé d'un pas à l'autre
    var most: double = 0;                   // et le plus fort de ce pas
    var before: double = 0;                 // à quelle vitesse ses deux côtés se séparaient au début du pas
    var lever: double = 0;                  // sa distance au milieu du contact
    var ease: double = 0;
    // Le bras de levier de chaque masse, et de combien elle tourne pour une poussée de 1.
    var ax: double = 0; var ay: double = 0; var az: double = 0;
    var bx: double = 0; var by: double = 0; var bz: double = 0;
    var tax: double = 0; var tay: double = 0; var taz: double = 0;
    var tbx: double = 0; var tby: double = 0; var tbz: double = 0;
}

// Une face contre une autre : jusqu'à quatre points, et ce qui les empêche de glisser.
class Contact {
    let a: Mass;
    let b: Mass;
    let key: int;                           // pour un décor, son triangle
    let spots: Spot[] = [Spot { }, Spot { }, Spot { }, Spot { }];
    var count: int = 0;
    var isRound: bool = false;
    var grip: double = 0;
    var bounce: double = 0;
    var way: Vec3 = Vec3 { };               // de a vers b
    var age: int = 0;                       // le pas où il a été vu
    // Pour glisser : le milieu vu de chaque masse, deux directions en travers, et ce qui retient déjà.
    var rax: double = 0; var ray: double = 0; var raz: double = 0;
    var rbx: double = 0; var rby: double = 0; var rbz: double = 0;
    var u: Vec3 = Vec3 { };
    var v: Vec3 = Vec3 { };
    var slideU: double = 0;
    var slideV: double = 0;
    var twist: double = 0;
    var driftU: double = 0;                 // de combien il a glissé malgré cela : il y revient
    var driftV: double = 0;
    var isSliding: bool = false;            // on pousse trop fort : il glisse pour de bon
    var roll: Vec3 = Vec3 { };
    var kuu: double = 0; var kuv: double = 0; var kvv: double = 0;      // l'inverse de ce qui résiste, dans ces deux directions
    var twistEase: double = 0;
    var wholeEase: double = 0;              // pour une poussée partagée entre tous ses points
    var rollEase: double = 0;
    var radius: double = 0;                 // ce qui est rond finit par s'arrêter de rouler

    // De quelle force ils s'appuient l'un sur l'autre.
    method(double) weight() { var sum = 0.0; for (let i in 0..<count) { sum += spots[i].push; } return sum; }
}

class Pair {
    let a: Piece;
    let b: Piece;
    let key: int;
    let contacts: Contact[] = [];
    var way: Vec3 = Vec3 { };               // la direction du dernier choc : on y cherche d'abord le suivant
    var isTouching: bool = false;
    var age: int = 0;                       // le dernier pas où l'on s'en est occupé
    var seenA: double = -1;                 // ce que chacune avait parcouru quand on a cherché où elles se touchent
    var seenB: double = -1;

    // Au moins un des deux bouge en ce moment.
    method(bool) isAwake() { return isUp(a.mass) || isUp(b.mass); }
    private static method(bool) isUp(m: Mass) { return m.isMoving || m.isFree() && !m.isAsleep; }
}
