// Ce qu'une caméra, une lampe ou le soleil peut voir : de quoi ne pas dessiner le reste.
import core;
import maths.space;

// Un mur sans fin. Ce qui est du côté de `way` est vu.
struct Wall {
    way: Vec3;
    gap: double;                            // way.dot(p) + gap est la distance de p au mur, négative derrière lui
}

class Sight {
    let walls: Wall[] = [];

    // Une boule au milieu de `p`, qui dépasse d'au moins un point.
    method(bool) sees(p: Vec3, reach: double) {
        for (let w in walls) { if (w.way.x * p.x + w.way.y * p.y + w.way.z * p.z + w.gap < -reach) { return false; } }
        return true;
    }

    method wall(way: Vec3, through: Vec3) {
        let w = way.unit();
        walls.push(Wall { way: w, gap: -w.dot(through) });
    }
}

// Ce que l'on voit de `place`, en regardant vers `front`. `wide` et `high` : la moitié de ce que l'on voit à un mètre, en travers et de haut en bas.
method(Sight) sightFrom(place: Vec3, front: Vec3, right: Vec3, up: Vec3, wide: double, high: double) {
    let s = Sight { };
    s.wall(front, place);
    s.wall(front.times(wide).plus(right), place);
    s.wall(front.times(wide).minus(right), place);
    s.wall(front.times(high).plus(up), place);
    s.wall(front.times(high).minus(up), place);
    return s;
}

// Ce que montre une image de cette taille.
method(Sight) sightOf(c: Viewpoint, width: double, height: double) {
    let high = halfOf(c);
    return sightFrom(c.position, c.front(), c.right(), c.up(), high * width / height, high);
}

// La moitié de ce que voit une caméra à un mètre, de haut en bas.
method(double) halfOf(c: Viewpoint) { return tan(radians(max(1, min(c.fieldOfView, 170)) / 2)); }

test "une caméra voit ce qui est devant elle, même en partie" {
    let s = sightOf(Viewpoint { position: vec(0, 1, 5), fieldOfView: 90 }, 200, 100);
    check(s.sees(vec(0, 1, 0), 0) && s.sees(vec(9, 1, 0), 0) && s.sees(vec(0, 5, 0), 0));
    check(!s.sees(vec(0, 1, 6), 0.5) && !s.sees(vec(11, 1, 0), 0) && !s.sees(vec(0, 7, 0), 0));
    check(s.sees(vec(0, 1, 6), 1.5) && s.sees(vec(11, 1, 0), 1) && s.sees(vec(0, 7, 0), 1));
}
