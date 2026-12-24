"""Cut the game's sounds out of the generated takes.

Reads assets/elevenlabs/sounds.json and writes game/assets/audio/*.ogg:
each sound is one piece of one take, trimmed to its onset, faded, brought to
the loudness of its class and stored as mono Ogg Vorbis. Loops are folded so
that their end runs into their start. Jingles are played with single hits, each
at the speed that gives it its note.

Needs Python 3 and ffmpeg on the path, nothing else.

    python -I tools/audio/build_audio.py            # everything
    python -I tools/audio/build_audio.py vo_ ui_    # only names with these prefixes
"""
import array
import collections
import json
import math
import os
import subprocess
import sys
import tempfile
import wave

ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
SOURCES = os.path.join(ROOT, "assets", "elevenlabs")
OUT = os.path.join(ROOT, "game", "assets", "audio")
RATE = 44100
PEAK_CEILING = 10 ** (-1.0 / 20.0)
LOUD_WINDOW = 0.06  # seconds; the loudest stretch of this length sets the level
MAX_SQUEEZE = 5.0   # dB a limiter may take off the peaks to reach that level


def run(cmd, **kw):
    return subprocess.run(cmd, check=True, capture_output=True, **kw)


def decode(path, start, end, speed):
    """Mono float samples of a piece of a take, with a little room around it."""
    lead = 0.02
    t0 = max(0.0, start - lead)
    filters = ["highpass=f=70"]
    if speed != 1.0:
        # Faster and higher at once, like a tape: small animals, not people.
        filters.append("asetrate=%d" % round(RATE * speed))
    filters.append("aresample=%d" % RATE)
    cmd = ["ffmpeg", "-v", "error", "-ss", "%.3f" % t0, "-t", "%.3f" % (end - t0 + lead),
           "-i", path, "-ac", "1", "-ar", str(RATE), "-af", ",".join(filters),
           "-f", "f32le", "-"]
    a = array.array("f")
    raw = run(cmd).stdout
    a.frombytes(raw[: len(raw) // 4 * 4])
    return a


def db(x):
    return 20.0 * math.log10(max(x, 1e-9))


def loudest(a):
    """RMS of the loudest stretch of LOUD_WINDOW seconds."""
    hop = RATE // 200  # 5 ms
    blocks = []
    for i in range(0, len(a), hop):
        s = 0.0
        for v in a[i:i + hop]:
            s += v * v
        blocks.append(s)
    n = max(1, int(LOUD_WINDOW * RATE / hop))
    if len(blocks) <= n:
        return math.sqrt(sum(blocks) / max(1, len(a)))
    run_sum = sum(blocks[:n])
    best = run_sum
    for i in range(n, len(blocks)):
        run_sum += blocks[i] - blocks[i - n]
        if run_sum > best:
            best = run_sum
    return math.sqrt(best / (n * hop))


def shape(a, opts):
    """Trims to the onset and the last audible moment and fades both ends."""
    peak = max((abs(v) for v in a), default=0.0)
    if peak <= 0.0:
        return a
    start = 0
    if not opts.get("keep_start"):
        thr = max(peak * 10 ** (-34.0 / 20.0), 0.002)
        for i, v in enumerate(a):
            if abs(v) >= thr:
                start = max(0, i - int(0.003 * RATE))
                break
    end = len(a)
    thr = peak * 10 ** (-48.0 / 20.0)
    for i in range(len(a) - 1, start, -1):
        if abs(a[i]) >= thr:
            end = min(len(a), i + int(0.04 * RATE))
            break
    a = a[start:end]
    fin = max(1, int(opts.get("fade_in", 0.002) * RATE))
    fout = max(1, int(min(opts["fade"], len(a) / RATE * 0.8) * RATE))
    for i in range(min(fin, len(a))):
        a[i] *= i / fin
    n = len(a)
    for i in range(min(fout, n)):
        # Half a cosine: no click, and the tail keeps its body for a while.
        a[n - 1 - i] *= 0.5 - 0.5 * math.cos(math.pi * i / fout)
    return a


def bend(a, curve):
    """Plays a recording faster and slower along a curve of [part of its time,
    speed], as a tape would: an even engine howls up and settles again."""
    out = array.array("f")
    n = len(a)
    at = 0.0
    k = 0
    while at < n - 1:
        part = at / n
        while k < len(curve) - 2 and part >= curve[k + 1][0]:
            k += 1
        (t0, v0), (t1, v1) = curve[k], curve[k + 1]
        way = min(1.0, max(0.0, (part - t0) / max(t1 - t0, 1e-6)))
        i = int(at)
        out.append(a[i] + (a[i + 1] - a[i]) * (at - i))
        at += v0 + (v1 - v0) * way
    return out


def limit(a, ceiling):
    """Looks ahead, turns the level down just before a peak and lets it rise again."""
    n = len(a)
    need = [1.0] * n
    hot = False
    for i in range(n):
        m = abs(a[i])
        if m > ceiling:
            need[i] = ceiling / m
            hot = True
    if not hot:
        return a
    look = int(0.0015 * RATE)
    # The lowest gain any of the next `look` samples asks for.
    ahead = [1.0] * n
    q = collections.deque()
    for i in range(n + look):
        if i < n:
            while q and need[q[-1]] >= need[i]:
                q.pop()
            q.append(i)
        j = i - look
        if j >= 0:
            while q[0] < j:
                q.popleft()
            ahead[j] = need[q[0]]
    # Down at once, up slowly.
    rise = 1.0 - math.exp(-1.0 / (0.05 * RATE))
    g = 1.0
    for i in range(n):
        t = ahead[i]
        g = t if t < g else g + (t - g) * rise
        ahead[i] = g
    # Averaging over the look-ahead turns the step down into a ramp, and the
    # result still never exceeds what the sample itself needs.
    total = 0.0
    for i in range(n):
        total += ahead[i]
        if i >= look:
            total -= ahead[i - look]
        a[i] *= total / min(i + 1, look)
    return a


def write_ogg(a, path, channels=1, quality="5"):
    with tempfile.TemporaryDirectory() as tmp:
        wav = os.path.join(tmp, "x.wav")
        with wave.open(wav, "wb") as w:
            w.setnchannels(channels)
            w.setsampwidth(2)
            w.setframerate(RATE)
            ints = array.array("h", (max(-32767, min(32767, int(round(v * 32767.0)))) for v in a))
            w.writeframes(ints.tobytes())
        run(["ffmpeg", "-v", "error", "-y", "-i", wav, "-c:a", "libvorbis", "-q:a", quality,
             "-map_metadata", "-1", "-fflags", "+bitexact", "-flags:a", "+bitexact", path])


def build_sound(entry, classes):
    name, src, t0, t1, cls = entry[:5]
    opts = dict(classes[cls])
    if len(entry) > 5:
        opts.update(entry[5])
    a = decode(os.path.join(SOURCES, src), t0, t1, float(opts.get("speed", 1.0)))
    if "bend" in opts:
        a = bend(a, opts["bend"])
    return finish(name, shape(a, opts), opts)


def build_jingle(spec, classes):
    """Plays the notes of a tune over each other. A note is a hit from a take,
    when it comes, how many semitones above the take it is, and its level.
    `crest`: how far, in dB, a strike may stand out of the ringing."""
    opts = dict(classes[spec["class"]])
    opts.update(spec)
    out = array.array("f", bytes(4 * int(spec["seconds"] * RATE)))
    for src, t0, t1, at, semitones, level in spec["notes"]:
        a = decode(os.path.join(SOURCES, src), t0, t1, 2.0 ** (semitones / 12.0))
        a = shape(a, {"fade": 0.25})
        a = limit(a, loudest(a) * 10 ** (spec["crest"] / 20.0))
        gain = 10 ** (level / 20.0) / max(loudest(a), 1e-9)
        first = int(at * RATE)
        for i in range(min(len(a), len(out) - first)):
            out[first + i] += a[i] * gain
    return finish(spec["out"], shape(out, opts), opts)


def finish(name, a, opts):
    """Brings a sound to the loudness of its class and writes it."""
    peak = max((abs(v) for v in a), default=0.0)
    loud = loudest(a)
    gain = 10 ** (opts["loud"] / 20.0) / max(loud, 1e-9)
    over = db(peak * gain / PEAK_CEILING)
    squeeze = 0.0
    if over > 0.0:
        squeeze = min(over, MAX_SQUEEZE)
        gain *= 10 ** (-(over - squeeze) / 20.0)
    for i in range(len(a)):
        a[i] *= gain
    if squeeze > 0.0:
        a = limit(a, PEAK_CEILING)
    write_ogg(a, os.path.join(OUT, name + ".ogg"))
    peak = max((abs(v) for v in a), default=0.0)
    return name, len(a) / RATE, db(peak), db(loudest(a)), db(gain), squeeze


def build_loop(spec):
    """Joins the parts with crossfades and folds the end into the start."""
    cross = float(spec["cross"])
    with tempfile.TemporaryDirectory() as tmp:
        cmd = ["ffmpeg", "-v", "error", "-y"]
        for src, t0, t1 in spec["parts"]:
            cmd += ["-ss", "%.3f" % t0, "-t", "%.3f" % (t1 - t0), "-i", os.path.join(SOURCES, src)]
        n = len(spec["parts"])
        graph = []
        for i in range(n):
            graph.append("[%d:a]aresample=%d,highpass=f=%d[p%d]" % (i, RATE, spec["highpass"], i))
        last = "p0"
        for i in range(1, n):
            graph.append("[%s][p%d]acrossfade=d=%.3f:c1=qsin:c2=qsin[j%d]" % (last, i, cross, i))
            last = "j%d" % i
        graph.append("[%s]asplit[h0][b0]" % last)
        graph.append("[h0]atrim=0:%.3f,asetpts=PTS-STARTPTS[head]" % cross)
        graph.append("[b0]atrim=start=%.3f,asetpts=PTS-STARTPTS[body]" % cross)
        graph.append("[body][head]acrossfade=d=%.3f:c1=qsin:c2=qsin[o]" % cross)
        wav = os.path.join(tmp, "loop.wav")
        run(cmd + ["-filter_complex", ";".join(graph), "-map", "[o]", "-ac", "2", "-c:a", "pcm_s16le", wav])
        with wave.open(wav, "rb") as w:
            a = array.array("h")
            a.frombytes(w.readframes(w.getnframes()))
            frames = w.getnframes()
        mean = math.sqrt(sum(float(v) * v for v in a) / max(1, len(a))) / 32768.0
        peak = max(abs(v) for v in a) / 32768.0
        gain = 10 ** (spec["mean_db"] / 20.0) / max(mean, 1e-9)
        gain = min(gain, PEAK_CEILING / max(peak, 1e-9))
        out = array.array("f", (v / 32768.0 * gain for v in a))
        write_ogg(out, os.path.join(OUT, spec["out"] + ".ogg"), 2, "4")
        return spec["out"], frames / RATE, db(peak * gain), db(mean * gain), db(gain), 0.0


def main():
    only = sys.argv[1:]
    with open(os.path.join(SOURCES, "sounds.json"), encoding="utf-8") as f:
        spec = json.load(f)
    os.makedirs(OUT, exist_ok=True)
    rows = []
    for entry in spec["sounds"]:
        if only and not any(entry[0].startswith(p) for p in only):
            continue
        rows.append(build_sound(entry, spec["classes"]))
    for tune in spec.get("jingles", []):
        if only and not any(tune["out"].startswith(p) for p in only):
            continue
        rows.append(build_jingle(tune, spec["classes"]))
    for loop in spec.get("loops", []):
        if only and not any(loop["out"].startswith(p) for p in only):
            continue
        rows.append(build_loop(loop))
    print("%-16s %6s %7s %7s %7s %8s" % ("sound", "sec", "peak", "loud", "gain", "limited"))
    for name, secs, peak, loud, gain, squeeze in rows:
        print("%-16s %6.2f %7.1f %7.1f %+7.1f %8s" % (name, secs, peak, loud, gain, "%.1f" % squeeze if squeeze else ""))
    print("%d files in %s" % (len(rows), os.path.relpath(OUT, ROOT)))


if __name__ == "__main__":
    main()
