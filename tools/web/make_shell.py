"""Writes the page the browser version runs in.

Takes tools/web/shell.html, puts the logo into it (so the loading display is
there with the first bytes, before anything else is fetched) and writes
game/web/shell.html, which the web export uses. Run it again when the logo
or the page changes:

    python tools/web/make_shell.py

Needs ffmpeg on the path.
"""

import base64
import pathlib
import subprocess
import sys
import tempfile

ROOT = pathlib.Path(__file__).resolve().parents[2]
SOURCE = ROOT / "tools" / "web" / "shell.html"
LOGO = ROOT / "game" / "assets" / "ui" / "logo.png"
TARGET = ROOT / "game" / "web" / "shell.html"
# Width in the page at its largest, and how hard the picture is squeezed.
WIDTH = 620
QUALITY = 78


def main() -> int:
    with tempfile.TemporaryDirectory() as tmp:
        small = pathlib.Path(tmp) / "logo.webp"
        subprocess.run(
            [
                "ffmpeg", "-hide_banner", "-loglevel", "error", "-y",
                "-i", str(LOGO),
                "-vf", f"scale={WIDTH}:-2:flags=lanczos",
                "-c:v", "libwebp", "-quality", str(QUALITY), "-compression_level", "6",
                str(small),
            ],
            check=True,
        )
        logo = base64.b64encode(small.read_bytes()).decode("ascii")
    page = SOURCE.read_text(encoding="utf-8")
    if page.count("@LOGO@") != 1:
        print("shell.html must name @LOGO@ exactly once", file=sys.stderr)
        return 1
    # The note for people who edit the page does not need to travel.
    start = page.index("<!--")
    end = page.index("-->", start) + len("-->\n")
    page = page[:start] + page[end:]
    TARGET.parent.mkdir(parents=True, exist_ok=True)
    TARGET.write_text(page.replace("@LOGO@", logo), encoding="utf-8", newline="\n")
    print(f"{TARGET.relative_to(ROOT)}: {TARGET.stat().st_size // 1024} KB, logo {len(logo) * 3 // 4 // 1024} KB")
    return 0


if __name__ == "__main__":
    sys.exit(main())
