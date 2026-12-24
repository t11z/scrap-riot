# Development

How to run, test, build and change the game. Where things are is in
[ARCHITECTURE.md](ARCHITECTURE.md), how a change gets in is in
[CONTRIBUTING.md](../CONTRIBUTING.md). All commands are meant for the top folder
of the repository.

## What you need

| For | You need |
| --- | --- |
| Playing, changing rules, running the tests | [Godot 4.7](https://godotengine.org/download) |
| The browser version | Its export templates (in Godot: Editor, Manage Export Templates) and Node 22 or newer |
| Tests in a browser | `npx playwright install chromium --only-shell`, which brings `chrome-headless-shell` |
| The image for a server | Docker with Compose |
| Making art | Blender, Python 3, ffmpeg |

`godot` stands for wherever yours is. On Windows take the program that ends in
`_console.exe`, or you will see no output. The scripts for Node find it on the
path or in the variable `GODOT`.

After the first clone, let Godot take in the files:

```sh
godot --headless --path game --import
```

If it complains about scripts that need each other, run it a second time.

## Play

```sh
godot --path game
```

Options come after `--`, or in the address of the page: `?auto&size=small` in the
browser is `-- --auto --size=small` here. The top of
[main.gd](../game/client/main.gd) lists them all. Some that save time:

| Option | What it does |
| --- | --- |
| `--auto` | skips the title and starts a match |
| `--tutorial` | starts the tutorial |
| `--size=small`, `--lineup=four`, `--level=hard` | the little riot, four gangs, the hard opponent |
| `--seed=7` | the same match again |
| `--speed=4` | runs the clock faster |
| `--ai-both` | the computer plays both sides |
| `--shot=FILE --shot-at=30` | saves a picture after 30 seconds and quits |
| `--closeup=N`, `--parade`, `--view=A,B` | for looking at models |
| `--fps`, `--bench`, `--speedtest` | for measuring |

## Test

```sh
godot --headless --path game --quit-after 3 --script res://tests/run_tests.gd
```

The last line has to be `RESULT: OK`. With `-- --only=doctrine,net` only the files
with these names run, with `-- --bench` it also prints what a step of the rules
costs. These are the tests that run on GitHub for every push.

Two scripts play the real display with a mouse and find what the rules cannot
know:

```sh
# Clicks, drags and types at random through every screen. What breaks prints SCRIPT ERROR.
godot --headless --path game --audio-driver Dummy --fixed-fps 30 --script res://tools/monkey.gd -- --cat=1 --seconds=300 --effects=0 --music=0

# Plays the tutorial and does only what the arrow shows, so nobody can get stuck.
godot --path game --fixed-fps 60 --script res://tools/pupil.gd -- --tutorial
```

In the browser, `drive.mjs` opens one page, clicks where you tell it, and brings
back pictures and the lines the game printed. `together.mjs` lets several pages
play one match while lines break and pages are loaded again:

```sh
node tools/web/drive.mjs --url "http://127.0.0.1:8060/index.html?auto" --timeout 40 --shot build/match.png
node tools/web/together.mjs
```

Both use `chrome-headless-shell` and nothing else. On Windows that is important,
[AGENTS.md](../AGENTS.md) says why.

## The browser version

```sh
node tools/web/build.mjs              # makes export/web
node tools/web/serve.mjs --together   # http://127.0.0.1:8060/, with a server for rooms
```

- `build.mjs --debug` makes one that names the line when a script goes wrong. The
  usual one keeps silent about it.
- `serve.mjs --mbit 16` shows what the first visit feels like on a slow line.
- `node tools/web/pack.mjs` packs everything into one page that starts with a
  double click, without a server.
- After a change of a texture, run `python tools/web/bake_pictures.py`. After a
  change of `tools/web/shell.html`, run `python tools/web/make_shell.py`. The
  build stops if you forget one of them.

Any web server can hand out `export/web`. It has to send `index.html` with
`Cache-Control: no-cache`, and may let browsers keep all other files for ever,
because their names change with their contents.

### How fast it has to be

48 troops have to run smoothly on integrated graphics. If the pictures come too
slowly, the game goes back a level by itself ([quality.gd](../game/client/quality.gd),
[auto_scale.gd](../game/client/auto_scale.gd)). Measured in the browser at
1920x1080, with 54 troops brawling in the dust, on the small graphics inside a
Ryzen 7 9800X3D:

| Level | Yard is drawn in | Shadows of the figures | Graphics memory | Pictures a second |
| --- | --- | --- | --- | --- |
| high | full size | yes | 360 MB | 43 |
| medium | 80 % | yes | 325 MB | 55 |
| low | 65 %, textures of half the size | a dark spot | 170 MB | 67 |

Open the page with `?speedtest` to measure yours. It takes a bit more than a
minute.

## Change the rules

1. Change the numbers in [sim_defs.gd](../game/sim/sim_defs.gd), or what a step
   does in [sim_world.gd](../game/sim/sim_world.gd).
2. Run the tests. They know the rules one by one, and also that every doctrine
   still beats two others.
3. Tell the guide for players: `res://tools/tell_rules.gd` writes the numbers
   into `site/rules.json`. A test reminds you.
4. If a troop has changed, let the computer's gangs learn who beats whom:
   `res://tools/experience.gd`.
5. Look at whole matches, which say more than single fights.

```sh
# 48 matches of a hard against a medium opponent, without graphics
godot --headless --path game --quit-after 3 --script res://tools/series.gd -- --level0=hard --level1=medium --from=1 --to=48 --quiet

# Is every seat of the yard for four worth the same?
godot --headless --path game --quit-after 3 --script res://tools/free_for_all.gd -- --level=medium --from=1 --to=36
```

`wheel.gd`, `duels.gd` and `skirmishes.gd` beside them measure doctrines against
each other and one kind of troop against another. Their first lines explain the
options.

Some numbers have a reason you cannot see. Why a headquarters has two lives, for
instance: with one, the first raid that works often decides the match, and with
three the clock runs out. Each column stands for 96 matches between computers:

| | One life | Two | Three |
| --- | --- | --- | --- |
| Middle length, two hard opponents | 4:55 | 10:33 | 15:00 |
| Middle length, two medium ones | 7:15 | 15:00 | 15:00 |
| The clock decides, two hard ones | 1 % | 15 % | 53 % |
| The clock decides, two medium ones | 36 % | 69 % | 97 % |
| The gang that was behind by a life still wins, two hard ones | | 25 % | 24 % |

## Texts and languages

The game reads `game/i18n/strings.csv` and `together.csv`, the guide
`site/guide.csv`: one line for a text, one column for a language. Run `--import`
afterwards, and look at the screens in that language: the tests notice some
missing texts, but hardly any that are too long for their button.

For a new language, add a column to all three files, the language to
`GameSettings.LANGUAGES` ([game_settings.gd](../game/client/ui/game_settings.gd)),
its files to `project.godot`, and the words of the loading display to
`tools/web/shell.html`. The guide then builds itself in that language, too. The
page about who runs a server has its texts in `docker/imprint.html`.

## The guide for players

```sh
node site/build.mjs                              # makes build/site
node tools/web/serve.mjs build/site --port 8095  # to look at it
```

It takes the names of troops, buildings and opponents from the game's language
files and the numbers from `site/rules.json`, so it cannot promise what the game
does not keep. The build stops if a text is missing in one language or a link
leads nowhere.

`site/look/page.css` holds the colours, the stickers and everything else that the
guide shares with `/imprint` on the game's server. `guide.css` beside it is for
the guide alone.

## Yards

`duel_yard` is for two gangs, `tri_yard` for three and `quad_yard` for four. Each
is a description in `game/mapgen`. Light, litter and the picture for the minimap
come after it, in this order:

```sh
godot --headless --path game --script res://mapgen/build_maps.gd -- quad_yard
godot --headless --path game --quit-after 3 --script res://tools/dump_yard.gd -- quad_yard
blender -b --python-exit-code 1 -P tools/light/bake_light.py -- quad_yard
godot --headless --path game --quit-after 3 --script res://tools/pack_light.gd -- quad_yard
godot --headless --path game --quit-after 3 --script res://tools/lay_litter.gd -- quad_yard
node tools/web/build.mjs
node tools/web/serve.mjs
sh tools/ground/small_map.sh quad_yard http://127.0.0.1:8060/index.html 260 232
```

The last two numbers are the size of the yard with four metres around it: 252 and
264 for `tri_yard`. A test checks that a yard is fair, connected and walkable.

## Art and sound

What the game loads is in `game/assets`, ready to use. The scripts that made it
from the raw material are in `tools/assets`, `tools/ground`, `tools/light`,
`tools/audio` and `game/tools`, and each says at its top how it is run. The raw
material itself is not in the repository, [assets/README.md](../assets/README.md)
says why.

## Films

```sh
node tools/film.mjs build/match.mp4 330 -- --auto --bot --level=medium --seed=276 --follow
```

films a whole match at 1920x1080 and 60 pictures a second, however fast the
computer is. It needs a graphics card and ffmpeg.

## Releases

[Release Please](https://github.com/googleapis/release-please) reads the titles
of merged pull requests and keeps one more pull request open: the next version
with its changelog. Merging that one makes the release. Its checks wait for
somebody to approve them, because a program opened it. They have run on `main`
before, so you need not. Release Please also writes the version into
`game/project.godot`, so leave that line and `CHANGELOG.md` to it.

- `feat:` raises the middle number, `fix:` the last one. A `!` as in `feat!:` says
  that something no longer works as before.
- The guide is published with every change on `main`.
- The image `ghcr.io/t11z/scrap-riot` gets the numbers of the release (`0.1.0`,
  `0.1`, `latest`). For now a second, private repository builds it from this one
  and looks for a new release every four hours; `edge` is a state in between.
  [image.yml](../.github/workflows/image.yml) builds the same image here, starts
  it and plays a match against it, but does not publish it.
