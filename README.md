<p align="center">
  <img src="site/pictures/logo.webp" width="440" alt="Scrap Riot, written in rusty sheet metal. A raccoon with a slingshot sits on top.">
</p>

<p align="center">
  <a href="https://scrap-riot.tsprock.dev"><b>Play it</b></a> ·
  <a href="https://t11z.github.io/scrap-riot/en/">Guide for players</a> ·
  <a href="https://t11z.github.io/scrap-riot/de/">Anleitung auf Deutsch</a> ·
  <a href="HOSTING.md">Host it yourself</a> ·
  <a href="CONTRIBUTING.md">Take part</a>
</p>

<p align="center">
  <a href="https://github.com/t11z/scrap-riot/actions/workflows/tests.yml"><img src="https://github.com/t11z/scrap-riot/actions/workflows/tests.yml/badge.svg?branch=main" alt="Rule tests"></a>
  <a href="https://github.com/t11z/scrap-riot/actions/workflows/image.yml"><img src="https://github.com/t11z/scrap-riot/actions/workflows/image.yml/badge.svg?branch=main" alt="Image"></a>
  <a href="LICENSE"><img src="https://img.shields.io/badge/licence-MIT-3aa655" alt="MIT licence"></a>
</p>

# Scrap Riot

Raccoons, crows, rats and opossums all want the same junkyard. They have talked
it over like grown-ups, and now washing machines are flying.

Scrap Riot is a real-time tactics game for the browser. Two to four gangs grab
sectors, keep their supply lines open and storm each other's headquarters. The
computer plays whoever is missing, and a match is over after 10 to 15 minutes.
It is made for children of ten to twelve, and for everybody else who has ever
wanted to hurl a washing machine at a crow.

![A brawl at the headquarters of the crows. Shopping trolleys, a buggy and a dozen animals fly through a cloud of dust and yellow stars.](site/pictures/everybody-out.webp)

Nobody gets hurt. Whoever loses a brawl leaves the yard in a high arc, sees a few
stars and sulks.

## What you are getting into

You start with three Rascals and a very old bus. Every sector you grab has a
building, and every building teaches your gang something new: ramming with
shopping trolleys, chucking cans, arming a toaster. You can go for two of five
doctrines at a time. Each of them beats two others and has trouble with the
remaining two, so keep an eye on what the neighbours are up to.

Being ahead does not get you more troops. Everybody builds at the same pace, and
a big yard has long supply lines. One flag lost in the wrong place, and half of
it hangs in the air.

<table>
  <tr valign="top">
    <td width="50%"><img src="site/pictures/en/opponents.webp" alt="The choice of the opponent: a mouse with a giant cookie, an opossum with a guitar in a dustbin, a crow with a crown and a plunger."><br>Three opponents with bad manners. The Crumb Thief nicks flags nobody is watching, the Bin Bandit comes in waves, and the Riot King finds every gap.</td>
    <td width="50%"><img src="site/pictures/en/four.webp" alt="A match of four gangs, with the display of the game."><br>Up to four gangs on one yard, everybody for themselves or two against two. Friends come in with a code of four letters.</td>
  </tr>
  <tr valign="top">
    <td><img src="site/pictures/en/granny.webp" alt="Granny Sprocket, an elderly raccoon with a traffic cone, explains how to pick troops."><br>Granny Sprocket shows beginners how it is done, in ten steps and with a traffic cone. Arguing is pointless.</td>
    <td><img src="site/pictures/en/win.webp" alt="You win! The beaten Crumb Thief says: Ouch! My cookie!"><br>This is what winning looks like. The only cookie in this game belongs to the Crumb Thief, and he is not sharing.</td>
  </tr>
</table>

There are no accounts, no ads, and nothing to buy. There is no chat either, so
nobody can be rude in words. The eight stickers do their best.

You need a computer with a mouse or a touchpad and a current browser. The first
visit loads about 120 MB. The game speaks English and German.

## Host it yourself

For your school, your club or your living room. One container holds everything
and keeps nothing:

```sh
curl -O https://raw.githubusercontent.com/t11z/scrap-riot/main/compose.yml
docker compose up -d
```

The game is then at `http://localhost:8080`. How to put it on the internet, and
what else can be set, is in [HOSTING.md](HOSTING.md).

## Take part

You do not have to write code to help. Tell us where a match got dull, which
gang always wins, or what your ten-year-old did not understand. Translations are
welcome, and so are people who can make a junkyard sound like one.
[CONTRIBUTING.md](CONTRIBUTING.md) says how.

## Under the bonnet

The game is made with [Godot 4](https://godotengine.org) and GDScript, for the
browser and for the server. The rules are a layer without graphics. Alone, your
browser runs them; together with others, only the server does, and nobody is told
more than their gang can see.

```sh
godot --headless --path game --import   # once
godot --path game                       # play
```

- [Architecture](docs/ARCHITECTURE.md): a map of the code, for people and for
  coding agents
- [Development](docs/DEVELOPMENT.md): running, testing, building, releasing
- [What was made with AI](AI-DECLARATION.md): rather a lot, and who had the last
  word

## Licence

Code, maps, texts, models and pictures are under the [MIT licence](LICENSE).
There are two exceptions. The movements inside the figures come from Meshy and
may only be passed on as part of the figures, and the typeface Fredoka is under
the SIL Open Font License. [assets/README.md](assets/README.md) has the details.

There is no sound yet. New ones are being made, and until they are in, the yard
is as quiet as if somebody had broken something.
