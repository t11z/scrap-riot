# Hosting Scrap Riot

One container hands out the browser version and runs the matches people play
together. It keeps nothing: no accounts, no names, no matches, no addresses.

## Start

You need Docker with Compose, on a computer with an x86-64 or a 64-bit ARM
processor. Fetch [compose.yml](compose.yml), the only file it takes, and start it:

    curl -O https://raw.githubusercontent.com/t11z/scrap-riot/main/compose.yml
    docker compose up -d

Then the game is at `http://localhost:8080`, and for everybody in the same
network at `http://ADDRESS-OF-THIS-COMPUTER:8080`. If the others get no answer,
the firewall of that computer has to let port 8080 through.

Without Compose, this does the same:

    docker run -d --restart unless-stopped -p 8080:8080 ghcr.io/t11z/scrap-riot

"Play" is against the computer and runs in the browser alone. "Play together"
opens a room with a code of four letters; others come in with the code or the
link, up to four people in all. The link starts with the address you have open
yourself, so open the game under the one your friends can reach, not under
`localhost`. The computer takes every free seat, and that of anybody whose line
breaks, until they are back.

## Update

    docker compose pull && docker compose up -d

Matches that are running end with that. Pages that are still open notice and
offer to load themselves again.

You get the latest [release](https://github.com/t11z/scrap-riot/releases). To stay
on one, set `VERSION` to its number, such as `0.1.0`, or `0.1` for all that only
mend something in it. `edge` is what will be in the next one: newer, and less
tried out.

## Settings

In a file `.env` beside `compose.yml`, or before the command:

| Name | Usually | |
| --- | --- | --- |
| `PORT` | `8080` | where the game is to be found |
| `ROOMS` | `40` | how many rooms there may be at a time |
| `PEOPLE` | `200` | how many people may be connected; one address gets half of that at most |
| `VERSION` | `latest` | which release |

## Who runs this server

Some countries want to know who is behind a website, Germany for one, as soon as
it is not only for family and friends. The game can show such a page. It appears
at `/imprint` once `IMPRINT_NAME`, `IMPRINT_ADDRESS` and `IMPRINT_EMAIL` are set,
in English or German, with a link on the title and on the loading display. Until
then there is neither.

| Name | |
| --- | --- |
| `IMPRINT_NAME` | who runs this server |
| `IMPRINT_ADDRESS` | postal address, lines separated by a vertical bar |
| `IMPRINT_EMAIL` | e-mail address |
| `IMPRINT_CONTACT` | a second way to reach you: a phone number, or the address of a contact form |
| `IMPRINT_MORE_EN`, `IMPRINT_MORE_DE` | anything else that has to be there, in English and German |
| `IMPRINT_PRIVACY_EN`, `IMPRINT_PRIVACY_DE` | what to add to the privacy notice, in English and German |

In the last four a vertical bar separates paragraphs. In `.env` it looks like
this, and the single quotes keep Compose from looking for variables in the text:

    IMPRINT_NAME='Rosie Raccoon'
    IMPRINT_ADDRESS='Junkyard Lane 7|12345 Scrapton|Germany'
    IMPRINT_EMAIL='rosie@example.org'

The privacy notice on that page says what the game and this container keep. It
cannot know about your surroundings. If a web server in front writes down
addresses, or your provider does, say so in `IMPRINT_PRIVACY_…`. Nobody here is a
lawyer, so please check whether the page is enough for you.

A page of your own beside the game, such as a contact form, can look just like
it. The style sheet is at `/look/page.css`, and its first lines show how to build
such a page.

## On the internet

**With a name of its own.** The name has to lead to this computer, and its ports
80 and 443 have to be reachable. With [compose.https.yml](compose.https.yml)
beside the first file, the web server in the image gets itself a certificate and
renews it:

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
`game/tests/server_load.gd` measures it anew). The server uses one core for all
of them and about 90 MB of memory, and sends 8 KB a second to everybody who
plays, 30 on a crowded yard. A first visit loads about 118 MB, later ones only
what has changed. The image takes 0.5 GB on the disk.

## Build it yourself

For those who change the game. You need Git as well:

    git clone https://github.com/t11z/scrap-riot.git
    cd scrap-riot
    docker compose up -d --build

This takes a few minutes and fetches some 150 MB of Godot the first time.

To try it out on one computer without Docker, with Godot 4.7, its export
templates and Node 22 or newer:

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
  be kept by browsers for ever; `/ws` leads to the game's server, `/imprint` to
  [docker/imprint.html](docker/imprint.html), and `/look` to what that page
  shares with the guide for players ([site/look/page.css](site/look/page.css)).
- [game/server](game/server): rooms, seats and the matches. The server alone
  decides; browsers send orders and show what they are told.
- [.github/workflows/image.yml](.github/workflows/image.yml) builds the image,
  starts it with the command above and plays a match against it.
