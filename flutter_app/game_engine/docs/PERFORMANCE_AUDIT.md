# School Visit: performance audit and optimisation, December 2026

Everything marked **measured** was measured on one computer: Intel i5-12450HX, Intel UHD Graphics (the weak built-in card, forced on purpose), Windows 11, Chrome without a window, picture 844x390 at 2x, fixed quality, automatic resolution off. "Slowed 4x" is Chrome's processor slow-down, used to imitate a phone's processor. **No phone was connected**, so nothing here is a phone result.

## 1. Baseline (measured, before any change)

`real` = frames as the player gets them on a 60 Hz screen, while walking and turning for 15 s. `cost` = the same without the screen's limit.

| Quality, place | Processor | fps | p50 / p95 / p99 / worst ms | script per frame p50 / p95 ms | graphics card p50 ms | draw calls |
|---|---|---|---|---|---|---|
| Low, yard | full speed | 59.4 | 16.7 / 17 / 17.4 / 50.1 | 5.5 / 11.4 | 8.77 | 90 |
| Low, classroom | full speed | 60 | 16.7 / 16.9 / 17.2 / 17.7 | 6 / 10.9 | 10.56 | 84 |
| Medium, yard | full speed | 59.3 | 16.7 / 17 / 17.9 / 50.1 | 7 / 13.1 | 11.38 | 120 |
| Medium, classroom | full speed | 60 | 16.7 / 16.8 / 17.2 / 17.4 | 8 / 12.7 | 12.25 | 128 |
| High, yard | full speed | 48.3 | 16.7 / 33.5 / 50.1 / 66.8 | 7 / 22.6 | 19.06 | 124 |
| High, classroom | full speed | 45.9 | 16.7 / 33.4 / 33.5 / 33.8 | 8.9 / 26.8 | 21.57 | 149 |
| Low, yard | slowed 4x | 32.2 | 33.2 / 66.5 / 66.9 / 133.3 | 37.3 / 83.5 | 9.15 | 104 |
| Low, classroom | slowed 4x | 30.6 | 33.3 / 50.3 / 99.9 / 116.7 | 29.3 / 52.5 | 10.22 | 84 |
| Medium, yard | slowed 4x | 20.8 | 50 / 83.4 / 100.1 / 116.7 | 36.2 / 70.4 | 15.94 | 131 |
| Medium, classroom | slowed 4x | 25.7 | 33.4 / 66.7 / 83.3 / 83.4 | 50.4 / 90.8 | 19.58 | 129 |

Start until the menu: 7.8 to 8.6 s, slowed 4x 22 to 24 s. Files read before the menu: 332 to 337, 39 MB. Memory: 97 to 107 MB script, 403 to 462 MB textures, 9 MB geometry. Build: 42 MB, 455 files.

## 2. Where the time goes (measured)

| Finding | Number |
|---|---|
| Handing draw calls to the graphics card is most of the script time | 4.5 to 6.6 of 5.5 to 8 ms; slowed 4x 23 to 31 of 29 to 37 ms |
| Draw calls in the yard, Medium | people 37, their shadows 27, building 28, props 13, signs 10, rest 6 |
| Route to the goal worked out again every 0.6 s, also when nothing moved | about 3 to 4 ms each time, so a regular hitch on a slow processor |
| After-effects (picture processing and edge smoothing) | 4.6 of 11.2 ms on the graphics card, Medium |
| Textures | 424 MB, 334 of them. The two Maatram logos are held 10 times, body reliefs are held 2 to 4 times, the player that was not chosen stays loaded |
| Loading: pictures unpacked on the main thread | 1.8 of 9 s |
| Loading: all voices (both the man's and the woman's) and all music before the menu | 11.9 of 33 MB |
| Physics | 0.3 ms: not a bottleneck. One static body with boxes, one capsule |
| Memory clean-up pauses during play | below 0.3%: not a bottleneck |
| Messages between Flutter and the game | a few per minute: not a bottleneck |

## 3. Plan, ranked

| # | Change | Expected gain | Effort | Risk | Picture |
|---|---|---|---|---|---|
| 1 | Join the building's parts that share a texture into one mesh | high, processor | medium | low | same |
| 2 | One joined shadow body per person instead of 4 to 10 parts | high, processor | medium | low | same |
| 3 | Join a person's parts that share a material | medium, processor | low | low | same |
| 4 | Route only when the player or goal moved, and a faster search | medium, hitches | low | low | same |
| 5 | Every picture once on the graphics card; the other player only when shown | high, memory | medium | low | same |
| 6 | Unpack pictures off the main thread | medium, loading | low | low | same |
| 7 | Voices and music fetched when needed, the next line ahead of time | medium, loading and memory | medium | medium | same |
| 8 | Smaller number format where the picture is already final; one-channel shadow map | medium, graphics card and memory | low | low | differences below what the eye sees |
| 9 | No drawing while paused | heat and battery | low | low | same |
| 10 | Fewer objects looked at per frame; people who sit still keep their position | medium, processor | low | low | same |
| 11 | Phone server: compiled code may be kept between starts | loading | low | low | same |
| 12 | Measuring overlay for real phones, off for players | none itself | low | low | none |

Not planned, with the reason: simpler collision shapes, object pools and fewer bridge messages (measured as no bottleneck); thin instances and culling of props (already there).
