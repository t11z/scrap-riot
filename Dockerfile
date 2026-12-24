# syntax=docker/dockerfile:1
#
# Scrap Riot in one image: a web server that hands out the browser version, and
# beside it the game's own server, which runs the matches people play together.
#
#   docker compose up -d --build    builds it and starts it, see compose.yml
#
# Building fetches some 150 MB of Godot. Tried on amd64 and arm64.

# --- Godot, for the computer that builds ---------------------------------------
FROM --platform=$BUILDPLATFORM node:24-trixie-slim AS godot
ARG BUILDARCH
COPY docker/fetch_godot.mjs /opt/
RUN node /opt/fetch_godot.mjs /usr/local/bin /root/.local/share/godot/export_templates/4.7.2.stable "$BUILDARCH"

# --- The game --------------------------------------------------------------------
FROM godot AS build
WORKDIR /src
COPY game game
COPY assets/pictures assets/pictures
COPY tools/web tools/web
# The first look at the project fills Godot's own stores. It may complain: the
# textures the browser version gets as pictures need not be there.
RUN node tools/web/build.mjs --check && (godot --headless --path game --import > /tmp/import.log 2>&1 || true)
RUN node tools/web/build.mjs --together --out /out/web
RUN mkdir -p /out/server && godot --headless --path game --export-pack Server /out/server/scrap-riot.pck

# The server is Godot without its editor, for the computer that will run it, and
# beside it the pack of the same name.
FROM build AS server
ARG TARGETARCH
RUN cp /root/.local/share/godot/export_templates/4.7.2.stable/linux_release."$([ "$TARGETARCH" = arm64 ] && echo arm64 || echo x86_64)" /out/server/scrap-riot

# --- What runs ---------------------------------------------------------------------
FROM caddy:2.11.9-alpine AS caddy
# A copy without the right to use low ports, which would keep it from starting
# in a container that may not hand out rights. Docker lets everybody use them.
RUN cat /usr/bin/caddy > /caddy && chmod 755 /caddy

FROM debian:trixie-slim
# In /data the web server keeps its certificates, if it has a name to get them for.
RUN useradd --uid 10001 --no-create-home riot && install -d -o riot -g riot /data
COPY --from=caddy /caddy /usr/local/bin/caddy
COPY docker/Caddyfile docker/imprint.html /etc/caddy/
# The pages beside the game look like the guide for players.
COPY site/look/page.css site/look/yard.webp site/pictures/logo.webp game/assets/ui/icon.png /srv/look/
COPY game/assets/fonts/display.ttf /srv/look/fredoka.ttf
COPY game/assets/fonts/OFL.txt /srv/look/fredoka-licence.txt
COPY --chmod=755 docker/start.sh docker/health.sh /usr/local/bin/
COPY --from=server /out/server /srv/server
COPY --from=build /out/web /srv/web
USER riot
EXPOSE 8080
HEALTHCHECK --interval=30s --timeout=6s --start-period=20s --start-interval=1s CMD ["health.sh"]
CMD ["start.sh"]
