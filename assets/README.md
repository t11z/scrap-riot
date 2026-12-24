# Art and sound: where it comes from, and what you may do with it

Everything in this repository is under the [MIT licence](../LICENSE), models and
pictures included. There are two exceptions: the movements inside the figures,
and the typeface.

| What | Where | How it was made |
| --- | --- | --- |
| Models, textures, portraits, stickers, logo | `game/assets/models`, `game/assets/ui`, `assets/pictures` | Generated with [Meshy](https://www.meshy.ai), then cleaned up, cut, baked and shrunk by the scripts in `tools` and `game/tools` |
| Figures of the four gangs | `game/assets/figures` | The same, with a skeleton and movements from Meshy's library |
| Ground, light and litter | `game/assets/ground`, `game/maps` | Computed by `tools/ground` and `tools/light`, partly in Blender |
| Typeface | `game/assets/fonts` | [Fredoka](https://github.com/hafontia/Fredoka-One), under the [SIL Open Font License](../game/assets/fonts/OFL.txt) |

## How the animals move

The movements inside the figures belong to Meshy. You may pass them on as part
of the figures, so with the game and with whatever you make of it. You may not
take them out and hand them on as animations
([Meshy's explanation](https://help.meshy.ai/en/articles/900000394-animation-library-motion-and-ai-identifiers-what-your-license-covers)).

This is why the raw material of the models and figures is kept outside. You will
not miss it: whatever the game loads is in here, ready to use.

## There is no sound yet

New sounds are being made. Until they are in, the game keeps quiet, and nothing
else about it changes: it builds, runs and passes its tests without them.

Somebody who works on sound finds the places here:

- `game/client/sound_bank.gd` lists every sound of the game. Its recordings are
  `game/assets/audio/NAME_1.ogg`, `NAME_2.ogg` and so on; one is enough.
- `game/client/music.gd` plays the band, `game/client/coach_voice.gd` what Granny
  Sprocket says. Her words are on the screen as well.
- The scripts in `tools/audio` cut all of these from longer recordings in
  `assets/sound`.

Would you like to give the game sounds of your own? Very welcome, but open an
issue first. They have to be yours, or under a licence that lets everybody pass
them on.
