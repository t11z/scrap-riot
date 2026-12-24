# Security

Children play this game, so please tell us about holes before you tell everybody
else: [report it privately](https://github.com/t11z/scrap-riot/security/advisories/new).
Only the people who maintain the game can read that. Please do not open an issue
for it.

This is a private project, made in spare time. You will get an answer, but give it
a few days. You will be named in the notes of the release that mends it, unless
you would rather not.

## What counts

- Anything that lets somebody find out who or where a player is
- A way into a room without its code
- Messages that make the server fall over or eat up its memory or time
- Whatever makes a page of the game run code from somebody else
- A gang that can do or see more than the rules allow

Cheating against the computer in your own browser is your own business.

## Which versions

The [latest release](https://github.com/t11z/scrap-riot/releases/latest) and what is
on `main`. Older ones get no repairs, but an update is a single line, see
[HOSTING.md](HOSTING.md#update).

## If you host the game

The container needs no rights beyond those in [compose.yml](compose.yml): it runs
without root, cannot write to its own files and keeps no data. Please leave it
that way, and use https when the game is on the internet.
