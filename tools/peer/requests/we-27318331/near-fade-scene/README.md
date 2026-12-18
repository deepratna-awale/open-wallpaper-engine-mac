# Particle near fade, a measured scene — #730 → `results/near-fade-scene/`

The 3D Snowflakes captures couldn't pin down how fast WE 2.9 fades particles near the camera
(`g_ParticleNearFadePlane`). These two projects make it measurable: a fixed 3D camera and eight
white squares on black, one per column, at **0.25, 0.5, 1, 1.5, 2, 3, 5 and 8** units from the eye
(left to right). Each square is sized to cover the same share of the screen, so without a near fade
all eight are equally white. Whatever dims the left ones is the near fade.

| Project | `nearz` |
|---|---|
| `near-fade-nearz-0.01` | 0.01 |
| `near-fade-nearz-1` | 1 (the squares at 0.25 and 0.5 sit in front of the near plane and may be clipped) |

They use only WE's `genericparticle` shader and `util/white` texture (`make.py` writes them).

1. Copy both `near-fade-nearz-*` folders into `…\steamapps\common\wallpaper_engine\projects\myprojects\` and restart WE.
2. Settings › Performance: Post-processing **Enabled**, other settings as they are. Desktop icons hidden, no windows over the wallpaper, mouse still.
3. Open each project as the wallpaper and take one full-screen PNG still 5 s later: `near-fade-nearz-0.01.png`, `near-fade-nearz-1.png`.
4. In `notes.txt`: WE's version, the display size and scaling, and whether any square was missing or not square.

Put the stills and `notes.txt` in `tools/peer/requests/we-27318331/results/near-fade-scene/`.

OWE compares the squares' mean brightness against their distance: OWE's stand-in plane (0, 0, 0, 1) fades only within one unit of the eye, so it would dim the 0.25 and 0.5 squares and leave the rest white.
