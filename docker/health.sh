#!/bin/bash
# Shakes hands with the game's server the way a browser does. It only answers
# when it is awake. (The web server needs no question: without it the
# container ends, see start.sh.)
exec 3<>/dev/tcp/127.0.0.1/8061 || exit 1
printf 'GET /ws HTTP/1.1\r\nHost: here\r\nUpgrade: websocket\r\nConnection: Upgrade\r\nSec-WebSocket-Version: 13\r\nSec-WebSocket-Key: c2NyYXAgcmlvdCBoZWFsdGg=\r\n\r\n' >&3
read -r -t 5 answer <&3
[[ $answer == 'HTTP/1.1 101'* ]]
