// Des boîtes rangées dans un arbre, chaque branche entourant ce qu'elle porte : de quoi trouver ce qui est quelque part, ou devant un rayon, sans tout regarder.
import maths.space;
import physics.piece;

private class Node {
    var low: Vec3 = Vec3 { };
    var high: Vec3 = Vec3 { };
    var up: int = -1;                       // la branche qui le porte ; -1 pour la racine
    var left: int = -1;                     // ses deux enfants ; -1 pour une feuille
    var right: int = -1;
    var height: int = 0;
    var piece: Piece? = null;
}

class Tree {
    private let nodes: Node[] = [];
    private let free: int[] = [];
    private var root: int = -1;
    private let stack: int[] = [];

    method(Vec3) low(leaf: int) { return nodes[leaf].low; }
    method(Vec3) high(leaf: int) { return nodes[leaf].high; }

    // Range ce morceau dans cette boîte, et rend sa feuille.
    method(int) insert(piece: Piece, low: Vec3, high: Vec3) {
        let leaf = fresh();
        let n = nodes[leaf];
        n.piece = piece;
        n.low = low;
        n.high = high;
        attach(leaf);
        return leaf;
    }

    method remove(leaf: int) {
        detach(leaf);
        nodes[leaf].piece = null;
        free.push(leaf);
    }

    method move(leaf: int, low: Vec3, high: Vec3) {
        detach(leaf);
        nodes[leaf].low = low;
        nodes[leaf].high = high;
        attach(leaf);
    }

    // Ajoute à `found` tous les morceaux dont la boîte touche celle-ci.
    method find(low: Vec3, high: Vec3, found: Piece[]) {
        if (root < 0) { return; }
        stack.clear();
        stack.push(root);
        while (stack.length > 0) {
            let n = nodes[stack.pop()];
            if (n.low.x > high.x || n.high.x < low.x || n.low.y > high.y || n.high.y < low.y || n.low.z > high.z || n.high.z < low.z) { continue; }
            if (let p = n.piece) { found.push(p); } else { stack.push(n.left); stack.push(n.right); }
        }
    }

    // De même pour tous ceux qu'un rayon pourrait toucher avant `far`, `wide` autour de lui.
    method along(from: Vec3, way: Vec3, far: double, wide: double, found: Piece[]) {
        if (root < 0) { return; }
        stack.clear();
        stack.push(root);
        while (stack.length > 0) {
            let n = nodes[stack.pop()];
            if (!crosses(n.low, n.high, from, way, far, wide)) { continue; }
            if (let p = n.piece) { found.push(p); } else { stack.push(n.left); stack.push(n.right); }
        }
    }

    // --- Dedans ---

    private method(int) fresh() {
        if (free.length > 0) {
            let i = free.pop();
            let n = nodes[i];
            n.up = -1; n.left = -1; n.right = -1; n.height = 0;
            return i;
        }
        nodes.push(Node { });
        return nodes.length - 1;
    }

    private method attach(leaf: int) {
        let l = nodes[leaf];
        l.up = -1;
        if (root < 0) { root = leaf; return; }
        // On descend du côté qui grandit le moins.
        var at = root;
        while (nodes[at].left >= 0) {
            let n = nodes[at];
            let here = 2 * skin(n.low.low(l.low), n.high.high(l.high));
            let more = here - 2 * skin(n.low, n.high);
            let a = more + cost(nodes[n.left], l);
            let b = more + cost(nodes[n.right], l);
            if (here < a && here < b) { break; }
            at = if (a < b) n.left else n.right;
        }
        let old = nodes[at].up;
        let branch = fresh();
        let b = nodes[branch];
        b.up = old;
        b.left = at;
        b.right = leaf;
        nodes[at].up = branch;
        l.up = branch;
        if (old < 0) { root = branch; } else if (nodes[old].left == at) { nodes[old].left = branch; } else { nodes[old].right = branch; }
        refit(branch);
    }

    private static method(double) cost(n: Node, l: Node) {
        let grown = skin(n.low.low(l.low), n.high.high(l.high));
        return if (n.left < 0) grown else grown - skin(n.low, n.high);
    }

    private method detach(leaf: int) {
        let up = nodes[leaf].up;
        if (up < 0) { root = -1; return; }
        let b = nodes[up];
        let other = if (b.left == leaf) b.right else b.left;
        let old = b.up;
        nodes[other].up = old;
        if (old < 0) { root = other; } else if (nodes[old].left == up) { nodes[old].left = other; } else { nodes[old].right = other; }
        free.push(up);
        if (old >= 0) { refit(old); }
    }

    // De cette branche à la racine : les tailles, et l'équilibre.
    private method refit(from: int) {
        var at = from;
        while (at >= 0) {
            at = balanced(at);
            let n = nodes[at];
            let l = nodes[n.left];
            let r = nodes[n.right];
            n.low = l.low.low(r.low);
            n.high = l.high.high(r.high);
            n.height = 1 + max(l.height, r.height);
            at = n.up;
        }
    }

    // Tourne cette branche si un de ses côtés est trop haut ; rend celle qui prend sa place.
    private method(int) balanced(a: int) {
        let n = nodes[a];
        let gap = nodes[n.right].height - nodes[n.left].height;
        if (abs(gap) <= 1) { return a; }
        let c = if (gap > 1) n.right else n.left;               // l'enfant le plus haut monte d'un étage
        let up = nodes[c];
        let isLeftHigher = nodes[up.left].height > nodes[up.right].height;
        let kept = if (isLeftHigher) up.left else up.right;     // il garde son enfant le plus haut, et rend l'autre
        let given = if (isLeftHigher) up.right else up.left;
        up.up = n.up;
        if (up.up < 0) { root = c; } else if (nodes[up.up].left == a) { nodes[up.up].left = c; } else { nodes[up.up].right = c; }
        up.left = a;
        up.right = kept;
        n.up = c;
        if (gap > 1) { n.right = given; } else { n.left = given; }
        nodes[given].up = a;
        let l = nodes[n.left];
        let r = nodes[n.right];
        n.low = l.low.low(r.low);
        n.high = l.high.high(r.high);
        n.height = 1 + max(l.height, r.height);
        return c;
    }
}

private method(double) skin(low: Vec3, high: Vec3) {
    let x = high.x - low.x; let y = high.y - low.y; let z = high.z - low.z;
    return x * y + y * z + z * x;
}

// Ce rayon passe-t-il à moins de `wide` de cette boîte, avant `far` ?
method(bool) crosses(low: Vec3, high: Vec3, from: Vec3, way: Vec3, far: double, wide: double) {
    var first = 0.0;
    var last = far;
    for (let i in 0..2) {
        let l = low.at(i) - wide - from.at(i);
        let h = high.at(i) + wide - from.at(i);
        let w = way.at(i);
        if (abs(w) < 1e-12) { if (l > 0 || h < 0) { return false; } continue; }
        first = max(first, min(l / w, h / w));
        last = min(last, max(l / w, h / w));
    }
    return first <= last;
}
