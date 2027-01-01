// Un pas de jeu, et ce qu'en voit le joueur.
import render.front;
import runtime.view;
import scene;
import ui;

let STEP = 1.0 / 60;                        // un pas de jeu n'est jamais plus long, même quand l'ordinateur peine

// Fait avancer un monde de ce temps, par petits pas.
method advance(world: World, seconds: double) {
    world.begin();
    var left = seconds;
    while (left > 1e-9) {
        let step = min(left, STEP);
        world.update(step);
        left -= step;
    }
    world.sounds?.step(world, seconds);
}

// Montre un monde comme le voit le joueur, dans ce cadre, avec ce que ses composants écrivent par-dessus.
method play(world: World, view: View, front: Front, scale: double, x: double, y: double, width: double, height: double) {
    let eyes = world.every<Camera>();
    if (eyes.length == 0) {
        let text = "Personne ne regarde : il faut un objet avec une caméra (Camera)";
        front.rect(x, y, width, height, Color.Black);
        front.text(x + (width - front.textWidth(text, 16 * scale)) / 2, y + height / 2, text, 16 * scale, Color.Gray);
        return;
    }
    view.draw(world, eyes[0].view(), x, y, width, height);
    front.clip(x, y, width, height);
    let hud = Hud { width: width / scale, height: height / scale,
        write: (a, b, text, size, color) => front.text(x + a * scale, y + b * scale, text, size * scale, color),
        measure: (text, size) => front.textWidth(text, size * scale) / scale,
        fill: (a, b, w, h, radius, color) => front.roundRect(x + a * scale, y + b * scale, w * scale, h * scale, radius * scale, color) };
    for (let p in world.components()) { if (p.isPlaying()) { p.paint(hud); } }
    front.unclip();
}
