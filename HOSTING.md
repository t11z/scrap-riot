# Hosting Scrap Riot

One container hands out the browser version and runs the matches people play
together. It keeps nothing: no accounts, no names, no matches, no addresses.

## Start

You need Docker with Compose, and Git, on a computer with an x86-64 or a 64-bit
ARM processor.

    git clone https://github.com/t11z/scrap-riot.git
    cd scrap-riot
    docker compose up -d

The first time, this builds the image; that takes a few minutes and fetches
some 150 MB of Godot. Then the game is at `http://localhost:8080`, and for
everybody in the same network at `http://ADDRESS-OF-THIS-COMPUTER:8080`. If the
others get no answer, the firewall of that computer has to let port 8080
through.

A game built from this source has no sound, see [assets/README.md](assets/README.md).

"Spielen" / "Play" is against the computer and runs in the browser alone.
"Zusammen spielen" / "Play together" opens a room with a code of four letters;
others come in with the code or the link, up to four people in all. The link starts with the address you
have open yourself, so open the game under the one your friends can reach, not
under `localhost`. The computer takes every free seat, and that of anybody whose
line breaks, until they are back.

Update: `git pull`, then `docker compose up -d --build`. Matches that are
running end with that. Pages that are still open notice and offer to load
themselves again.

## Settings

In a file `.env` beside `compose.yml`, or before the command:

| Name | Usually | |
| --- | --- | --- |
| `PORT` | `8080` | where the game is to be found |
| `ROOMS` | `40` | how many rooms there may be at a time |
| `PEOPLE` | `200` | how many people may be connected; one address gets half of that at most |

## On the internet

**With a name of its own.** The name has to lead to this computer, and its ports
80 and 443 have to be reachable. The web server in the image gets itself a
certificate and renews it:

    SITE=game.example.org docker compose -f compose.yml -f compose.https.yml up -d

**Behind a web server you already have.** Use `compose.yml` alone and pass
everything on to port 8080, WebSockets included. For nginx:

    location / {
        proxy_pass http://127.0.0.1:8080;
        proxy_http_version 1.1;
        proxy_set_header Host $host;
        proxy_set_header Upgrade $http_upgrade;
        proxy_set_header Connection "upgrade";
        proxy_set_header X-Forwarded-For $proxy_add_x_forwarded_for;
        proxy_read_timeout 1h;
    }

For a Caddy that runs in Docker itself, put both on one network, leave out
`ports`, and this is all it takes:

    game.example.org {
        reverse_proxy scrap-riot:8080
    }

The game also works without https, as it has to at home. Browsers then may not
keep the unpacked textures, so every start takes a few seconds longer.

## What it needs

One match takes the server about 0.6 ms of every tenth of a second, and one of
four gangs 1.3 ms (measured with hard-playing gangs on a Ryzen 7 9800X3D;
`game/tests/server_load.gd` measures it anew). The server uses one core for all of them and about 90 MB of
memory, and sends 8 KB a second to everybody who plays, 30 on a crowded yard. A
first visit loads 123 MB, later ones only what has changed.

## Without Docker

To try it out on one computer, with Godot 4.7 and its export templates and
Node 22 or newer:

    node tools/web/build.mjs
    node tools/web/serve.mjs --together

Then open `http://127.0.0.1:8060/` in two browsers.

## What is inside

- [Dockerfile](Dockerfile): exports the browser version and the server from the
  same sources, so the two always understand each other. A page from another
  build is asked to load itself again.
- [docker/start.sh](docker/start.sh) starts Caddy and the game's server; if one
  of them ends, the container does.
- [docker/Caddyfile](docker/Caddyfile): files with a checksum in their name may
  be kept by browsers for ever; `/ws` leads to the game's server.
- [game/server](game/server): rooms, seats and the matches. The server alone
  decides; browsers send orders and show what they are told.
- [.github/workflows/image.yml](.github/workflows/image.yml) builds the image,
  starts it with the command above and plays a match against it.
