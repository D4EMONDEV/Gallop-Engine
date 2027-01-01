// De petites choses dont les éléments d'écran ont besoin pour se dessiner.
import ui;

// « 3,50 » : ce nombre, avec tant de chiffres après la virgule.
method(string) decimal(x: double, decimals: int) {
    let count = max(0, min(decimals, 6));
    var ten = 1;
    for (let i in 1..count) { ten *= 10; }
    let all = round(abs(x) * ten);
    var rest = "${all % ten}";
    while (rest.length < count) { rest = "0" + rest; }
    return (if (x < 0 && all > 0) "-" else "") + "${all / ten}" + (if (count > 0) "," + rest else "");
}

// Cette couleur, rapprochée d'une autre.
method(Color) toward(c: Color, other: Color, part: double) {
    let one = (a: int, b: int) => round(a + (b - a) * part);
    return rgb(one(c.red(), other.red()), one(c.green(), other.green()), one(c.blue(), other.blue()), c.alpha());
}
method(Color) faded(c: Color, alpha: int) { return rgb(c.red(), c.green(), c.blue(), alpha); }

// Une coche, et une flèche vers le bas, dans un carré de ce côté.
method tick(hud: Hud, x: double, y: double, side: double, color: Color) {
    hud.line(x + side * 0.24, y + side * 0.52, x + side * 0.43, y + side * 0.71, side * 0.12, color);
    hud.line(x + side * 0.43, y + side * 0.71, x + side * 0.77, y + side * 0.32, side * 0.12, color);
}
method chevron(hud: Hud, x: double, y: double, side: double, color: Color) {
    hud.line(x + side * 0.25, y + side * 0.4, x + side * 0.5, y + side * 0.64, side * 0.1, color);
    hud.line(x + side * 0.5, y + side * 0.64, x + side * 0.75, y + side * 0.4, side * 0.1, color);
}
