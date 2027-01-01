// Ce dont tout le reste se sert : ce que voit une caméra, et ce qui empêche le moteur de continuer. Les vecteurs, les rotations et les places viennent du paquet
// maths : import maths.space;
//
// x va vers la droite, y vers le haut, et z vers nous. Les longueurs sont en mètres, les angles en degrés.
import maths.space;

// Ce qui empêche le moteur de continuer : un fichier introuvable, une carte graphique trop ancienne... `message` en donne la raison.
exception EngineError { message: string; }

// D'où l'on regarde.
struct Viewpoint {
    position: Vec3 = Vec3 { };
    yaw: double = 0;                        // tourné vers la gauche
    pitch: double = 0;                      // la tête levée
    fieldOfView: double = 60;               // ce que l'on voit de haut en bas
    roll: double = 0;                       // la tête penchée vers l'épaule gauche

    method(Vec3) front() { return facing(yaw, pitch); }
    method(Vec3) right() {
        let level = facing(yaw - 90, 0);
        return if (roll == 0) level else level.times(cos(radians(roll))).plus(level.cross(front()).times(sin(radians(roll))));
    }
    method(Vec3) up() { return right().cross(front()); }

    // Où ce point se voit dans une image de cette taille : x, y, puis à quelle distance ; null s'il est derrière nous.
    method(Vec3?) onImage(p: Vec3, width: double, height: double) {
        let way = p.minus(position);
        let far = way.dot(front());
        if (far < 0.02) { return null; }
        let zoom = height / 2 / tan(radians(fieldOfView) / 2);
        return vec(width / 2 + way.dot(right()) / far * zoom, height / 2 - way.dot(up()) / far * zoom, far);
    }

    // La direction, de longueur 1, de ce que montre ce point de l'image.
    method(Vec3) toward(x: double, y: double, width: double, height: double) {
        let zoom = height / 2 / tan(radians(fieldOfView) / 2);
        return front().plus(right().times((x - width / 2) / zoom)).plus(up().times((height / 2 - y) / zoom)).unit();
    }
}
