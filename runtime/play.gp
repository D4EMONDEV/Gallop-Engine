// Un pas de jeu, et ce qu'en voit le joueur.
import asset.files;
import render.front;
import runtime.view;
import scene;
import ui;
import widgets;

let STEP = 1.0 / 60;                        // le pas de jeu habituel : il n'est jamais plus long, même quand l'ordinateur peine

// Fait avancer un monde de ce temps, par petits pas.
method advance(world: World, seconds: double) {
    world.begin();
    let most = 1.0 / max(10, min(world.ticksPerSecond, 1000));
    var left = seconds;
    while (left > 1e-9) {
        let step = min(left, most);
        world.update(step);
        left -= step;
        world.input.forget();               // ce que l'on vient d'enfoncer ne compte que pour le premier pas
    }
    world.sounds?.step(world, seconds);
}

// Montre un monde comme le voit le joueur, dans ce cadre, avec ce que ses composants écrivent par-dessus, puis les éléments d'écran.
method play(world: World, view: View, front: Front, scale: double, x: double, y: double, width: double, height: double) {
    let eyes = world.every<Camera>();
    let hasScreen = world.group<Widget>().length > 0;
    if (eyes.length == 0 && !hasScreen) {
        let text = "Personne ne regarde : il faut un objet avec une caméra (Camera)";
        front.rect(x, y, width, height, Color.Black);
        front.font(null);
        front.text(x + (width - front.textWidth(text, 16 * scale)) / 2, y + height / 2, text, 16 * scale, Color.Gray);
        return;
    }
    // Un écran d'accueil se passe de caméra.
    if (eyes.length > 0) { view.draw(world, eyes[0].view(), x, y, width, height); } else { front.rect(x, y, width, height, Color.Black); }
    front.clip(x, y, width, height);
    let hud = hudOf(front, view.files, x, y, width, height);
    for (let p in world.components()) { if (p.isPlaying() && !(p is Widget)) { p.paint(hud); } }
    world.screens?.paint(world, hud);
    front.unclip();
}

// De quoi écrire dans ce cadre, en vrais pixels.
method(Hud) hudOf(front: Front, files: Files, x: double, y: double, width: double, height: double) {
    let k = max(1e-6, min(width / HUD_WIDTH, height / HUD_HEIGHT));
    let use = (font: string) => front.font(if (font == "") null else files.font(font));
    return Hud { width: width / k, height: height / k, scale: k, fromX: x, fromY: y,
        write: (a, b, text, size, color, font) => { use(font); front.text(x + a * k, y + b * k, text, size * k, color); },
        measure: (text, size, font) => { use(font); return front.textWidth(text, size * k) / k; },
        tall: (size, font) => { use(font); return front.textHeight(size * k) / k; },
        fill: (a, b, w, h, radius, color) => front.roundRect(x + a * k, y + b * k, w * k, h * k, radius * k, color),
        edge: (a, b, w, h, radius, thickness, color) => front.roundRect(x + a * k, y + b * k, w * k, h * k, radius * k, max(1, thickness * k), color),
        stroke: (a, b, c, d, thickness, color) => front.line(x + a * k, y + b * k, x + c * k, y + d * k, thickness * k, color),
        paste: (file, a, b, w, h, color) => { if (let i = files.image(file)) { front.image(i, x + a * k, y + b * k, w * k, h * k, color); } },
        sizeOf: file => { let i = files.image(file) ?? return null; return [double(i.width), double(i.height)]; } };
}
