// La vue 3D de l'éditeur : s'y promener, choisir des objets, les déplacer, les tourner et les agrandir par leurs poignées.
import audio;
import core;
import editor.contour;
import editor.editor;
import editor.look;
import editor.overlay;
import editor.panels;
import editor.things;
import maths.space;
import particles;
import physics;
import platform.input;
import render.front;
import runtime.aim;
import runtime.link;
import runtime.view;
import scene;
import vehicle;
import widgets;

enum Tool { Pick, Move, Turn, Size }

private let REACH = 95.0;                   // la longueur des poignées, en pixels
private let NEAR = 9.0;                     // à combien de pixels la souris les attrape
private let MIDDLE = 3;                     // la poignée du milieu ; les poignées 4, 5 et 6 suivent un plan, celui qu'un axe traverse

// Les vitesses de la caméra, et les pas, que proposent les menus.
private let PACES = [1.0, 2.0, 4.0, 8.0, 16.0, 32.0, 64.0];
private let STEPS = [0.1, 0.25, 0.5, 1.0, 2.0];

// Un bout de la boussole.
private struct End { axis: int; way: Vec3; x: double; y: double; depth: double; }

private struct Touched { entity: Entity; far: double; }
private struct Start { entity: Entity; pose: Pose; size: Vec3; }

class Stage {
    let view: View;
    var camera: Viewpoint = Viewpoint { position: vec(9, 7, 13), yaw: 35, pitch: -22 };
    var tool: Tool = Tool.Move;
    var isGame: bool = true;                // pendant le jeu : par la caméra du joueur, ou par la caméra de l'éditeur
    var isInHand: bool = false;             // ce que l'on tape et ce que l'on clique est au jeu
    var isOwn: bool = false;                // les poignées suivent les axes de l'objet, et non ceux du monde
    var step: double = 0.5;                 // un pas, en mètres
    private var hasMarks: bool = true;      // les signes des lampes et des caméras
    private var hasGrid: bool = true;       // le quadrillage du sol
    private let overlay: Overlay = Overlay { };
    private var burning: ParticleSystem[string] = [];       // ce qui brûle dans la scène que l'on prépare
    private var cards: Area[] = [];         // ce qui est posé sur la scène
    private var pace: double = 8;           // en mètres par seconde
    private var isFlying: bool = false;
    private var isPanning: bool = false;
    private var grip: int? = null;          // la poignée tenue
    private var over: int? = null;          // celle que la souris attraperait
    private var from: double = 0;           // où elle a été prise, le long de son axe ; ou l'angle
    private var point: Vec3 = Vec3 { };     // de même, dans son plan
    private var center: Vec3 = Vec3 { };
    private var axes: Vec3[3] = [Vec3 { x: 1 }, Vec3 { y: 1 }, Vec3 { z: 1 }];
    private var started: Start[] = [];
    var place: Area = area(0, 0, 1, 1);     // celle de la scène dans la fenêtre

    constructor(front: Front) {
        let v = View(front);
        v.isEditing = true;
        view = v;
    }

    method draw(ed: Editor, a: Area) {
        place = a;
        let ui = ed.ui;
        let k = ed.screen.scale();
        view.isEditing = hasGrid;
        cards = [area(a.right() - 262, a.y + 10, 186, 30)];
        if (let p = ed.play) {
            if (isGame) {
                ed.show(p, a, null);
                // Un clic dans un panneau reprend la main au jeu.
                if (ui.input.wasClicked(MouseButton.Left) && !ed.screen.isHolding()) { isInHand = ui.isOver(a) && !(isOnCard(ui) && !isInHand); }
                ed.screen.hold(isInHand && p.images > 0 && !p.freesMouse);
                if (p.pointer != Pointer.Arrow && ui.isOver(a)) { ui.show(p.pointer); }
                if (p.isTyping && isInHand) { ui.listen(); }
                if (let s = p.copied) { ed.screen.copy(s); p.copied = null; }
                if (isInHand) { return; }
                hint(ui, a, "Clique pour prendre la main. Échap la rend. F5 arrête le jeu.");
                eyes(ed, cards[0]);
                return;
            }
        }
        if (ed.play == null) { burn(ed); }
        if (Overlay.isWanted(ed) && !isFlying) { grip = null; overlay.draw(ed, view, a); return; }
        cards.push(area(a.x + 10, a.y + 10, 36, 218));
        fly(ed, a);
        if (let p = ed.play) { ed.show(p, a, camera); } else { view.draw(ed.world, camera, a.x * k, a.y * k, a.width * k, a.height * k); }
        ui.within(a, () => {
            if (hasMarks) { marks(ed); }
            for (let e in ed.chosen()) { outline(ui, e, Ink.Blue.color()); }
            handles(ed, a);
            compass(ed, a.right() - 40, a.y + 44);
            tools(ed, cards[1]);
            if (ed.play == null) { travel(ui, cards[0]); } else { eyes(ed, cards[0]); }
        });
        if (!isFlying && grip == null && over == null && ui.wasClicked(a) && !isOnCard(ui)) { pick(ed, ui.input.isDown(Key.Control) || ui.input.isDown(Key.Shift)); }
        if (ed.world.all().length == 0) { hint(ui, a, "La scène est vide : « + » à gauche y ajoute un objet."); }
        else if (isFlying) { hint(ui, a, "ZQSD ou les flèches pour voler, E pour monter, A pour descendre, la molette pour la vitesse"); }
    }

    // Est-il choisi, ou porté par un objet choisi ?
    private static method(bool) isTaken(ed: Editor, e: Entity) { return ed.chosen().any(c => c == e || e.isIn(c)); }

    // Le feu brûle et la fumée monte, même quand on ne joue pas.
    private method burn(ed: Editor) {
        let now: ParticleSystem[string] = [];
        for (let p in ed.world.group<ParticleSystem>()) {
            let e = p.entity();
            let key = "${e.id} ${e.all().map(x => shown(x)).indexOf(p) ?? 0}";
            if (let old = burning[key]) { if (old != p) { p.takeOver(old); } }
            p.preview(ed.elapsed, isTaken(ed, e));
            now[key] = p;
        }
        burning = now;
    }

    // --- Ce qui est posé sur la scène ---

    // La souris est-elle sur l'un d'eux ? Ce qui est dessous ne la voit alors pas.
    private method(bool) isOnCard(ui: Ui) { return cards.any(c => c.has(ui.x, ui.y)) || abs(ui.x - place.right() + 40) < 34 && abs(ui.y - place.y - 44) < 34; }

    private method tools(ed: Editor, a: Area) {
        let ui = ed.ui;
        ui.box(a, Ink.Card.color(), 9);
        let at = (i: int) => area(a.x + 3, a.y + 3 + i * 34 + (if (i > 3) 10 else 0), 30, 30);
        let all = [Tool.Pick, Tool.Move, Tool.Turn, Tool.Size];
        let signs = [Sign.Arrow, Sign.Move, Sign.Turn, Sign.Size];
        let help = ["Choisir", "Déplacer (D)", "Tourner (T)", "Agrandir (G)"];
        for (let i, t in all) { if (ui.tool(at(i), signs[i], help[i], tool == t, true)) { tool = t; } }
        ui.rect(area(a.x + 8, a.y + 142, 20, 1), Ink.Line.color());
        if (ui.tool(at(4), Sign.Magnet, "Avancer par pas (Ctrl fait l'inverse)", ed.isStepped, true)) { ed.isStepped = !ed.isStepped; }
        if (ui.tool(at(5), Sign.Globe, if (isOwn) "Suivre les axes du monde" else "Suivre les axes de l'objet", isOwn, true)) { isOwn = !isOwn; }
    }

    // Une partie de la carte du haut : un signe, et un texte. Vrai si l'on vient d'y cliquer.
    private static method(bool) piece(ui: Ui, a: Area, s: Sign, text: string, help: string, isOn: bool) {
        ui.put(help, a);
        let isHot = ui.isOver(a) && !ui.isBusy();
        if (isOn) { ui.box(a, Ink.Blue.color(), 6); } else if (isHot) { ui.box(a, Ink.Hover.color(), 6); }
        if (isHot) { ui.show(Pointer.Hand); }
        ui.sign(s, a.x + 7, a.y + a.height / 2 - 8, 16, (if (isOn) Ink.Dark else Ink.Pale).color());
        ui.label(a.afterLeft(29), text, NORMAL, (if (isOn) Ink.Dark else Ink.Text).color());
        ui.explain(a, help);
        return ui.wasClicked(a);
    }

    private method travel(ui: Ui, a: Area) {
        ui.box(a, Ink.Card.color(), 8);
        let speed = area(a.x + 3, a.y + 3, 78, 24);
        if (piece(ui, speed, Sign.Camera, "${short(round(pace * 10) / 10.0)} m/s", "La vitesse de la caméra", false)) {
            ui.menu(speed.x, speed.bottom() + 6, 120, PACES.copy().map(p => "${short(p)} m/s"), PACES.indexOf(pace) ?? -1, i => { pace = PACES[i]; });
        }
        let steps = area(speed.right() + 2, speed.y, 72, 24);
        if (piece(ui, steps, Sign.Grid, "${short(step)} m", "La longueur d'un pas", false)) {
            ui.menu(steps.x, steps.bottom() + 6, 120, STEPS.copy().map(p => "${short(p)} m"), STEPS.indexOf(step) ?? -1, i => { step = STEPS[i]; });
        }
        let seen = area(steps.right() + 2, speed.y, 26, 24);
        if (!ui.tool(seen, Sign.Eye, "Ce que montre la scène", false, true)) { return; }
        ui.menu(seen.right() - 230, seen.bottom() + 6, 230, [Item { name: "Quadrillage du sol", isOn: hasGrid }, Item { name: "Signes des lampes et caméras", isOn: hasMarks }],
            i => { if (i == 0) { hasGrid = !hasGrid; } else { hasMarks = !hasMarks; } });
    }

    // Pendant le jeu : par la caméra du joueur, ou par la caméra de l'éditeur.
    private method eyes(ed: Editor, a: Area) {
        let ui = ed.ui;
        ui.box(a, Ink.Card.color(), 8);
        let half = a.inner(3);
        if (piece(ui, half.share(0, 2, 2), Sign.Player, "Joueur", "Par la caméra du joueur", isGame)) { isGame = true; }
        if (piece(ui, half.share(1, 2, 2), Sign.Camera, "Éditeur", "Par la caméra de l'éditeur", !isGame)) { isGame = false; isInHand = false; ed.screen.hold(false); }
    }

    // Où sont les axes du monde. Un clic sur l'un d'eux regarde la scène de ce côté.
    private method compass(ed: Editor, x: double, y: double) {
        let ui = ed.ui;
        let ends: End[] = [];
        for (let i in 0..5) {
            var way = vec(0, 0, 0);
            way.set(i % 3, if (i < 3) 1 else -1);
            ends.push(End { axis: i, way: way, x: x + way.dot(camera.right()) * 25, y: y - way.dot(camera.up()) * 25, depth: way.dot(camera.front()) });
        }
        ends.sortDownBy(e => e.depth);
        for (let e in ends) {
            let c = axisColor(e.axis % 3);
            let isHot = !ui.isBusy() && ui.isOver(place) && abs(ui.x - e.x) < 8 && abs(ui.y - e.y) < 8;
            if (e.axis < 3) { ui.line(x, y, e.x, e.y, 2.4, c); }
            ui.circle(e.x, e.y, if (e.axis < 3) 8 else 5, if (isHot) Color.White else if (e.axis < 3) c else rgb(c.red(), c.green(), c.blue(), 110));
            if (e.axis < 3) { ui.centered(area(e.x - 8, e.y - 8, 16, 16), ["X", "Y", "Z"][e.axis], 10.5, Ink.Dark.color(), Face.Bold); }
            ui.put("side ${e.axis}", area(e.x - 5, e.y - 5, 10, 10));
            if (isHot) { ui.show(Pointer.Hand); if (ui.wasClicked(place)) { lookFrom(ed, e.way); return; } }
        }
    }

    // Regarde ce qui est choisi, ou ce qui est devant nous, depuis ce côté du monde.
    method lookFrom(ed: Editor, way: Vec3) {
        let far = distance(ed) ?? 10;
        let to = if (ed.chosen().length > 0) ed.chosen().last().worldPosition() else camera.position.plus(camera.front().times(far));
        if (abs(way.y) < 0.5) { camera.yaw = degrees(atan2(way.x, way.z)); }
        camera.pitch = way.y * -89;
        camera.position = to.minus(camera.front().times(far));
    }

    method say(ui: Ui, a: Area, text: string) { hint(ui, a, text); }
    static method hint(ui: Ui, a: Area, text: string) {
        let w = ui.textWidth(text, SMALL) + 24;
        let b = area(a.x + (a.width - w) / 2, a.bottom() - 40, w, 26);
        ui.box(b, Ink.Card.color(), 13);
        ui.centered(b, text, SMALL, Ink.Text.color());
    }

    // --- Se promener ---

    private method fly(ed: Editor, a: Area) {
        let ui = ed.ui;
        let input = ui.input;
        if (!isFlying && ui.isOver(a) && !isOnCard(ui) && input.wasClicked(MouseButton.Right) && !ui.isBusy()) { isFlying = true; ed.screen.hold(true); }
        if (!isPanning && ui.isOver(a) && input.wasClicked(MouseButton.Middle)) { isPanning = true; }
        if (isPanning) {
            isPanning = input.isMouseDown(MouseButton.Middle);
            let k = (distance(ed) ?? 10) * 0.0012;
            camera.position = camera.position.minus(camera.right().times(ui.movedX * k)).plus(camera.up().times(ui.movedY * k));
        }
        if (!isFlying) {
            if (ui.isOver(a) && input.wheel != 0) { camera.position = camera.position.plus(camera.front().times(input.wheel * max(0.4, (distance(ed) ?? 8) * 0.12))); }
            return;
        }
        if (!input.isMouseDown(MouseButton.Right)) { isFlying = false; ed.screen.hold(false); return; }
        let look = input.look();
        camera.yaw -= look[0] * 0.15;
        camera.pitch = max(-89, min(89, camera.pitch - look[1] * 0.15));
        if (input.wheel != 0) { pace = max(0.5, min(200, pace * pow(1.2, input.wheel))); }
        let up = (if (input.isDown(Key.E)) 1 else 0) - (if (input.isDown(Key.A)) 1 else 0);
        let way = camera.front().times(input.ahead()).plus(camera.right().times(input.side())).plus(vec(0, up, 0)).unit();
        camera.position = camera.position.plus(way.times(pace * ed.elapsed * (if (input.isDown(Key.Shift)) 3 else 1)));
    }

    // Jusqu'à ce qui est choisi.
    private method(double?) distance(ed: Editor) {
        let all = ed.chosen();
        return if (all.length == 0) null else all.last().worldPosition().minus(camera.position).length();
    }

    // Se rapproche de ce qui est choisi, pour le voir en entier.
    method focus(ed: Editor) {
        let all = ed.chosen();
        if (all.length == 0) { return; }
        let e = all.last();
        let p = e.pose();
        let far = max(1.0, p.reach(vec(1, 1, 1)).length()) / tan(radians(camera.fieldOfView) / 2) * 1.6;
        camera.position = p.place.minus(camera.front().times(min(far, 60)));
    }

    // Voit ce monde en entier.
    method frame(w: World) { camera = wholeView(w, view.files, camera.fieldOfView); }

    // --- Viser ---

    private method(Vec3) ray(ui: Ui) { return camera.toward(ui.x - place.x, ui.y - place.y, place.width, place.height); }
    private method(Vec3?) seen(p: Vec3) {
        let s = camera.onImage(p, place.width, place.height) ?? return null;
        return vec(s.x + place.x, s.y + place.y, s.z);
    }

    // Choisit ce qui est sous la souris.
    private method pick(ed: Editor, isMore: bool) {
        let ui = ed.ui;
        for (let e in ed.world.all()) {
            if (!hasMarks || !hasMark(e)) { continue; }
            if (let s = seen(e.worldPosition())) { if (abs(s.x - ui.x) < 12 && abs(s.y - ui.y) < 12) { ed.choose(e, isMore); return; } }
        }
        // Pendant le jeu, lui seul sait où est chaque objet.
        if (let p = ed.play) { p.point(Aim { from: camera.position, way: ray(ui) }, e => ed.choose(e, isMore)); return; }
        ed.choose(under(ed), isMore);
    }

    // L'objet qui est sous la souris, et où elle le touche : là, sur le sol, ou devant nous.
    method(Entity?) under(ed: Editor) { return underMouse(ed)?.entity; }
    method(Vec3) touched(ed: Editor) {
        let way = ray(ed.ui);
        if (let t = underMouse(ed)) { return camera.position.plus(way.times(t.far)); }
        let t = if (way.y < -0.01) -camera.position.y / way.y else -1;
        return camera.position.plus(way.times(if (t > 0 && t < 200) t else 8));
    }
    private method(Touched?) underMouse(ed: Editor) {
        var best: Touched? = null;
        let way = ray(ed.ui);
        for (let e in ed.world.all()) {
            let t = hit(e, camera.position, way, view.files) ?? continue;
            if (best == null || t < best.far) { best = Touched { entity: e, far: t }; }
        }
        return best;
    }

    // Où poser un nouvel objet : sur le sol que l'on regarde, ou devant nous.
    method(Vec3) spot() {
        let way = camera.front();
        if (way.y < -0.05) {
            let t = -camera.position.y / way.y;
            if (t > 0 && t < 40) { let p = camera.position.plus(way.times(t)); return vec(round(p.x * 2) / 2.0, 0, round(p.z * 2) / 2.0); }
        }
        let p = camera.position.plus(way.times(8));
        return vec(round(p.x), round(p.y), round(p.z));
    }

    // --- Ce qui se voit par-dessus ---

    // Un objet qui n'a pas de forme se montre par un signe.
    private static method(bool) hasMark(e: Entity) {
        return e.get<Shape>() == null && e.get<Model>() == null && e.get<Widget>() == null && (e.get<Light>() != null || e.get<Camera>() != null || e.get<ParticleSystem>() != null || e.children().length == 0);
    }

    private method marks(ed: Editor) {
        for (let e in ed.world.all()) {
            // Ce que l'on règle se voit mieux sans signe devant.
            if (!hasMark(e) || e.get<ParticleSystem>() != null && isTaken(ed, e)) { continue; }
            let s = seen(e.worldPosition()) ?? continue;
            let look = lookOf(e);
            let isMine = ed.isChosen(e);
            ed.ui.circle(s.x, s.y, 13, (if (isMine) Ink.Blue else Ink.Card).color());
            ed.ui.sign(look.sign, s.x - 8, s.y - 8, 16, (if (isMine) Ink.Dark else look.ink).color());
        }
    }

    // Ce qu'éclaire une lampe : le faisceau d'un projecteur, ou la portée qu'on lui a choisie.
    private method glow(ui: Ui, e: Entity, l: Light, color: Color) {
        let from = e.worldPosition();
        if (l.spotAngle > 0) { beam(ui, from, l.way(), if (l.range > 0) l.range else 4.0, l.spotAngle, color); } else if (l.range > 0) { globe(ui, from, l.range, color); }
    }

    // Ce qui part de là dans cette direction, et s'ouvre de tant de degrés.
    private method beam(ui: Ui, from: Vec3, way: Vec3, long: double, angle: double, color: Color) {
        let side = way.cross(if (abs(way.y) > 0.99) vec(1, 0, 0) else vec(0, 1, 0)).unit();
        let wide = long * tan(radians(max(1, min(angle, 160)) / 2));
        let end = from.plus(way.times(long));
        let over = side.cross(way);
        loop(ui, end, side.times(wide), over.times(wide), color);
        for (let v in [side, over, side.times(-1), over.times(-1)]) { edge(ui, from, end.plus(v.times(wide)), 1.6, color); }
    }

    // D'où partent des particules, et vers où.
    private method source(ui: Ui, e: Entity, p: ParticleSystem, color: Color) {
        let pose = e.pose();
        let half = p.area.times(0.5);
        if (half.length() > 0) { frameOf(ui, pose, half.times(-1), half, color); }
        if (p.spread < 85) { beam(ui, pose.place, pose.way(vec(0, 1, 0)).unit(), max(0.3, min(p.reach() * 0.5, 2)), p.spread * 2, color); }
    }

    // Tout ce qui est à cette distance.
    private method globe(ui: Ui, from: Vec3, reach: double, color: Color) {
        let sides = [vec(reach, 0, 0), vec(0, reach, 0), vec(0, 0, reach)];
        for (let i in 0..2) { loop(ui, from, sides[i], sides[(i + 1) % 3], color); }
    }

    // Un rond autour de `middle`, dont `a` et `b` sont deux rayons.
    private method loop(ui: Ui, middle: Vec3, a: Vec3, b: Vec3, color: Color) {
        let at = (i: int) => middle.plus(a.times(cos(i * PI / 24))).plus(b.times(sin(i * PI / 24)));
        for (let i in 0..<48) { edge(ui, at(i), at(i + 1), 1.6, color); }
    }

    private method outline(ui: Ui, e: Entity, color: Color) {
        if (let l = e.get<Light>()) { glow(ui, e, l, color); }
        for (let p in e.all()) { if (shown(p) is ParticleSystem(s)) { source(ui, e, s, Ink.Hot.color()); } }
        if (let s = e.get<AudioSource>()) { if (s.range > 0) { globe(ui, e.worldPosition(), s.range, Ink.Violet.color()); } }
        for (let p in e.all()) { if (p is Touchable(t)) { contourOf(t, view.files, (a, b) => edge(ui, a, b, 1.3, (if (t is Trigger) Ink.Sky else Ink.Good).color())); } }
        let wheels = if (let v = e.get<VehicleController>()) v.wheels() else [];
        if (let w = e.get<WheelCollider>()) { wheels.push(w); }
        for (let w in wheels) { contourOf(w, view.files, (a, b) => edge(ui, a, b, 1.3, Ink.Good.color())); }
        let pose = e.pose();
        var low = vec(-0.5, -0.5, -0.5);
        var high = vec(0.5, 0.5, 0.5);
        if (let f = e.get<Model>()) {
            if (let m = view.files.model(f.file)) { low = vec(-m.width / 2, 0, -m.depth / 2); high = vec(m.width / 2, m.height, m.depth / 2); }
        } else if (e.get<Shape>() == null) { return; }
        frameOf(ui, pose, low, high, color);
    }

    // Les douze arêtes d'une boîte.
    private method frameOf(ui: Ui, pose: Pose, low: Vec3, high: Vec3, color: Color) {
        let corner = (i: int) => pose.point(vec(if ((i & 1) == 0) low.x else high.x, if ((i & 2) == 0) low.y else high.y, if ((i & 4) == 0) low.z else high.z));
        for (let i in 0..7) { for (let bit in [1, 2, 4]) { if ((i & bit) == 0) { edge(ui, corner(i), corner(i | bit), 1.6, color); } } }
    }

    private method edge(ui: Ui, a: Vec3, b: Vec3, thickness: double, color: Color) {
        let p = seen(a) ?? return;
        let q = seen(b) ?? return;
        ui.line(p.x, p.y, q.x, q.y, thickness, color);
    }

    // --- Les poignées ---

    private method handles(ed: Editor, a: Area) {
        let ui = ed.ui;
        let all = ed.chosen();
        over = null;
        if (all.length == 0 || isFlying || tool == Tool.Pick) { return; }
        let e = all.last();
        let pose = e.pose();
        if (grip == null) {
            center = pose.place;
            axes = if (tool == Tool.Size || isOwn) [pose.right.unit(), pose.up.unit(), pose.back.unit()] else [vec(1, 0, 0), vec(0, 1, 0), vec(0, 0, 1)];
        } else if (tool != Tool.Turn) { center = pose.place; }
        let middle = seen(center) ?? return;
        let long = REACH * middle.z * 2 * tan(radians(camera.fieldOfView) / 2) / place.height;
        if (grip == null && ui.isOver(a) && !isOnCard(ui)) { over = nearest(ui, long, middle); }
        let lit = grip ?? over;
        if (tool == Tool.Turn) {
            for (let i in 0..2) { ring(ui, i, long * 0.85, lit == i); }
        } else {
            if (tool == Tool.Move) { for (let i in 0..2) { square(ui, i, long, lit == i + 4); } }
            for (let i in 0..2) {
                let tip = seen(center.plus(axes[i].times(long))) ?? continue;
                let c = if (lit == i) Color.White else axisColor(i);
                ui.line(middle.x, middle.y, tip.x, tip.y, 2.6, c);
                if (tool == Tool.Move) { arrow(ui, middle, tip, c); } else { ui.box(area(tip.x - 5, tip.y - 5, 10, 10), c, 2); }
            }
            if (tool == Tool.Size) { ui.box(area(middle.x - 6, middle.y - 6, 12, 12), if (lit == MIDDLE) Color.White else Ink.Pale.color(), 3); }
        }
        if (over != null) { ui.show(Pointer.Hand); }
        if (grip == null && over != null && ui.wasClicked(a)) { take(ed, over!, long); }
        if (let g = grip) {
            if (!ui.input.isMouseDown(MouseButton.Left)) { grip = null; started = []; return; }
            if (ui.movedX != 0 || ui.movedY != 0) { ed.nudge(() => pull(ed, g, long)); }
        }
    }

    private static method arrow(ui: Ui, from: Vec3, tip: Vec3, c: Color) {
        let x = tip.x - from.x;
        let y = tip.y - from.y;
        let l = sqrt(x * x + y * y);
        if (l < 8) { return; }
        let u = x / l;
        let v = y / l;
        ui.triangle(tip.x + u * 9, tip.y + v * 9, tip.x - u * 5 - v * 6, tip.y - v * 5 + u * 6, tip.x - u * 5 + v * 6, tip.y - v * 5 - u * 6, c);
    }

    private method square(ui: Ui, axis: int, long: double, isLit: bool) {
        let b = axes[(axis + 1) % 3].times(long * 0.28);
        let c = axes[(axis + 2) % 3].times(long * 0.28);
        let p = seen(center.plus(b)) ?? return;
        let q = seen(center.plus(b).plus(c)) ?? return;
        let r = seen(center.plus(c)) ?? return;
        let o = seen(center) ?? return;
        let color = axisColor(axis);
        let soft = rgb(color.red(), color.green(), color.blue(), if (isLit) 210 else 80);
        ui.triangle(o.x, o.y, p.x, p.y, q.x, q.y, soft);
        ui.triangle(o.x, o.y, q.x, q.y, r.x, r.y, soft);
    }

    private method(Vec3) onRing(axis: int, radius: double, turn: double) {
        return center.plus(axes[(axis + 1) % 3].times(radius * cos(turn))).plus(axes[(axis + 2) % 3].times(radius * sin(turn)));
    }

    private method ring(ui: Ui, axis: int, radius: double, isLit: bool) {
        let c = if (isLit) Color.White else axisColor(axis);
        for (let i in 0..<48) {
            let p = onRing(axis, radius, i * PI / 24);
            let isBehind = p.minus(center).dot(camera.front()) > radius * 0.1;       // la moitié cachée se devine
            edge(ui, p, onRing(axis, radius, (i + 1) * PI / 24), 2.4, if (isBehind) rgb(c.red(), c.green(), c.blue(), 60) else c);
        }
    }

    // La poignée la plus proche de la souris.
    private method(int?) nearest(ui: Ui, long: double, middle: Vec3) {
        if (tool == Tool.Size && abs(ui.x - middle.x) < NEAR && abs(ui.y - middle.y) < NEAR) { return MIDDLE; }
        var best: int? = null;
        var least = NEAR;
        for (let i in 0..2) {
            if (tool == Tool.Turn) {
                for (let k in 0..<48) {
                    let p = onRing(i, long * 0.85, k * PI / 24);
                    if (p.minus(center).dot(camera.front()) > long * 0.085) { continue; }
                    let a = seen(p) ?? continue;
                    let b = seen(onRing(i, long * 0.85, (k + 1) * PI / 24)) ?? continue;
                    let d = toSegment(ui.x, ui.y, a, b);
                    if (d < least) { least = d; best = i; }
                }
                continue;
            }
            let tip = seen(center.plus(axes[i].times(long * 1.08))) ?? continue;
            let d = toSegment(ui.x, ui.y, middle, tip);
            if (d < least) { least = d; best = i; }
        }
        if (best != null || tool != Tool.Move) { return best; }
        for (let i in 0..2) {
            let p = onPlane(ui, i) ?? continue;
            let u = p.minus(center).dot(axes[(i + 1) % 3]) / long;
            let v = p.minus(center).dot(axes[(i + 2) % 3]) / long;
            if (u > 0 && v > 0 && u < 0.28 && v < 0.28) { return i + 4; }
        }
        return null;
    }

    private method take(ed: Editor, g: int, long: double) {
        grip = g;
        started = ed.tops().map(e => Start { entity: e, pose: e.pose(), size: e.scale });
        ed.touch(match (tool) { Turn => "Tourner"; Size => "Agrandir"; else => "Déplacer"; });
        if (tool == Tool.Turn) { from = angleAt(ed.ui, g) ?? 0; }
        else if (g > MIDDLE) { point = onPlane(ed.ui, g - 4) ?? center; }
        else if (g == MIDDLE) { from = ed.ui.x; }
        else { from = along(ed.ui, g); if (tool == Tool.Size && abs(from) < long * 0.1) { from = long; } }
    }

    private method pull(ed: Editor, g: int, long: double) {
        let ui = ed.ui;
        let isStepped = ui.input.isDown(Key.Control) != ed.isStepped;
        let stepped = (x: double, step: double) => if (isStepped) round(x / step) * step else x;
        match (tool) {
            Pick => { }
            Move => {
                let first = started.last().pose.place;
                var to = first;
                if (g > MIDDLE) { to = first.plus((onPlane(ui, g - 4) ?? return).minus(point)); } else {
                    // L'axe est celui du départ : la poignée suit la souris, et non l'inverse.
                    let now = center;
                    center = first;
                    let far = along(ui, g) - from;
                    to = first.plus(axes[g].times(if (isOwn) stepped(far, step) else far));
                    center = now;
                }
                if (!isOwn) { for (let i in 0..2) { if (g == i || g > MIDDLE && g != i + 4) { to.set(i, stepped(to.at(i), step)); } } }
                for (let s in started) { s.entity.moveTo(s.pose.place.plus(to.minus(first))); }
            }
            Turn => {
                let turn = stepped(degrees((angleAt(ui, g) ?? return) - from), 15);
                for (let s in started) {
                    let round = (v: Vec3) => around(v, axes[g], radians(turn));
                    s.entity.poseAs(Pose { right: round(s.pose.right), up: round(s.pose.up), back: round(s.pose.back), place: center.plus(round(s.pose.place.minus(center))) });
                }
            }
            Size => {
                let k = if (g == MIDDLE) max(0.02, 1 + (ui.x - from) / 100) else along(ui, g) / from;
                for (let s in started) {
                    var size = s.size;
                    for (let i in 0..2) { if (g == MIDDLE || g == i) { size.set(i, max(0.01, stepped(s.size.at(i) * k, 0.1))); } }
                    s.entity.scale = size;
                }
            }
        }
    }

    // Le long de cet axe, l'endroit le plus proche de ce que montre la souris.
    private method(double) along(ui: Ui, axis: int) {
        let a = axes[axis];
        let d = ray(ui);
        let w = center.minus(camera.position);
        let b = a.dot(d);
        let k = 1 - b * b;
        return if (k < 1e-6) from else (b * d.dot(w) - a.dot(w)) / k;
    }

    // Ce que montre la souris sur le plan que cet axe traverse.
    private method(Vec3?) onPlane(ui: Ui, axis: int) {
        let d = ray(ui);
        let k = d.dot(axes[axis]);
        if (abs(k) < 1e-4) { return null; }
        let t = center.minus(camera.position).dot(axes[axis]) / k;
        return if (t < 0) null else camera.position.plus(d.times(t));
    }

    private method(double?) angleAt(ui: Ui, axis: int) {
        let p = (onPlane(ui, axis) ?? return null).minus(center);
        return atan2(p.dot(axes[(axis + 2) % 3]), p.dot(axes[(axis + 1) % 3]));
    }
}

method(Color) axisColor(axis: int) { return [rgb(240, 84, 88), rgb(130, 214, 96), rgb(84, 144, 250)][axis]; }

private method(double) toSegment(x: double, y: double, a: Vec3, b: Vec3) {
    let u = b.x - a.x;
    let v = b.y - a.y;
    let l = u * u + v * v;
    let t = if (l < 1e-9) 0 else max(0, min(1, ((x - a.x) * u + (y - a.y) * v) / l));
    let p = a.x + u * t - x;
    let q = a.y + v * t - y;
    return sqrt(p * p + q * q);
}

// Ce vecteur, tourné autour de cet axe.
private method(Vec3) around(v: Vec3, axis: Vec3, turn: double) {
    let c = cos(turn);
    return v.times(c).plus(axis.cross(v).times(sin(turn))).plus(axis.times(axis.dot(v) * (1 - c)));
}
