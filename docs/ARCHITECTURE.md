# Architecture

This page is a map of the code, for people and coding agents who have to find
the right file without reading all of them. It tells you which script to open.
Every script starts with a comment that says the rest. Commands are in
[DEVELOPMENT.md](DEVELOPMENT.md).

## The big picture

Godot 4.7 and GDScript do everything: the rules, the browser version and the
server. The same sources are exported twice, as a web page and as a headless
server, and one Docker image holds both.

The rules are a layer of their own without graphics. They take orders, advance
in steps of a tenth of a second, and leave a new state and a list of events
behind. Whatever shows a match reads these and never writes to them.

```text
alone     mouse ─► MatchScene ── orders ──► SimWorld ◄── orders ── GangAi
                       ▲                        │
                       └──── state, events ─────┘
          (all of it in the browser)

together  mouse ─► MatchScene ── orders ──► NetWorld ══ WebSocket ══► ServerRoom ─► SimWorld ◄── GangAi
                       ▲                      │  ▲                                     │
                       └─── state, events ────┘  ╚══════════ one frame a step ═════════╝
          (browser)                                                           (server)
```

`NetWorld` extends `SimWorld`. The display therefore does not know, and must not
ask, whether a match runs here or on the server.

## Where things are

| Path | What it is | Start with |
| --- | --- | --- |
| `game/sim` | The rules | `sim_world.gd`, `sim_defs.gd` |
| `game/ai` | The computer's gangs | `gang_ai.gd` |
| `game/client` | Picture, sound, mouse and keys | `main.gd`, `match_scene.gd` |
| `game/client/ui` | Title, menus, and all that lies on top of the yard | `hud.gd`, `ui_kit.gd` |
| `game/client/together` | The door, the room, stickers | `together.gd` |
| `game/client/shaders` | What the yard and its figures are drawn with | `yard_light.gdshaderinc` |
| `game/net` | What browser and server say to each other | `net_codec.gd`, `net_protocol.gd` |
| `game/server` | Rooms and the matches in them | `server_hall.gd`, `server_room.gd` |
| `game/mapgen` → `game/maps` | Descriptions of the yards, and what is made of them | `map_builder.gd` |
| `game/i18n` | Every text of the game, in every language | `strings.csv` |
| `game/tests` | Tests of the rules, without graphics | `run_tests.gd` |
| `game/tools` | Scripts that run in Godot: whole series of matches, baking, test players | |
| `game/assets` | What the game loads: baked models and figures, ground, interface | |
| `assets` | The pictures of the browser version, and where all art comes from | `README.md` |
| `tools/web` | The build for the browser, the page around the game, browser tests | `build.mjs`, `shell.html` |
| `tools/assets`, `ground`, `light`, `audio` | From raw material to `game/assets`, with Blender, Python and ffmpeg | |
| `Dockerfile`, `docker`, `compose*.yml` | The image for those who host the game | [HOSTING.md](../HOSTING.md) |
| `site` | The guide for players, a static website | `build.mjs` |

## The rules (`game/sim`)

`SimWorld` is one match. `setup(map, nav, seed, teams)` begins it, `command()` or
a `cmd_…` function takes an order, and `step()` advances it by `SimDefs.TICK`.
A step does this, in this order: orders, doctrine slots, abilities, supply and
levels, production, sight, movement and shooting, shots that land, removal of
whoever flew off, flags, sieges, clock.

These four things have to stay true:

- Orders are the only way in. The public state (`gangs`, `sectors`, `bodies`,
  `phase` and so on) and `events` are the only way out. `events` holds what
  happened in the last step alone.
- Chance comes from `rng`, which has a seed. The same seed with the same orders
  gives the same match, and `state_hash()` proves it. No `randf()`, no clock and
  no frame time in here.
- Nothing in here knows nodes, the screen or the server. The browser, the server
  and the tests all run this same code.
- The yard is flat. Places are `(x, z)`; heights are for the picture.

All numbers are in `sim_defs.gd`, one `SimUnitDef` for each kind of troop.
`SimGang`, `SimSector` and `SimBody` hold the state. `SimSight` (who sees what),
`SimSites` (where a building may stand) and `SimAbilities` work on the world they
are given. `RiotSize` says what the little riot leaves out, `Lineup` who plays
against whom.

The keys of doctrines and troops in the code are German. This is what they are
called on screen:

| Key | Doctrine | Building | Level 1 | Level 2 | Level 3 |
| --- | --- | --- | --- | --- | --- |
| `masse` | Swarm | Scrap press | Tin Carts, `blechkarren` | Can Chuckers, `dosenwerfer` | Supply Wave |
| `mobil` | Speed | Tuning garage | Buggy, `buggy` | Skateboard Pack, `rollbrett` | Turbo |
| `technik` | Gadgets | Tinker shed | Magnet Crane, `magnetkran` | Jammer Van, `stoersender` | Short Circuit |
| `sicht` | Lookout | Satellite dish | Washer Catapult, `katapult` | Scout Drone, `drohne` | Target Mark |
| `festung` | Fort | Tyre fort | Toaster Tower, `toasterturm` | Tyre Wall, `reifenwall` | Patch-Up |

Every doctrine beats the next two in this list, counted in a circle. That follows
from what the troops can do; there is no table of bonuses. Rascals (`rabauken`)
come from the headquarters and belong to no doctrine.

## A match on screen (`game/client`)

`Main` reads the options, shows the title and starts a `MatchScene`. That one
owns the world, calls `step()` at the right moments and passes on what the person
wants (`order_move` and the other `order_…` functions). After each step
`_show_events()` turns the events into pictures and sound.

The views read the state in every frame and draw between two steps: `UnitLayer`
the troops, `BuildingView` buildings and flags, `FogView` the dust over what
nobody sees, `FxLayer` whatever bursts and drifts. All figures of a kind are one
`MultiMesh` (`FigureCrowd`) and are animated in the shader. That is how 48 troops
stay cheap; a node for each figure would be far too slow in a browser.

`Hud` and the scripts in `ui/` lie on top. Whatever is drawn by hand goes through
`UiKit`, so that it stays one sheet of stickers. Words come from the language
file, by key.

## Playing together (`game/net`, `game/server`)

The server alone runs the rules. After each step `ServerRoom` sends every browser
a frame with what its gang may know, and nothing more: a browser cannot show what
it was never told. `NetFeed` evens out how the frames arrive, `NetWorld` takes one
in per `step()`.

- `NetCodec` has a table for everything that travels in a match: state, events
  and orders, one line for each field. A new one in the rules needs its line
  there, or `net_tests.gd` fails.
- `NetProtocol` lists the messages about rooms, which are JSON.
- A page tells the server its `NetCodec.fingerprint()`. One from another build is
  asked to load itself again, so there is no old format to support.
- The computer takes every free seat, and that of a person who is gone for more
  than five seconds. Names are two numbers, looked up in a list of words.

## The computer's gangs (`game/ai`)

Each opponent is a class on top of `GangAi` with a `_think(world, gang)` of its
own. None of them cheats: they give the same orders as a person, know what a
person could see, and click no faster than quick hands. `experience.gd` tells
them who does well against whom. It is written by `game/tools/experience.gd`, so
run that after you change the troops.

## The browser version (`tools/web`)

The web export is single-threaded and uses the Compatibility renderer.
`build.mjs` exports it and lays it out anew, because a browser should fetch
little and keep what it has:

- Every file but the page has a hash of its contents in its name and may be kept
  for ever.
- The large textures are left out of the export. The page fetches them as AVIF
  (`assets/pictures`) and packs them for the graphics card (`pictures.js`).
- Music and voice are played by the page (`music.js`), not by the engine.
- `game/web/shell.html` is made from `tools/web/shell.html` by `make_shell.py`.
  Edit the latter.

## I want to change …

| … | Look at | And then |
| --- | --- | --- |
| a number of the rules | `sim_defs.gd` | run the tests, `tell_rules.gd` (the guide shows it), and `experience.gd` if it is about troops |
| what a match does | `sim_world.gd` | new state, event or order: a line in `NetCodec`, and `_show_events()` so that it is seen and heard |
| a text | `game/i18n`, for the guide `site/guide.csv` | every language, in the same commit |
| the languages | a new column in both, `GameSettings.LANGUAGES`, `project.godot` | texts in `shell.html` and `docker/imprint.html`; pictures in `site/pictures` are optional |
| a button or a screen | `StickerButton`, `UiOverlay`, `UiKit` | try it at 1024x640 and 1920x1080 |
| an opponent | its class in `game/ai` | a series of matches with `game/tools/series.gd` |
| a yard | its description in `game/mapgen` | the steps in [DEVELOPMENT.md](DEVELOPMENT.md#yards) |
| a texture | `game/assets` | `bake_pictures.py`, or the browser build stops |
| a new kind of surface | `game/client/shaders` | `game/client/warmup.gd`, or the match stalls when it first shows up |
| the look of the guide or of `/imprint` | `site/look/page.css` | they share it; `guide.css` is for the guide alone |
| what the server or the browser remembers | | `docker/imprint.html` and the page for grown-ups in the guide: both promise what is kept |

## Traps

- Godot has to take in new scripts and files once
  (`godot --headless --path game --import`). Until then a new `class_name` is
  unknown. Commit the `.uid` file it puts beside a new script.
- Godot ends with exit code 0 even if a script broke while it ran. Look for
  `RESULT: OK` from the tests and for `SCRIPT ERROR` everywhere else.
- A picture on the screen and a step of the rules are two things. Between two
  pictures there may be no step, or several.
- An empty folder `game/assets/audio` is normal, see
  [assets/README.md](../assets/README.md). A missing sound is no error.
- On Windows, no test may start Edge or Chrome, see [AGENTS.md](../AGENTS.md).
