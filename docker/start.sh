#!/bin/bash
# Starts the game's server and the web server in front of it. When one of them
# ends, so does the other, and Docker starts the whole anew.

# What Godot writes down (its log) may go with the container.
XDG_DATA_HOME=/tmp/godot /srv/server/scrap-riot --headless -- \
	--port=8061 --behind-proxy --rooms="${ROOMS:-40}" --people="${PEOPLE:-200}" &

# Certificates are only there to be kept if it has a name to get them for.
if [[ -n ${SITE:-} ]]; then
	export XDG_DATA_HOME=/data
else
	unset SITE
	export XDG_DATA_HOME=/tmp/caddy
fi
XDG_CONFIG_HOME=/tmp/caddy caddy run --config /etc/caddy/Caddyfile --adapter caddyfile &

trap 'kill $(jobs -p) 2>/dev/null; wait; exit 0' TERM INT
wait -n
code=$?
echo "start: a part of the server ended ($code)" >&2
kill $(jobs -p) 2>/dev/null
wait
exit 1
