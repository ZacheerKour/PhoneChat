// Draws PhoneChat's app glyphs (white shapes on transparent) as 128x128 TGA files in ../icons.
// Run: node make_icons.js   Shapes are signed distance functions over [-1,1], y down.
const fs = require("fs"), path = require("path");
const N = 128, out = path.join(__dirname, "..", "icons");

const len = (x, y) => Math.hypot(x, y);
const circ = (x, y, cx, cy, r) => len(x - cx, y - cy) - r;
const box = (x, y, cx, cy, hx, hy, r = 0) => {
    const qx = Math.abs(x - cx) - hx + r, qy = Math.abs(y - cy) - hy + r;
    return len(Math.max(qx, 0), Math.max(qy, 0)) + Math.min(Math.max(qx, qy), 0) - r;
};
const seg = (x, y, ax, ay, bx, by, r) => {
    const px = x - ax, py = y - ay, dx = bx - ax, dy = by - ay;
    const h = Math.max(0, Math.min(1, (px * dx + py * dy) / (dx * dx + dy * dy)));
    return len(px - dx * h, py - dy * h) - r;
};
const poly = (x, y, v) => { // exact distance to a simple polygon
    let d = Infinity, s = 1;
    for (let i = 0, j = v.length - 1; i < v.length; j = i++) {
        const [ax, ay] = v[j], [bx, by] = v[i];
        const ex = bx - ax, ey = by - ay, wx = x - ax, wy = y - ay;
        const h = Math.max(0, Math.min(1, (wx * ex + wy * ey) / (ex * ex + ey * ey)));
        d = Math.min(d, len(wx - ex * h, wy - ey * h));
        const c1 = y >= ay, c2 = y < by, c3 = ex * wy > ey * wx;
        if ((c1 && c2 && c3) || (!c1 && !c2 && !c3)) s = -s;
    }
    return s * d;
};
const rot = (x, y, a) => [x * Math.cos(a) + y * Math.sin(a), -x * Math.sin(a) + y * Math.cos(a)];
const U = Math.min, cut = (a, b) => Math.max(a, -b);

const G = {
    bubble: (x, y) => cut(cut(cut(U(box(x, y, 0, -0.12, 0.82, 0.56, 0.36), poly(x, y, [[-0.55, 0.2], [-0.1, 0.3], [-0.62, 0.82]])),
        circ(x, y, -0.36, -0.12, 0.11)), circ(x, y, 0, -0.12, 0.11)), circ(x, y, 0.36, -0.12, 0.11)),
    banner: (x, y) => U(seg(x, y, -0.62, -0.88, -0.62, 0.88, 0.08),
        poly(x, y, [[-0.48, -0.8], [0.68, -0.8], [0.68, 0.5], [0.1, 0.18], [-0.48, 0.5]]) - 0.04),
    people: (x, y) => {
        const front = U(circ(x, y, 0.22, -0.28, 0.27), box(x, y, 0.22, 0.52, 0.46, 0.34, 0.3));
        const back = U(circ(x, y, -0.36, -0.42, 0.23), box(x, y, -0.36, 0.3, 0.4, 0.3, 0.26));
        return Math.max(U(front, cut(back, front - 0.1)), y - 0.82);
    },
    pin: (x, y) => cut(U(circ(x, y, 0, -0.28, 0.56), poly(x, y, [[-0.48, 0.0], [0.48, 0.0], [0, 0.88]])), circ(x, y, 0, -0.28, 0.22)),
    bell: (x, y) => U(U(U(circ(x, y, 0, -0.22, 0.5), poly(x, y, [[-0.5, -0.22], [0.5, -0.22], [0.74, 0.5], [-0.74, 0.5]]) - 0.04),
        circ(x, y, 0, 0.7, 0.16)), circ(x, y, 0, -0.76, 0.11)),
    gear: (x, y) => {
        let d = circ(x, y, 0, 0, 0.56);
        for (let i = 0; i < 8; i++) {
            const [rx, ry] = rot(x, y, i * Math.PI / 4);
            d = U(d, box(rx, ry, 0, -0.68, 0.15, 0.18, 0.05));
        }
        return cut(d, circ(x, y, 0, 0, 0.22));
    },
    hash: (x, y) => U(U(seg(x, y, -0.18, -0.78, -0.36, 0.78, 0.1), seg(x, y, 0.36, -0.78, 0.18, 0.78, 0.1)),
        U(seg(x, y, -0.68, -0.27, 0.72, -0.27, 0.1), seg(x, y, -0.72, 0.27, 0.68, 0.27, 0.1))),
    bag: (x, y) => cut(U(U(circ(x, y, 0, 0.28, 0.58), box(x, y, 0, -0.34, 0.2, 0.16, 0.04)),
        poly(x, y, [[-0.42, -0.8], [0.42, -0.8], [0.1, -0.42], [-0.1, -0.42]]) - 0.04), box(x, y, 0, -0.36, 0.34, 0.04)),
    hammer: (x, y) => {
        const [rx, ry] = rot(x, y, -Math.PI / 4);
        return U(box(rx, ry, 0, -0.5, 0.48, 0.18, 0.06), box(rx, ry, 0, 0.18, 0.1, 0.62, 0.08));
    },
    quest: (x, y) => U(seg(x, y, 0, -0.74, 0, 0.26, 0.17), circ(x, y, 0, 0.66, 0.17)),
    plug: (x, y) => U(U(box(x, y, 0, 0.06, 0.44, 0.3, 0.12), U(box(x, y, -0.22, -0.46, 0.08, 0.26, 0.03), box(x, y, 0.22, -0.46, 0.08, 0.26, 0.03))),
        seg(x, y, 0, 0.3, 0, 0.88, 0.1)),
    shield: (x, y) => cut(poly(x, y, [[-0.66, -0.74], [0.66, -0.74], [0.66, 0.02], [0, 0.82], [-0.66, 0.02]]) - 0.08,
        seg(x, y, 0, -0.55, 0, 0.48, 0.06)),
    glass: (x, y) => U(Math.abs(circ(x, y, -0.14, -0.14, 0.46)) - 0.11, seg(x, y, 0.24, 0.24, 0.7, 0.7, 0.15)),
    globe: (x, y) => {
        const inside = circ(x, y, 0, 0, 0.74);
        const lines = U(Math.abs((len(x / 0.34, y / 0.74) - 1) * 0.34), Math.abs(y)) - 0.06; // meridian, equator
        return U(Math.abs(inside) - 0.07, Math.max(lines, inside));
    },
};

function tga(file, sdf) {
    const px = N / 2, buf = Buffer.alloc(18 + N * N * 4);
    buf[2] = 2; buf.writeUInt16LE(N, 12); buf.writeUInt16LE(N, 14); buf[16] = 32; buf[17] = 8; // bottom-left origin
    let o = 18;
    for (let row = N - 1; row >= 0; row--) for (let col = 0; col < N; col++) {
        const x = (col + 0.5) / px - 1, y = (row + 0.5) / px - 1;
        const a = Math.max(0, Math.min(1, 0.5 - sdf(x, y) * px));
        buf[o++] = 255; buf[o++] = 255; buf[o++] = 255; buf[o++] = Math.round(a * 255);
    }
    fs.writeFileSync(file, buf);
}

fs.mkdirSync(out, { recursive: true });
for (const [name, sdf] of Object.entries(G)) tga(path.join(out, name + ".tga"), sdf);
console.log("wrote", Object.keys(G).length, "glyphs to", out);
