// Ce qui empêche les masses de se traverser et de glisser. Chaque pas de jeu se fait en quatre petits, chacun corrigeant un peu les vitesses : une pile tient
// ainsi droite sans trembler. Un contact est un ressort très raide et bien amorti, puis une seconde passe retire la vitesse que ce ressort a donnée.
import maths.space;
import physics.pair;
import physics.piece;

let LITTLE = 1.0 / 240;                     // la durée d'un petit pas
private let STIFF = 30.0;                   // combien de fois par seconde ce ressort va et vient
private let DAMP = 10.0;                    // et combien il s'amortit : 1 suffirait à ne pas rebondir
private let OUT = 3.0;                      // à quelle vitesse, au plus, deux masses mêlées se séparent
private let LIVELY = 0.7;                   // un choc plus lent ne rebondit pas
private let ROLLING = 0.03;                // ce qui roule finit par s'arrêter
private let FASTEST = 500.0;

// Un ressort, pour un petit pas de cette durée.
struct Spring {
    pull: double;                           // la part de l'écart rattrapée par seconde
    mass: double;
    slack: double;
}
method(Spring) spring(often: double, damp: double, h: double) {
    let w = 2 * PI * often;
    let a = 2 * damp + h * w;
    let b = h * w * a;
    return Spring { pull: w / a, mass: b / (1 + b), slack: 1 / (1 + b) };
}

// Ce qui tient deux masses ensemble autrement qu'en se touchant : une suspension.
abstract class Link {
    abstract method(Mass) first();
    abstract method(Mass) second();
    abstract method prepare(h: double);
    abstract method warm(h: double);
    abstract method solve(h: double, isFirm: bool);
}

class Solver {
    // `masses` : celles qui bougent ; `contacts` : ceux dont une masse bouge.
    method solve(masses: Mass[], contacts: Contact[], links: Link[], seconds: double, gravity: double) {
        let steps = max(1, round(seconds / LITTLE + 0.3));
        let h = seconds / steps;
        let often = min(STIFF, 0.25 / h);
        let soft = spring(often, DAMP, h);
        let firm = spring(2 * often, DAMP, h);
        for (let m in masses) { m.dx = 0; m.dy = 0; m.dz = 0; m.ax = 0; m.ay = 0; m.az = 0; }
        for (let c in contacts) { prepare(c); }
        for (let l in links) { l.prepare(h); }
        for (let i in 1..steps) {
            for (let m in masses) { if (m.isFree()) { fall(m, h, gravity); } }
            for (let c in contacts) { warm(c); }
            for (let l in links) { l.warm(h); }
            for (let l in links) { l.solve(h, true); }
            for (let c in contacts) { hold(c, h, if (c.a.isFree() && c.b.isFree()) soft else firm, true); }
            for (let m in masses) {
                m.dx += m.vx * h; m.dy += m.vy * h; m.dz += m.vz * h;
                m.ax += m.wx * h; m.ay += m.wy * h; m.az += m.wz * h;
            }
            for (let l in links) { l.solve(h, false); }
            for (let c in contacts) { hold(c, h, soft, false); }
        }
        for (let c in contacts) { if (c.bounce > 0) { bounce(c); } }
        for (let c in contacts) { shift(c); }
        for (let m in masses) { m.path += sqrt(m.dx * m.dx + m.dy * m.dy + m.dz * m.dz) + sqrt(m.ax * m.ax + m.ay * m.ay + m.az * m.az) * m.wide; }
    }

    private method fall(m: Mass, h: double, gravity: double) {
        let slow = 1 / (1 + h * m.drag);
        m.vx = (m.vx + m.pull.x * h) * slow;
        m.vy = (m.vy + (m.pull.y - gravity * m.gravity) * h) * slow;
        m.vz = (m.vz + m.pull.z * h) * slow;
        m.wx *= slow; m.wy *= slow; m.wz *= slow;
        let speed = m.vx * m.vx + m.vy * m.vy + m.vz * m.vz;
        if (speed > FASTEST * FASTEST) { let k = FASTEST / sqrt(speed); m.vx *= k; m.vy *= k; m.vz *= k; }
    }

    private method prepare(c: Contact) {
        let a = c.a;
        let b = c.b;
        let n = c.way;
        let ease = a.ease + b.ease;
        var middle = Vec3 { };
        var wa = Vec3 { };
        var wb = Vec3 { };
        for (let i in 0..<c.count) { middle = middle.plus(c.spots[i].place); }
        middle = middle.times(1.0 / c.count);
        for (let i in 0..<c.count) {
            let s = c.spots[i];
            let p = s.place;
            let rax = p.x - a.place.x; let ray = p.y - a.place.y; let raz = p.z - a.place.z;
            let rbx = p.x - b.place.x; let rby = p.y - b.place.y; let rbz = p.z - b.place.z;
            s.ax = ray * n.z - raz * n.y; s.ay = raz * n.x - rax * n.z; s.az = rax * n.y - ray * n.x;
            s.bx = rby * n.z - rbz * n.y; s.by = rbz * n.x - rbx * n.z; s.bz = rbx * n.y - rby * n.x;
            s.tax = a.xx * s.ax + a.xy * s.ay + a.xz * s.az;
            s.tay = a.xy * s.ax + a.yy * s.ay + a.yz * s.az;
            s.taz = a.xz * s.ax + a.yz * s.ay + a.zz * s.az;
            s.tbx = b.xx * s.bx + b.xy * s.by + b.xz * s.bz;
            s.tby = b.xy * s.bx + b.yy * s.by + b.yz * s.bz;
            s.tbz = b.xz * s.bx + b.yz * s.by + b.zz * s.bz;
            let k = ease + s.ax * s.tax + s.ay * s.tay + s.az * s.taz + s.bx * s.tbx + s.by * s.tby + s.bz * s.tbz;
            s.ease = if (k > 0) 1 / k else 0;
            s.most = 0;
            wa = Vec3 { x: wa.x + s.ax, y: wa.y + s.ay, z: wa.z + s.az };
            wb = Vec3 { x: wb.x + s.bx, y: wb.y + s.by, z: wb.z + s.bz };
            s.lever = p.distance(middle);
            s.before = n.x * (b.vx - a.vx) + n.y * (b.vy - a.vy) + n.z * (b.vz - a.vz)
                + s.bx * b.wx + s.by * b.wy + s.bz * b.wz - s.ax * a.wx - s.ay * a.wy - s.az * a.wz;
        }
        let whole = ease + (wa.dot(turned(a, wa)) + wb.dot(turned(b, wb))) / (c.count * c.count);
        c.wholeEase = if (whole > 0) 1 / whole else 0;
        let ra = middle.minus(a.place);
        let rb = middle.minus(b.place);
        c.rax = ra.x; c.ray = ra.y; c.raz = ra.z;
        c.rbx = rb.x; c.rby = rb.y; c.rbz = rb.z;
        let au = ra.cross(c.u); let av = ra.cross(c.v);
        let bu = rb.cross(c.u); let bv = rb.cross(c.v);
        let iau = turned(a, au); let iav = turned(a, av);
        let ibu = turned(b, bu); let ibv = turned(b, bv);
        let uu = ease + au.dot(iau) + bu.dot(ibu);
        let vv = ease + av.dot(iav) + bv.dot(ibv);
        let uv = au.dot(iav) + bu.dot(ibv);
        let d = uu * vv - uv * uv;
        if (d > 0) { c.kuu = vv / d; c.kvv = uu / d; c.kuv = -uv / d; } else { c.kuu = 0; c.kvv = 0; c.kuv = 0; }
        let spin = n.dot(turned(a, n)) + n.dot(turned(b, n));
        c.twistEase = if (spin > 0) 1 / spin else 0;
        let roll = max(a.xx + b.xx, max(a.yy + b.yy, a.zz + b.zz));
        c.rollEase = if (roll > 0) 1 / roll else 0;
    }

    private static method(Vec3) turned(m: Mass, t: Vec3) {
        return Vec3 { x: m.xx * t.x + m.xy * t.y + m.xz * t.z, y: m.xy * t.x + m.yy * t.y + m.yz * t.z, z: m.xz * t.x + m.yz * t.y + m.zz * t.z };
    }

    // Redonne d'emblée ce qui a suffi au pas d'avant.
    private method warm(c: Contact) {
        let a = c.a;
        let b = c.b;
        let n = c.way;
        var sum = 0.0;
        var ax = 0.0; var ay = 0.0; var az = 0.0;
        var bx = 0.0; var by = 0.0; var bz = 0.0;
        for (let i in 0..<c.count) {
            let s = c.spots[i];
            let p = s.push;
            sum += p;
            ax += s.tax * p; ay += s.tay * p; az += s.taz * p;
            bx += s.tbx * p; by += s.tby * p; bz += s.tbz * p;
        }
        let px = c.u.x * c.slideU + c.v.x * c.slideV;
        let py = c.u.y * c.slideU + c.v.y * c.slideV;
        let pz = c.u.z * c.slideU + c.v.z * c.slideV;
        let qx = n.x * sum + px; let qy = n.y * sum + py; let qz = n.z * sum + pz;
        let tx = n.x * c.twist + c.roll.x; let ty = n.y * c.twist + c.roll.y; let tz = n.z * c.twist + c.roll.z;
        a.vx -= a.ease * qx; a.vy -= a.ease * qy; a.vz -= a.ease * qz;
        b.vx += b.ease * qx; b.vy += b.ease * qy; b.vz += b.ease * qz;
        let ux = c.ray * pz - c.raz * py + tx; let uy = c.raz * px - c.rax * pz + ty; let uz = c.rax * py - c.ray * px + tz;
        a.wx -= ax + a.xx * ux + a.xy * uy + a.xz * uz;
        a.wy -= ay + a.xy * ux + a.yy * uy + a.yz * uz;
        a.wz -= az + a.xz * ux + a.yz * uy + a.zz * uz;
        let wx = c.rby * pz - c.rbz * py + tx; let wy = c.rbz * px - c.rbx * pz + ty; let wz = c.rbx * py - c.rby * px + tz;
        b.wx += bx + b.xx * wx + b.xy * wy + b.xz * wz;
        b.wy += by + b.xy * wx + b.yy * wy + b.yz * wz;
        b.wz += bz + b.xz * wx + b.yz * wy + b.zz * wz;
    }

    // `isFirm` : le ressort rattrape aussi l'écart ; sinon, on ne regarde que les vitesses.
    private method hold(c: Contact, h: double, soft: Spring, isFirm: bool) {
        let a = c.a;
        let b = c.b;
        var vax = a.vx; var vay = a.vy; var vaz = a.vz;
        var wax = a.wx; var way = a.wy; var waz = a.wz;
        var vbx = b.vx; var vby = b.vy; var vbz = b.vz;
        var wbx = b.wx; var wby = b.wy; var wbz = b.wz;
        let ea = a.ease;
        let eb = b.ease;
        let n = c.way;

        var sum = 0.0;
        var reach = 0.0;
        for (let i in 0..<c.count) { let s = c.spots[i]; sum += s.push; reach += s.push * s.lever; }

        // Sans appui, ce qui retenait encore du pas d'avant doit aussi être rendu.
        if (sum > 0 || c.slideU != 0 || c.slideV != 0 || c.twist != 0 || c.roll != Vec3 { }) {
            // Rouler.
            if (c.radius > 0) {
                let most = ROLLING * c.radius * sum;
                let old = c.roll;
                var next = Vec3 { x: old.x - c.rollEase * (wbx - wax), y: old.y - c.rollEase * (wby - way), z: old.z - c.rollEase * (wbz - waz) };
                let l = next.length();
                if (l > most) { next = next.times(most / l); }
                c.roll = next;
                let x = next.x - old.x; let y = next.y - old.y; let z = next.z - old.z;
                wax -= a.xx * x + a.xy * y + a.xz * z; way -= a.xy * x + a.yy * y + a.yz * z; waz -= a.xz * x + a.yz * y + a.zz * z;
                wbx += b.xx * x + b.xy * y + b.xz * z; wby += b.xy * x + b.yy * y + b.yz * z; wbz += b.xz * x + b.yz * y + b.zz * z;
            }
            // Pivoter sur place.
            if (c.count > 1) {
                let most = c.grip * reach;
                let old = c.twist;
                c.twist = max(-most, min(most, old - c.twistEase * (n.x * (wbx - wax) + n.y * (wby - way) + n.z * (wbz - waz))));
                let k = c.twist - old;
                let x = n.x * k; let y = n.y * k; let z = n.z * k;
                wax -= a.xx * x + a.xy * y + a.xz * z; way -= a.xy * x + a.yy * y + a.yz * z; waz -= a.xz * x + a.yz * y + a.zz * z;
                wbx += b.xx * x + b.xy * y + b.xz * z; wby += b.xy * x + b.yy * y + b.yz * z; wbz += b.xz * x + b.yz * y + b.zz * z;
            }
            // Glisser.
            let rax = c.rax; let ray = c.ray; let raz = c.raz;
            let rbx = c.rbx; let rby = c.rby; let rbz = c.rbz;
            let x = vbx + wby * rbz - wbz * rby - vax - way * raz + waz * ray;
            let y = vby + wbz * rbx - wbx * rbz - vay - waz * rax + wax * raz;
            let z = vbz + wbx * rby - wby * rbx - vaz - wax * ray + way * rax;
            let u = c.u;
            let v = c.v;
            let back = if (isFirm) soft.pull else 0;
            let su = x * u.x + y * u.y + z * u.z + back * c.driftU;
            let sv = x * v.x + y * v.y + z * v.z + back * c.driftV;
            let oldU = c.slideU;
            let oldV = c.slideV;
            var newU = oldU - c.kuu * su - c.kuv * sv;
            var newV = oldV - c.kuv * su - c.kvv * sv;
            let most = c.grip * sum;
            let square = newU * newU + newV * newV;
            c.isSliding = square > most * most;
            if (c.isSliding) { let k = most / sqrt(square); newU *= k; newV *= k; }
            c.slideU = newU;
            c.slideV = newV;
            let du = newU - oldU;
            let dv = newV - oldV;
            let px = u.x * du + v.x * dv; let py = u.y * du + v.y * dv; let pz = u.z * du + v.z * dv;
            vax -= ea * px; vay -= ea * py; vaz -= ea * pz;
            vbx += eb * px; vby += eb * py; vbz += eb * pz;
            let tx = ray * pz - raz * py; let ty = raz * px - rax * pz; let tz = rax * py - ray * px;
            wax -= a.xx * tx + a.xy * ty + a.xz * tz; way -= a.xy * tx + a.yy * ty + a.yz * tz; waz -= a.xz * tx + a.yz * ty + a.zz * tz;
            let qx = rby * pz - rbz * py; let qy = rbz * px - rbx * pz; let qz = rbx * py - rby * px;
            wbx += b.xx * qx + b.xy * qy + b.xz * qz; wby += b.xy * qx + b.yy * qy + b.yz * qz; wbz += b.xz * qx + b.yz * qy + b.zz * qz;
        }

        // Ne pas se traverser.
        let dx = b.dx - a.dx; let dy = b.dy - a.dy; let dz = b.dz - a.dz;
        let far = n.x * dx + n.y * dy + n.z * dz;
        if (c.count > 1) {
            // Ce que tous ses points ont en commun, d'un seul coup : une caisse qui tombe à plat reste à plat, et le poids d'une pile descend plus vite.
            var least = 1e300;
            for (let i in 0..<c.count) {
                let s = c.spots[i];
                let gap = s.gap + far + s.bx * b.ax + s.by * b.ay + s.bz * b.az - s.ax * a.ax - s.ay * a.ay - s.az * a.az;
                let speed = n.x * (vbx - vax) + n.y * (vby - vay) + n.z * (vbz - vaz) + s.bx * wbx + s.by * wby + s.bz * wbz - s.ax * wax - s.ay * way - s.az * waz;
                least = min(least, -speed - (if (gap > 0) gap / h else if (isFirm) max(soft.pull * gap, -OUT) else 0));
            }
            if (least > 0) {
                let k = least * c.wholeEase;
                let each = k / c.count;
                for (let i in 0..<c.count) {
                    let s = c.spots[i];
                    s.push += each;
                    s.most = max(s.most, s.push);
                    wax -= s.tax * each; way -= s.tay * each; waz -= s.taz * each;
                    wbx += s.tbx * each; wby += s.tby * each; wbz += s.tbz * each;
                }
                vax -= n.x * k * ea; vay -= n.y * k * ea; vaz -= n.z * k * ea;
                vbx += n.x * k * eb; vby += n.y * k * eb; vbz += n.z * k * eb;
            }
        }
        for (let i in 0..<c.count) {
            let s = c.spots[i];
            let gap = s.gap + far + s.bx * b.ax + s.by * b.ay + s.bz * b.az - s.ax * a.ax - s.ay * a.ay - s.az * a.az;
            var bias = 0.0;
            var mass = 1.0;
            var slack = 0.0;
            if (gap > 0) { bias = gap / h; } else if (isFirm) { bias = max(soft.pull * gap, -OUT); mass = soft.mass; slack = soft.slack; }
            let speed = n.x * (vbx - vax) + n.y * (vby - vay) + n.z * (vbz - vaz) + s.bx * wbx + s.by * wby + s.bz * wbz - s.ax * wax - s.ay * way - s.az * waz;
            let old = s.push;
            let push = max(0, old - s.ease * mass * (speed + bias) - slack * old);
            let k = push - old;
            s.push = push;
            s.most = max(s.most, push);
            let ka = k * ea;
            let kb = k * eb;
            vax -= n.x * ka; vay -= n.y * ka; vaz -= n.z * ka;
            vbx += n.x * kb; vby += n.y * kb; vbz += n.z * kb;
            wax -= s.tax * k; way -= s.tay * k; waz -= s.taz * k;
            wbx += s.tbx * k; wby += s.tby * k; wbz += s.tbz * k;
        }
        a.vx = vax; a.vy = vay; a.vz = vaz; a.wx = wax; a.wy = way; a.wz = waz;
        b.vx = vbx; b.vy = vby; b.vz = vbz; b.wx = wbx; b.wy = wby; b.wz = wbz;
    }

    // Où en est l'écart de chaque point, à la fin du pas : tant que les deux masses n'ont presque pas bougé, il n'y a rien d'autre à refaire.
    private method shift(c: Contact) {
        let a = c.a;
        let b = c.b;
        let far = c.way.x * (b.dx - a.dx) + c.way.y * (b.dy - a.dy) + c.way.z * (b.dz - a.dz);
        for (let i in 0..<c.count) { let s = c.spots[i]; s.gap += far + s.bx * b.ax + s.by * b.ay + s.bz * b.az - s.ax * a.ax - s.ay * a.ay - s.az * a.az; }
        if (c.isSliding) { c.driftU = 0; c.driftV = 0; return; }
        let x = b.dx + b.ay * c.rbz - b.az * c.rby - a.dx - a.ay * c.raz + a.az * c.ray;
        let y = b.dy + b.az * c.rbx - b.ax * c.rbz - a.dy - a.az * c.rax + a.ax * c.raz;
        let z = b.dz + b.ax * c.rby - b.ay * c.rbx - a.dz - a.ax * c.ray + a.ay * c.rax;
        c.driftU += x * c.u.x + y * c.u.y + z * c.u.z;
        c.driftV += x * c.v.x + y * c.v.y + z * c.v.z;
    }

    // Rend une part de la vitesse d'avant le choc.
    private method bounce(c: Contact) {
        let a = c.a;
        let b = c.b;
        let n = c.way;
        for (let i in 0..<c.count) {
            let s = c.spots[i];
            if (s.before > -LIVELY || s.most == 0) { continue; }
            let speed = n.x * (b.vx - a.vx) + n.y * (b.vy - a.vy) + n.z * (b.vz - a.vz) + s.bx * b.wx + s.by * b.wy + s.bz * b.wz - s.ax * a.wx - s.ay * a.wy - s.az * a.wz;
            let old = s.push;
            s.push = max(0, old - s.ease * (speed + c.bounce * s.before));
            let k = s.push - old;
            a.vx -= n.x * k * a.ease; a.vy -= n.y * k * a.ease; a.vz -= n.z * k * a.ease;
            b.vx += n.x * k * b.ease; b.vy += n.y * k * b.ease; b.vz += n.z * k * b.ease;
            a.wx -= s.tax * k; a.wy -= s.tay * k; a.wz -= s.taz * k;
            b.wx += s.tbx * k; b.wy += s.tby * k; b.wz += s.tbz * k;
        }
    }
}
