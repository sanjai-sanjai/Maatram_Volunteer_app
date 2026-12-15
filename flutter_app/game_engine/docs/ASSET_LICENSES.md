# Where every asset comes from

| Asset | Source | Licence |
| --- | --- | --- |
| People: bodies, heads, base animations | Microsoft Rocketbox Avatar Library. Clothes, colours, hair, uniforms, bags and faces were changed in Blender (`tools/blender/cast.py`, `heads.py`, `anims.py`) | MIT |
| Surfaces: painted plaster, granite tile, soil, concrete pavers, asphalt, wood | Poly Haven | CC0 |
| Sky `kloofendal_48d_partly_cloudy_puresky` | Poly Haven | CC0 |
| Books, one chair, one potted plant | Poly Haven models, reduced | CC0 |
| School, gate, rooms, furniture, trees, bus, signs, home, college | Made for this project (`tools/blender/world.py`, `props.py`, `leaf.py`, `line.py`) | Project's own |
| Sound effects, ambience, five music themes | Calculated by `tools/sound/make.py`, no recordings used | Project's own |
| Spoken dialogue (188 files, 16.5 minutes) | ElevenLabs text to speech, model `eleven_v4_turbo`, ready-made voices (Alice, Will, Sarah, Eric, Chris, Bella, Bill, Lily, Liam, Charlie, Jessica, Laura, Matilda). Made with `tools/voices.mjs` on the free plan | ElevenLabs terms. On the free plan: no commercial use, and ElevenLabs must be credited. A paid plan is needed before any commercial release. No voice was cloned |
| Slide pictures and dashboard cards | Pictures taken inside this game (`tools/art.mjs`) | Project's own |
| Logo | Supplied in `Game Reference/` | Maatram Foundation |
| Mukta Malar, Poppins | Ek Type, Indian Type Foundry | SIL OFL 1.1 |
| Permanent Marker | Font Diner | Apache 2.0 |
| Babylon.js | `@babylonjs/core`, `@babylonjs/loaders` 9.39.0 | Apache 2.0 |
| Havok Physics | `@babylonjs/havok` 1.3.14 | MIT (package); see the licence file in the package |

No asset was bought. ElevenLabs was used on its free plan; nothing was paid.

Real recordings (when added with `tools/recordings.mjs`) are made by volunteers who agreed in the booklet to their voice being used in the game and its demos, and who can ask for it to be removed. `voice.json` marks each one with `recorded: true` and the speaker's name. They replace the ElevenLabs file for that line, so the ElevenLabs terms no longer apply to it.

The pictures in `Game Reference/` were used only to judge look and layout. None of them is shipped inside the game, apart from the logo. The faces in the team sheet were **not** rebuilt, because no permission to use anyone's likeness is on file. The team members are called "Maatram Team Leader" and "Maatram Team Member" in the game.
