"""Cut what the coach says out of the recordings.

Reads assets/elevenlabs/voice.json. It names the recordings of each language
and the texts that are spoken in each of them one after the other, as keys of
game/i18n/strings.csv, with a long pause in between. Writes
game/assets/voice/LANGUAGE/KEY.ogg and game/assets/voice/lines.json, which
tells for every line what is said and how long it takes.

A changed text needs a new recording: tests/tutorial_tests.gd compares the two.

Needs Python 3 and ffmpeg on the path, nothing else.

    python -I tools/audio/build_voice.py [CUT_LIST.json] [OUT_DIR]
"""
import array
import csv
import json
import math
import os
import re
import subprocess
import sys

ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
SOURCES = os.path.join(ROOT, "assets", "elevenlabs")
RATE = 44100
HOP = RATE // 100          # 10 ms
QUIET_DB = -40.0           # below the loudest stretch: nobody speaks
LEAD, TAIL = 0.05, 0.16    # seconds kept before and after the words
LOUDNESS = -17.0           # LUFS
PEAK = -1.5                # dB


def run(cmd, **kw):
    return subprocess.run(cmd, check=True, capture_output=True, **kw)


def decode(path):
    raw = run(["ffmpeg", "-v", "error", "-i", path, "-ac", "1", "-ar", str(RATE),
               "-af", "highpass=f=70", "-f", "f32le", "-"]).stdout
    a = array.array("f")
    a.frombytes(raw[: len(raw) // 4 * 4])
    return a


def levels(a):
    out = []
    for i in range(0, len(a) - HOP, HOP):
        out.append(10.0 * math.log10(sum(x * x for x in a[i:i + HOP]) / HOP + 1e-12))
    return out


def cut(a, many):
    """The `many` lines of a recording: it is cut at its longest pauses."""
    level = levels(a)
    floor = max(level) + QUIET_DB
    spoken = [i for i, x in enumerate(level) if x > floor]
    first, last = spoken[0], spoken[-1]
    pauses = [(b - a_, a_, b) for a_, b in zip(spoken, spoken[1:]) if b - a_ > 1]
    pauses.sort(reverse=True)
    chosen = sorted(pauses[: many - 1], key=lambda p: p[1])
    rest = pauses[many - 1][0] / 100.0 if len(pauses) >= many else 0.0
    edges = [first] + [x for _, a_, b in chosen for x in (a_, b)] + [last]
    spans = [(edges[i] / 100.0, (edges[i + 1] + 1) / 100.0) for i in range(0, len(edges), 2)]
    return spans, (min(p[0] for p in chosen) / 100.0 if chosen else 0.0), rest


def store(path, start, end, target):
    chain = "atrim=%.3f:%.3f,asetpts=PTS-STARTPTS,highpass=f=70" % (start, end)
    said = run(["ffmpeg", "-hide_banner", "-nostats", "-i", path, "-af", chain + ",ebur128", "-f", "null", "-"]).stderr.decode("utf-8", "replace")
    loud = float(re.findall(r"I:\s+(-?[0-9.]+) LUFS", said)[-1])
    length = end - start
    chain += ",volume=%.2fdB,alimiter=limit=%.4f:level=false,afade=in:d=0.02,afade=out:st=%.3f:d=0.08" % (
        LOUDNESS - loud, 10 ** (PEAK / 20.0), length - 0.08)
    os.makedirs(os.path.dirname(target), exist_ok=True)
    run(["ffmpeg", "-v", "error", "-y", "-i", path, "-ac", "1", "-ar", str(RATE), "-af", chain,
         "-map_metadata", "-1", "-fflags", "+bitexact", "-flags:a", "+bitexact", "-c:a", "libvorbis", "-q:a", "3", target])
    return length, LOUDNESS - loud


def main():
    listed = sys.argv[1] if len(sys.argv) > 1 else os.path.join(SOURCES, "voice.json")
    out = sys.argv[2] if len(sys.argv) > 2 else os.path.join(ROOT, "game", "assets", "voice")
    with open(listed, encoding="utf-8") as f:
        wanted = json.load(f)
    with open(os.path.join(ROOT, "game", "i18n", "strings.csv"), encoding="utf-8", newline="") as f:
        rows = list(csv.reader(f))
    texts = {language: {row[0]: row[i + 1].replace("\\n", " ") for row in rows[1:]} for i, language in enumerate(rows[0][1:])}
    lines = {}
    size = 0
    for take in wanted["takes"]:
        path = os.path.join(os.path.dirname(listed), take["file"])
        language, keys = take["language"], take["keys"]
        spans, shortest, rest = cut(decode(path), len(keys))
        print("%s: %d lines, shortest pause between them %.2f s, longest within one %.2f s" % (take["file"], len(keys), shortest, rest))
        if len(spans) != len(keys) or shortest < rest * 1.25:
            sys.exit("%s cannot be cut safely" % take["file"])
        for key, (start, end) in zip(keys, spans):
            target = os.path.join(out, language, key + ".ogg")
            seconds, gain = store(path, max(0.0, start - LEAD), end + TAIL, target)
            text = texts[language][key]
            lines.setdefault(language, {})[key] = {"text": text, "seconds": round(seconds, 2)}
            size += os.path.getsize(target)
            print("  %-14s %5.2f s  %+5.1f dB  %4.1f letters a second" % (key, seconds, gain, len(text) / seconds))
    with open(os.path.join(out, "lines.json"), "w", encoding="utf-8", newline="\n") as f:
        json.dump(lines, f, ensure_ascii=False, indent="\t", sort_keys=True)
        f.write("\n")
    print("%d lines, %.0f KB" % (sum(len(v) for v in lines.values()), size / 1e3))


if __name__ == "__main__":
    main()
