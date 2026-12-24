#!/bin/sh
# Makes the picture of a yard that the minimap shows, from a view straight
# down on it. Needs a fresh web export in export/web, a web server on it,
# Node and ffmpeg:
#
#   sh tools/ground/small_map.sh duel_yard http://127.0.0.1:8060/index.html 248 168
#
# The two numbers are the size of the yard in metres with the rim the card
# shows (MiniMap.RIM on every side). The picture is calmed down: less
# contrast and colour, so that troops and signs stand out on it.
set -e
name=$1; page=$2; wide=$3; high=$4
mkdir -p build
node tools/web/drive.mjs --url "$page?auto&seed=1&map=$name&survey&fog=off" --timeout 18 --view 1920x1080 --size 1936x1160 \
	--shot build/small_map.png --quiet > build/small_map.log 2>&1
ffmpeg -v error -y -i build/small_map.png -vf "crop=round(1080*$wide/$high/2)*2:1080,scale=744:-2:flags=area,eq=contrast=0.80:brightness=0.05:saturation=0.85,unsharp=3:3:0.4" \
	-frames:v 1 -c:v libwebp -quality 86 "game/maps/${name}_small.webp"
ls -l "game/maps/${name}_small.webp"
