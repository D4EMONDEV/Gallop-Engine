// La couleur du soleil et du ciel selon l'heure : ce que calcule aussi shaders/sky.glsl, pour ce que le programme doit savoir lui-même.
import maths.space;

// Une couleur d'écran, en lumière.
method(Vec3) lightOf(c: Color) { return vec(pow(c.red() / 255.0, 2.2), pow(c.green() / 255.0, 2.2), pow(c.blue() / 255.0, 2.2)); }

// L'épaisseur d'air vers cette hauteur dans le ciel, ce qu'il reste du soleil, et la couleur du ciel à l'horizon.
private method(double) airTo(up: double, height: double) {
    let degrees = 90 - asin(max(-1.0, min(up, 1.0))) * 180 / PI;
    return height / (max(up, 0.0) + 0.15 * pow(max(93.885 - degrees, 0.5), -1.253));
}

private method(Vec3) byColor(f: (double, double) => double) { return vec(f(0.0058, 0.00065), f(0.0135, 0.00188), f(0.0331, 0.000085)); }

private method(Vec3) sunLeft(sun: Vec3) {
    let high = airTo(sun.y, 8.4) * 0.6;
    let ozone = airTo(sun.y, 16);
    let dust = 0.0044 * airTo(sun.y, 1.25);
    return byColor((air, kept) => exp(-air * high - kept * ozone - dust));
}

private method(double) between(low: double, high: double, x: double) {
    let t = max(0.0, min((x - low) / (high - low), 1.0));
    return t * t * (3 - 2 * t);
}

// La lumière du soleil sur la scène, un peu plus forte que le blanc à midi.
method(Vec3) sunThrough(sun: Vec3) { return sunLeft(sun).times(1.6 * between(-0.05, 0.07, sun.y)); }

// La couleur d'écran du ciel à l'horizon, sur le côté du soleil.
method(Vec3) horizon(sun: Vec3) {
    let left = sunLeft(sun);
    let day = between(-0.16, 0.12, sun.y);
    let high = airTo(0, 8.4);
    let dusty = airTo(0, 1.25);
    let ahead = 0.0796 * 0.42 / pow(1.58, 1.5) * 1.6;
    let sent = byColor((air, kept) => {
        let lost = air * high + 0.004 * dusty;
        return 26 * (air * high * 0.0597 + 0.004 * dusty * ahead) / lost * (1 - exp(-lost)) * day;
    });
    let seen = (c: double, dark: double) => pow(1 - exp(-0.9 * c) + dark, 1 / 2.2);
    return vec(seen(sent.x * left.x, 0.004), seen(sent.y * left.y, 0.006), seen(sent.z * left.z, 0.014));
}
