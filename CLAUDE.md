# Scrap Riot

A real-time tactics game for the browser that anybody can host: 2 to 4 gangs,
the computer fills up, 10 to 15 minutes a match. Players are 10 to 12 years old.

What the game should be is Thomas' decision, how it is built is yours. Put
changes of the design to him before you make them. Talk to him in German; code,
comments, commits, issues and documents are in English. All texts of the game
are in `game/i18n`, in German and English from the start.

## What makes it this game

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
- No Git LFS: a free account's allowance would be used up after some thirty
  downloads. So think twice before you commit a large file anew.
- Sounds are not in this repository, see [assets/README.md](assets/README.md).
  Never commit them, and never push a branch from the time before 24 December
  2026: its history holds them.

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

## Art and sound

At most three attempts for each picture, model or sound. What came from where is
noted beside the raw material, see [assets/README.md](assets/README.md). When the
budget gets tight, polish goes first, never the playable core.
