"""Makes the small pictures the browser version fetches.

On a PC the game carries its large textures ready for the graphics card
(game/assets/**/*.res, four to eight times as large as a picture needs to
be). For the browser this script makes ordinary pictures (AVIF) from the same
sources; the page packs them for the graphics card while the game starts (see
tools/web/pictures.js, which also explains the kinds). They go to
assets/pictures/, with a list of what is in them, and tools/web/build.mjs
puts them beside the web build.

    python tools/web/bake_pictures.py [NAME ...]

NAME is that of a texture, such as models/b_fort_color or ground/earth, or
the start of several: models/b_fort. Without one all are made, which takes
about two minutes. The sources are what the bake tools leave behind: run
tools/assets/bake_maps.py, tools/assets/bake_gear.py and the tools under
tools/ground first. Needs ffmpeg with libaom on the path.
"""

import json
import os
import pathlib
import re
import subprocess
import sys
import tempfile
from concurrent.futures import ThreadPoolExecutor

ROOT = pathlib.Path(__file__).resolve().parents[2]
TEXTURES = ROOT / "game" / "assets"
BAKED = ROOT / "build" / "bake"
GROUND = ROOT / "build" / "ground"
OUT = ROOT / "assets" / "pictures"
LIST = OUT / "pictures.json"

# How hard each kind is squeezed (0 best, 63 smallest).
STRENGTH = {"colour": 22, "slope": 24, "pair": 22, "parts": 30}
# Work on without slowing down whoever sits at the computer.
QUIETLY = {"creationflags": 0x00004000} if os.name == "nt" else {"preexec_fn": lambda: os.nice(5)}
EXACT = "flags=accurate_rnd+full_chroma_int+full_chroma_inp"
# How the numbers are meant: the full range of 8 bits, sRGB. Browsers then
# change nothing about them.
TAGS = ["-color_range", "pc", "-colorspace", "bt709", "-color_primaries", "bt709", "-color_trc", "iec61966-2-1"]


def ffmpeg(*args: str) -> str:
    run = subprocess.run(["ffmpeg", "-hide_banner", "-y", *args], capture_output=True, text=True, **QUIETLY)
    if run.returncode:
        raise RuntimeError(run.stderr[-1500:])
    return run.stderr


def sources() -> dict[str, tuple[str, pathlib.Path]]:
    """Every large texture of the game: its kind and the picture it is made of."""
    found = {}
    kinds = {"color": "colour", "normal": "slope", "orm": "parts"}
    for path in sorted((TEXTURES / "models").glob("*_*.res")):
        model, _, part = path.stem.rpartition("_")
        if part in kinds:
            found[f"models/{path.stem}"] = (kinds[part], BAKED / model / f"{part}.png")
    for path in sorted((TEXTURES / "ground").glob("*.res")):
        found[f"ground/{path.stem}"] = ("pair" if path.stem == "pieces_light" else "colour", GROUND / f"{path.stem}.png")
    found["figures/colour"] = ("colour", BAKED / "figures" / "color.png")
    return found


def about(path: pathlib.Path) -> tuple[int, int, bool]:
    text = subprocess.run(
        ["ffprobe", "-v", "error", "-show_entries", "stream=width,height,pix_fmt", "-of", "csv=p=0", str(path)],
        capture_output=True, text=True, check=True).stdout.strip().split(",")
    return int(text[0]), int(text[1]), "a" in text[2]


def fourth(path: pathlib.Path) -> tuple[int, int]:
    """The lowest and the highest value of the fourth channel."""
    run = subprocess.run(
        ["ffmpeg", "-v", "error", "-i", str(path), "-vf", "format=rgba,extractplanes=a,signalstats,metadata=print:file=-", "-f", "null", "-"],
        capture_output=True, text=True, check=True)
    low = int(re.search(r"YMIN=(\d+)", run.stdout).group(1))
    high = int(re.search(r"YMAX=(\d+)", run.stdout).group(1))
    return low, high


def make(name: str, kind: str, source: pathlib.Path) -> tuple[dict, str]:
    width, height, has_fourth = about(source)
    entry = {"kind": kind, "width": width, "height": height}
    grey = kind != "colour"
    if kind == "colour":
        low, high = fourth(source) if has_fourth else (255, 255)
        if low == high:
            entry["fill"] = low
            graph = "[0]format=gbrp"
        else:
            graph = "[0]format=rgba,split[a][b];[a]format=gbrp[c];[b]extractplanes=a,format=gray,format=gbrp[d];[c][d]vstack,format=gbrp"
    elif kind == "parts":
        graph = "[0]format=gbrp,extractplanes=r+g+b[r][g][b];[r][g][b]vstack=inputs=3,format=gray"
    else:
        graph = "[0]format=gbrp,extractplanes=r+g[r][g];[r][g]vstack,format=gray"
    target = OUT / f"{name}.avif"
    target.parent.mkdir(parents=True, exist_ok=True)
    with tempfile.TemporaryDirectory() as tmp:
        whole = str(pathlib.Path(tmp) / "whole.png")
        ffmpeg("-i", str(source), "-filter_complex", graph, "-frames:v", "1", whole)
        change = ("format=gray,setparams=range=pc:colorspace=bt709:color_primaries=bt709:color_trc=iec61966-2-1" if grey
                  else f"scale=out_color_matrix=bt709:out_range=pc:{EXACT},format=yuv444p")
        ffmpeg("-i", whole, "-vf", change, "-frames:v", "1", "-c:v", "libaom-av1", "-still-picture", "1",
               "-crf", str(STRENGTH[kind]), "-b:v", "0", "-cpu-used", "4", "-row-mt", "0", "-threads", "1", *TAGS, str(target))
        plain = "gray" if grey else "gbrp"
        text = ffmpeg("-i", whole, "-i", str(target), "-filter_complex",
                      f"[0]format={plain}[x];[1]scale=in_range=pc:out_range=pc:{EXACT},format={plain}[y];[x][y]psnr", "-f", "null", "-")
    close = float(re.search(r"average:([\d.inf]+)", text).group(1))
    return entry, f"{name}: {width} x {height}, {target.stat().st_size / 1000:.0f} KB, {close:.1f} dB"


def main() -> int:
    wanted = sys.argv[1:]
    todo = {n: w for n, w in sources().items() if not wanted or any(n.startswith(x) for x in wanted)}
    missing = [str(path.relative_to(ROOT)) for _, path in todo.values() if not path.exists()]
    if missing or not todo:
        print("missing: " + (", ".join(missing) or "no such texture"), file=sys.stderr)
        return 1
    known = json.loads(LIST.read_text(encoding="utf-8")) if LIST.exists() else {}
    # The largest first, so that no long one is left for the end.
    order = sorted(todo, key=lambda n: -todo[n][1].stat().st_size)
    with ThreadPoolExecutor(max(2, (os.cpu_count() or 4) * 3 // 4)) as pool:
        for name, (entry, line) in zip(order, pool.map(lambda n: make(n, *todo[n]), order)):
            known[name] = entry
            print(line, flush=True)
    current = sources()
    known = {name: known[name] for name in sorted(known) if name in current}
    for path in OUT.rglob("*.avif"):
        if path.relative_to(OUT).with_suffix("").as_posix() not in known:
            path.unlink()
            print(f"dropped {path.name}")
    LIST.write_text(json.dumps(known, indent="\t") + "\n", encoding="utf-8", newline="\n")
    total = sum((OUT / f"{name}.avif").stat().st_size for name in known)
    print(f"RESULT: OK, {len(known)} pictures, {total / 1e6:.1f} MB")
    return 0


if __name__ == "__main__":
    sys.exit(main())
