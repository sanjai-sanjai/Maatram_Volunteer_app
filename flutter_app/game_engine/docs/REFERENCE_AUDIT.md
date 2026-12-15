# Reference audit

How each file in `Game Reference/` was used.

| File | Shows | Where it is in the game | Differences |
| --- | --- | --- | --- |
| Aerial View of Tamil Nadu School Campus | U-shaped two-storey school, courtyard tree, gate, compound wall, bus, playground | Drone opening and campus (`campus.ts`, `world.py`) | Smaller ground so that phones can draw it |
| School Environment Master Reference | Gate, corridor, classroom, labs, library, office, staff room, colours | Gate, courtyard, corridors, Headmaster's office and Class 12-B are complete. | Library, labs and staff room are doors and signs only. The hall and water area are not built |
| School Visit_ Volunteer Adventure HUD | Map top left, slim mission bar, icons top right, joystick, run button | `ui.ts`, `map.ts` after a mission has been read | No level, XP or hearts, as the brief asks. Joystick is on the left |
| Volunteer Adventure_ School Visit | Large mission panel, distance, marker, hand button | Mission panel for the first seconds, marker, action button | No camera and eye buttons: they had no use in the mission |
| School Corridor Mission_ Classroom 3A | Corridor in afternoon light, red and cream wall, plants, students | Corridor to Class 12-B, baked light | Class 12-B as in the brief, not 3A |
| Volunteer Adventures_ School Visit | Character choice with two cards | `pick()` in `story.ts` | Live 3D people who can be turned, not pictures |
| Maatram Volunteer Character Reference Sheet | Curly hair, white logo T-shirt, dark jeans, backpack, watch | Male volunteer (`player_m`) | A different person, same style |
| Female Maatram Volunteer Reference Sheet | Tied hair, white logo T-shirt, dark jeans, backpack | Female volunteer (`player_f`) | Different person, same style |
| Maatram Foundation Team References | Four people in black polo shirts with logo, white-red collar, ID card | Team leader and three members | Same clothes; faces and names not used, see `ASSET_LICENSES.md` |
| Maatram Foundation_ Dreams Matter | The ten slides | `slides.json`, drawn on the classroom screen | Same order and layouts, new pictures. Wording waits for confirmation by Maatram |
| Imagen de ChatGPT 14 dic 2026 | Logo on white | Logo on shirts, walls, slides and pass | None |

## Not yet confirmed by Maatram

The slide texts marked `"confirm": true` in `slides.json` follow the brief. They have **not** been compared with the official website. Please read these slides before students see them: what Maatram is, how it helps, who can apply, the application steps, no fees or donations, and support after admission.
