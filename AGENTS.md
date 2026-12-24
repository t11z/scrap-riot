# For whoever writes code here, person or agent

Scrap Riot is a real-time tactics game for the browser that anybody can host:
two to four gangs fight over a junkyard, the computer takes the empty seats, and
a match lasts 10 to 15 minutes. Players are 10 to 12 years old.

- [docs/ARCHITECTURE.md](docs/ARCHITECTURE.md) shows where everything is. Read it
  first. It is short.
- [docs/DEVELOPMENT.md](docs/DEVELOPMENT.md) has the commands.
- [CONTRIBUTING.md](CONTRIBUTING.md) says how a change gets in.

## The commands you will need

```sh
godot --headless --path game --import          # once, and after adding scripts
godot --path game                              # play
godot --headless --path game --quit-after 3 --script res://tests/run_tests.gd
node tools/web/build.mjs                       # the browser version
node tools/web/serve.mjs --together            # at http://127.0.0.1:8060/
```

On Windows, Godot's `_console.exe` is the one that prints. The tests are fine
when the last line says `RESULT: OK`.

## What makes it this game

Changes to these need an issue and a yes first.

- The most important rule of the design: **a lead does not grow by itself.**
- Cute, but cheeky and rowdy. Slapstick without death: units fly out of the
  picture with little stars.
- No free chat, only stickers and pings. No accounts, no personal data.
- A setting, characters and rules of its own. No copy of another game.

## When something is done

Green tests are not enough. It is done when it feels like a game to play:

- Something visible happens in every minute.
- Every building shows what it is there for.
- Every hit, every capture and every loss is seen and heard.
- A child understands without reading what belongs to whom and who is winning.
- Placeholders, grey boxes and silent actions count as unfinished.

It has to run smoothly on a school laptop with integrated graphics, with 48
troops in the browser.

## Technical rules

- Godot 4 and GDScript everywhere. The web export is single-threaded and uses
  the Compatibility renderer.
- The simulation (`game/sim`) knows no graphics, runs at a fixed rate and takes
  chance only from a seed. Alone, the browser computes the match; together, only
  the server decides.
- Code, comments, commits, issues and documents are in English. Every text of
  the game is in `game/i18n`, in every language from the start.
- Every script starts with a comment that says what it is for. Comments tell the
  reason, in plain sentences.
- The scripts in `tools` have no dependencies besides the programs they name.
- No Git LFS: a free account's allowance would be used up after some thirty
  downloads. So think twice before you commit a large file anew.
- There is no sound in this repository yet, see
  [assets/README.md](assets/README.md). Never commit any whose licence you do not
  know.

## Never start Edge or Chrome for a test on Windows

Not even without a window, and not from a helper script either. With every
fresh profile `msedge.exe` and `chrome.exe` try whether the password of the
Windows account is empty. Windows counts that as a failed logon, and after a few
of them it locks the account: nobody gets in any more.

- Tests start `chrome-headless-shell`, and only through
  [tools/web/browser.mjs](tools/web/browser.mjs), which refuses everything else
  on Windows. New scripts use it instead of starting a browser themselves.
- There is `tools/web/drive.mjs` for one page, also for a single picture, and
  `tools/web/together.mjs` for several players.
- The security settings of Windows stay as they are.
- If `chrome-headless-shell` cannot do something, stop and ask. Do not fall back
  on Edge or Chrome.
