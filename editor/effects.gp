// Des particules toutes prêtes, à poser dans une scène : un feu, une fumée, une explosion... Chacune se règle ensuite comme on veut.
import editor.editor;
import maths.space;
import particles;
import scene;

method(string[]) effects() { return ["Feu", "Fumée", "Étincelles", "Poussière", "", "Explosion", "Confettis", "", "Pluie", "Neige", "", "Particules simples"]; }

method addEffect(ed: Editor, name: string, parent: Entity?) {
    let put = (name: string, to: Entity?, set: (ParticleSystem) => void) => {
        let e = ed.added(name, to, vec(1, 1, 1), ["ParticleSystem"]);
        set(e.get<ParticleSystem>()!);
        return e;
    };
    // Ce qui part d'un coup, une seule fois.
    let once = (p: ParticleSystem, count: int, life: double) => { p.isLooping = false; p.duration = 0.1; p.rate = 0; p.burst = count; p.lifetime = life; p.spread = 180; p.randomness = 0.8; };
    let e = match (name) {
        "Feu" => {
            let fire = put("Feu", parent, p => {
                p.rate = 45; p.lifetime = 1; p.speed = 1.7; p.spread = 12; p.area = vec(0.3, 0, 0.3); p.size = 0.6; p.endSize = 0.12;
                p.color = rgb(255, 180, 64); p.endColor = rgb(196, 30, 0, 0); p.emission = 1.5; p.turbulence = 0.25; p.randomness = 0.6;
            });
            put("Fumée du feu", fire, p => {
                p.form = ParticleForm.Smoke; p.rate = 7; p.lifetime = 2.6; p.speed = 1.3; p.spread = 10; p.area = vec(0.2, 0, 0.2); p.size = 0.4; p.endSize = 1.5;
                p.color = rgb(70, 66, 64, 110); p.endColor = rgb(120, 120, 120, 0); p.emission = 0; p.turbulence = 0.3; p.spin = 20;
            }).position.y = 0.9;
            let light = ed.added("Lueur du feu", fire, vec(1, 1, 1), ["Light"]);
            light.position.y = 0.7;
            light.get<Light>()!.color = rgb(255, 150, 70);
            give fire;
        }
        "Fumée" => put("Fumée", parent, p => {
            p.form = ParticleForm.Smoke; p.rate = 14; p.lifetime = 4; p.speed = 1.2; p.spread = 8; p.area = vec(0.2, 0, 0.2); p.size = 0.5; p.endSize = 2.2;
            p.color = rgb(190, 190, 190, 170); p.endColor = rgb(215, 215, 215, 0); p.emission = 0; p.turbulence = 0.5; p.spin = 20; p.randomness = 0.5;
        });
        "Étincelles" => put("Étincelles", parent, p => {
            p.form = ParticleForm.Spark; p.rate = 80; p.lifetime = 0.9; p.speed = 5; p.spread = 35; p.size = 0.05; p.endSize = 0.02;
            p.color = rgb(255, 214, 130); p.endColor = rgb(255, 90, 20, 0); p.emission = 4; p.gravityScale = 1; p.drag = 0.6; p.randomness = 0.8;
        });
        "Poussière" => put("Poussière", parent, p => {
            p.form = ParticleForm.Smoke; p.rate = 24; p.lifetime = 1.8; p.speed = 1; p.spread = 65; p.area = vec(0.8, 0.2, 0.8); p.size = 0.6; p.endSize = 1.8;
            p.color = rgb(196, 176, 140, 190); p.endColor = rgb(190, 172, 142, 0); p.emission = 0; p.drag = 1; p.randomness = 0.6;
        });
        "Explosion" => {
            let flash = put("Explosion", parent, p => {
                once(p, 40, 0.5); p.speed = 7; p.drag = 4; p.size = 1.4; p.endSize = 0.4; p.color = rgb(255, 210, 110); p.endColor = rgb(255, 60, 0, 0); p.emission = 3; p.removesEntity = true;
            });
            put("Éclats", flash, p => {
                once(p, 90, 1.2); p.form = ParticleForm.Spark; p.speed = 13; p.drag = 1.2; p.size = 0.08; p.endSize = 0.02; p.gravityScale = 1;
                p.color = rgb(255, 220, 140); p.endColor = rgb(255, 80, 10, 0); p.emission = 5;
            });
            put("Fumée de l'explosion", flash, p => {
                once(p, 24, 2.4); p.form = ParticleForm.Smoke; p.speed = 4; p.drag = 2; p.size = 1; p.endSize = 3; p.gravityScale = -0.05; p.spin = 25;
                p.color = rgb(64, 60, 58, 200); p.endColor = rgb(130, 130, 130, 0); p.emission = 0;
            });
            give flash;
        }
        "Confettis" => put("Confettis", parent, p => {
            once(p, 120, 3.5); p.form = ParticleForm.Square; p.speed = 9; p.spread = 40; p.drag = 1.6; p.gravityScale = 0.3; p.size = 0.1; p.endSize = 0.1; p.spin = 220;
            p.color = rgb(255, 50, 120); p.endColor = rgb(255, 225, 50); p.emission = 0; p.turbulence = 0.3;
        });
        "Pluie" => put("Pluie", parent, p => {
            p.form = ParticleForm.Spark; p.rate = 1800; p.lifetime = 0.8; p.speed = 13; p.spread = 1; p.area = vec(24, 0, 24); p.size = 0.025; p.endSize = 0.025;
            p.color = rgb(190, 205, 225, 120); p.endColor = rgb(190, 205, 225, 120); p.emission = 0; p.randomness = 0.2;
        });
        "Neige" => put("Neige", parent, p => {
            p.rate = 260; p.lifetime = 7; p.speed = 1.4; p.spread = 8; p.area = vec(24, 0, 24); p.size = 0.07; p.endSize = 0.07;
            p.color = rgb(250, 252, 255); p.endColor = rgb(250, 252, 255); p.emission = 0; p.turbulence = 0.9; p.randomness = 0.6;
        });
        else => put("Particules", parent, p => { });
    };
    // Ce qui tombe du ciel part d'en haut, et vers le bas ; une explosion, d'un peu au-dessus du sol.
    if (name is "Pluie" or "Neige") { e.position.y += 10; e.rotation.x = 180; }
    if (parent == null && name is "Étincelles" or "Explosion" or "Confettis") { e.position.y += 1; }
    ed.choose(e, false);
}
