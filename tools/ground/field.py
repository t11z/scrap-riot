"""Building blocks for ground that repeats without a seam: noise, cracks,
stones and blades of grass, all as numbers in numpy arrays.

A field is a square array over a tile of `span` metres; row 0 lies north,
column 0 west. Whatever leaves the tile on one side comes in on the other.
"""

import math

import numpy as np


class Tile:
    def __init__(self, span, n, seed):
        self.span = span
        self.n = n
        self.rng = np.random.default_rng(seed)
        self.step = span / n
        at = (np.arange(n, dtype=np.float32) + 0.5) * self.step
        self.x, self.z = np.meshgrid(at, at)
        f = np.fft.fftfreq(n, d=self.step).astype(np.float32)
        r = np.fft.rfftfreq(n, d=self.step).astype(np.float32)
        self.freq = np.sqrt(f[:, None] ** 2 + r[None, :] ** 2)

    def noise(self, longest, shortest, slope=1.0):
        """Smooth noise with waves between two lengths in metres; `slope`
        says how fast the short ones get weaker. Mean 0, spread 1."""
        white = np.fft.rfft2(self.rng.standard_normal((self.n, self.n), dtype=np.float32))
        f = np.maximum(self.freq, 1e-6)
        lo, hi = 1.0 / longest, 1.0 / shortest
        band = f ** -(1.0 + slope)
        band *= 1.0 / (1.0 + (lo / f) ** 8) / (1.0 + (f / hi) ** 8)
        band[0, 0] = 0.0
        out = np.fft.irfft2(white * band, s=(self.n, self.n)).astype(np.float32)
        return out / max(float(out.std()), 1e-9)

    def cells(self, count, warp_x=0.0, warp_z=0.0, jitter=1.0):
        """Splits the tile into count x count odd-shaped cells. Returns the
        distance to the edge of the cell in metres and the number of the cell."""
        c = count
        px = (np.arange(c)[None, :] + 0.5 + (self.rng.random((c, c)) - 0.5) * jitter).astype(np.float32)
        pz = (np.arange(c)[:, None] + 0.5 + (self.rng.random((c, c)) - 0.5) * jitter).astype(np.float32)
        gx = (self.x + warp_x) / self.span * c
        gz = (self.z + warp_z) / self.span * c
        ix, iz = np.floor(gx).astype(np.int32), np.floor(gz).astype(np.int32)
        best = np.full(gx.shape, 9e9, np.float32)
        nx, nz = np.zeros_like(best), np.zeros_like(best)
        who = np.zeros(gx.shape, np.int32)
        for dz in (-1, 0, 1):
            for dx in (-1, 0, 1):
                jx, jz = (ix + dx) % c, (iz + dz) % c
                ox = px[jz, jx] + (ix + dx - jx) - gx
                oz = pz[jz, jx] + (iz + dz - jz) - gz
                d = ox * ox + oz * oz
                near = d < best
                best[near], nx[near], nz[near] = d[near], ox[near], oz[near]
                who[near] = (jz * c + jx)[near]
        edge = np.full(gx.shape, 9e9, np.float32)
        for dz in (-2, -1, 0, 1, 2):
            for dx in (-2, -1, 0, 1, 2):
                jx, jz = (ix + dx) % c, (iz + dz) % c
                ox = px[jz, jx] + (ix + dx - jx) - gx
                oz = pz[jz, jx] + (iz + dz - jz) - gz
                wx, wz = ox - nx, oz - nz
                length = np.sqrt(wx * wx + wz * wz)
                ok = length > 1e-4
                d = np.where(ok, ((ox + nx) * 0.5 * wx + (oz + nz) * 0.5 * wz) / np.maximum(length, 1e-4), 9e9)
                edge = np.minimum(edge, d)
        return edge * (self.span / c), who

    def read(self, field, x, z):
        """The value of a field at places in metres."""
        i = np.floor(np.asarray(z) / self.step).astype(int) % self.n
        j = np.floor(np.asarray(x) / self.step).astype(int) % self.n
        return field[i, j]

    def scatter(self, amount, mask=None, apart=0.0):
        """Places for `amount` things, more where the mask is high."""
        got = np.empty((0, 2), np.float32)
        tries = 0
        while len(got) < amount and tries < 60:
            p = self.rng.random((amount * 2, 2)).astype(np.float32) * self.span
            if mask is not None:
                p = p[self.rng.random(len(p)) < self.read(mask, p[:, 0], p[:, 1])]
            got = np.concatenate([got, p])
            tries += 1
        got = got[:amount]
        if apart > 0.0:
            keep = []
            grid = {}
            c = max(int(self.span / apart), 1)
            for i, (x, z) in enumerate(got):
                a, b = int(x / self.span * c), int(z / self.span * c)
                ok = True
                for da in (-1, 0, 1):
                    for db in (-1, 0, 1):
                        for k in grid.get(((a + da) % c, (b + db) % c), ()):
                            dx = abs(got[k, 0] - x)
                            dz = abs(got[k, 1] - z)
                            dx, dz = min(dx, self.span - dx), min(dz, self.span - dz)
                            if dx * dx + dz * dz < apart * apart:
                                ok = False
                if ok:
                    grid.setdefault((a, b), []).append(i)
                    keep.append(i)
            got = got[keep]
        return got


def smooth(lo, hi, x):
    t = np.clip((x - lo) / (hi - lo), 0.0, 1.0)
    return t * t * (3.0 - 2.0 * t)


def mix(a, b, t):
    a, b = np.asarray(a, np.float32), np.asarray(b, np.float32)
    if t.ndim < max(a.ndim, b.ndim) or a.shape[-1:] == (3,):
        t = t[..., None]
    return a * (1.0 - t) + b * t


# --- Loose things: corners (n x 3, y up), triangles (m x 3), colours (n x 3) ----

def ball(level):
    """A round body of triangles, all about the same size."""
    g = (1.0 + math.sqrt(5.0)) / 2.0
    v = [(-1, g, 0), (1, g, 0), (-1, -g, 0), (1, -g, 0), (0, -1, g), (0, 1, g), (0, -1, -g), (0, 1, -g), (g, 0, -1), (g, 0, 1), (-g, 0, -1), (-g, 0, 1)]
    v = [np.array(p) / np.linalg.norm(p) for p in v]
    f = [(0, 11, 5), (0, 5, 1), (0, 1, 7), (0, 7, 10), (0, 10, 11), (1, 5, 9), (5, 11, 4), (11, 10, 2), (10, 7, 6), (7, 1, 8),
         (3, 9, 4), (3, 4, 2), (3, 2, 6), (3, 6, 8), (3, 8, 9), (4, 9, 5), (2, 4, 11), (6, 2, 10), (8, 6, 7), (9, 8, 1)]
    for _ in range(level):
        mids = {}
        out = []

        def mid(a, b):
            key = (min(a, b), max(a, b))
            if key not in mids:
                m = v[a] + v[b]
                v.append(m / np.linalg.norm(m))
                mids[key] = len(v) - 1
            return mids[key]

        for a, b, c in f:
            ab, bc, ca = mid(a, b), mid(b, c), mid(c, a)
            out += [(a, ab, ca), (b, bc, ab), (c, ca, bc), (ab, bc, ca)]
        f = out
    return np.array(v, np.float32), np.array(f, np.int32)


def rocks(rng, kinds, level):
    """Chunky stones: a ball with flat faces struck off."""
    base, faces = ball(level)
    out = []
    for _ in range(kinds):
        v = base.copy()
        for _ in range(rng.integers(9, 16)):
            n = rng.standard_normal(3)
            n /= np.linalg.norm(n)
            d = rng.uniform(0.55, 0.88)
            over = v @ n - d
            v -= np.maximum(over, 0.0)[:, None] * n * 0.92
        v *= rng.uniform(0.75, 1.25, 3) * np.array([1.0, 0.72, 1.0])
        out.append((v.astype(np.float32), faces))
    return out


def turns(rng, count, lean=0.0):
    """Turned axes for `count` things: any way round, leaning up to `lean`."""
    a = rng.random(count) * 2.0 * math.pi
    b = rng.random(count) * 2.0 * math.pi
    t = rng.random(count) * lean
    ca, sa = np.cos(a), np.sin(a)
    m = np.zeros((count, 3, 3), np.float32)
    m[:, 0, 0], m[:, 0, 2], m[:, 1, 1], m[:, 2, 0], m[:, 2, 2] = ca, sa, 1.0, -sa, ca
    ax = np.stack([np.cos(b), np.zeros(count), np.sin(b)], axis=1)
    k = np.zeros((count, 3, 3), np.float32)
    k[:, 0, 1], k[:, 0, 2], k[:, 1, 0], k[:, 1, 2], k[:, 2, 0], k[:, 2, 1] = -ax[:, 2], ax[:, 1], ax[:, 2], -ax[:, 0], -ax[:, 1], ax[:, 0]
    r = np.eye(3)[None] + np.sin(t)[:, None, None] * k + (1.0 - np.cos(t))[:, None, None] * (k @ k)
    return (r @ m).astype(np.float32)


def place(shape, at, turn, scale, colour):
    """Many copies of one shape as a single body. `at` n x 3, `turn`
    n x 3 x 3, `scale` n or n x 3, `colour` n x 3 or n x corners x 3."""
    v, f = shape
    scale = np.asarray(scale, np.float32)
    if scale.ndim == 1:
        scale = np.repeat(scale[:, None], 3, axis=1)
    p = np.einsum("nij,nkj->nki", turn, v[None] * scale[:, None, :]) + np.asarray(at, np.float32)[:, None, :]
    k = len(v)
    faces = (f[None] + (np.arange(len(at), dtype=np.int32) * k)[:, None, None]).reshape(-1, 3)
    colour = np.asarray(colour, np.float32)
    if colour.ndim == 2:
        colour = np.repeat(colour[:, None, :], k, axis=1)
    return p.reshape(-1, 3).astype(np.float32), faces, colour.reshape(-1, 3)


def merge(bodies):
    vs, fs, cs, base = [], [], [], 0
    for v, f, c in bodies:
        vs.append(v)
        fs.append(f + base)
        cs.append(c)
        base += len(v)
    return np.concatenate(vs), np.concatenate(fs), np.concatenate(cs)


def blades(rng, at, height, width, lean, colour, bend=0.6, parts=4):
    """Blades of grass: narrow strips that bend over. `at` n x 3; the other
    values one per blade; `colour` n x 3, darker towards the foot."""
    n = len(at)
    way = rng.random(n) * 2.0 * math.pi
    out = np.stack([np.cos(way), np.zeros(n), np.sin(way)], axis=1)
    side = np.stack([-np.sin(way), np.zeros(n), np.cos(way)], axis=1)
    v = np.empty((n, (parts + 1) * 2, 3), np.float32)
    c = np.empty((n, (parts + 1) * 2, 3), np.float32)
    for i in range(parts + 1):
        t = i / parts
        ang = lean + bend * t * rng.uniform(0.6, 1.4, n)
        reach = np.sin(ang) * height * t
        up = np.cos(ang) * height * t
        mid = at + out * reach[:, None] + np.array([0.0, 1.0, 0.0]) * up[:, None]
        w = width * (1.0 - t ** 2.2) * 0.5 + 0.001
        v[:, i * 2] = mid - side * w[:, None]
        v[:, i * 2 + 1] = mid + side * w[:, None]
        shade = 0.45 + 0.65 * t
        c[:, i * 2] = c[:, i * 2 + 1] = colour * shade
    f = []
    for i in range(parts):
        a = i * 2
        f += [(a, a + 1, a + 3), (a, a + 3, a + 2)]
    f = np.array(f, np.int32)
    faces = (f[None] + (np.arange(n, dtype=np.int32) * (parts + 1) * 2)[:, None, None]).reshape(-1, 3)
    return v.reshape(-1, 3), faces, c.reshape(-1, 3)
