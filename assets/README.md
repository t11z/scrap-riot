# Art and sounds: where they come from, and what you may do with them

Everything in this repository is under the [MIT licence](../LICENSE), pictures
and models included, with the two exceptions below.

| What | Where | How it was made |
| --- | --- | --- |
| Models, textures, portraits, stickers, logo | `game/assets/models`, `game/assets/ui`, `assets/pictures` | Generated with [Meshy](https://www.meshy.ai), then cleaned up, cut, baked and shrunk by the scripts in `tools` and `game/tools` |
| Figures of the four gangs | `game/assets/figures` | The same, with a skeleton and movements from Meshy's library |
| Ground, light and litter | `game/assets/ground`, `game/maps` | Computed by `tools/ground` and `tools/light`, partly in Blender |
| Typeface | `game/assets/fonts` | [Fredoka](https://github.com/hafontia/Fredoka-One), under the [SIL Open Font License](../game/assets/fonts/OFL.txt) |
| Sounds, music, Granny Sprocket's voice | not in here | Generated with [ElevenLabs](https://elevenlabs.io) |

## Exception one: how the animals move

The movements inside the figures belong to Meshy. You may pass them on as part
of the figures, so with the game and with whatever you make of it. You may not
take them out and hand them on as animations
([Meshy's explanation](https://help.meshy.ai/en/articles/900000394-animation-library-motion-and-ai-identifiers-what-your-license-covers)).

## Exception two: there is no sound in here

ElevenLabs lets its sounds be part of a game, but not be handed out as single
files, and a public repository does exactly that. So the sounds are kept in a
private one, and what you build from this source keeps quiet. Nothing else is
missing: it builds, runs and passes its tests.

- **To play or host the game with sound**, take the finished image, see
  [HOSTING.md](../HOSTING.md). It has all of them.
- **To work on the game**, you will rarely need them. The text on the screen says
  the same as Granny Sprocket.
- **To give the game sounds of your own** that everybody may pass on: very welcome,
  open an issue first. `game/client/sound_bank.gd` lists what there should be.
  A file `game/assets/audio/NAME_1.ogg` is all the game asks for.

Maintainers get the sounds with `node tools/sounds.mjs`. The raw material,
from which the models, figures and sounds were made, is in the same private
repository.
