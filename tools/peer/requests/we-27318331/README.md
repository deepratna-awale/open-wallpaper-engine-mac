# Captures from Wallpaper Engine build 27318331

Four requests for the December build's follow-ups (#721). Earlier captures on this branch used WE 2.8.0.42; these need the **current WE, build 27318331**, the one whose assets Open Wallpaper Engine now targets.

Put every result under `tools/peer/requests/we-27318331/results/`, in the subfolder each request names, and commit it back to this branch (`we-test-wp-images`).

Ground rules:
- Stills are **PNG**, full screen, uncropped. JPEG blurs the edges some of these are measured on.
- Capture on a **1920×1080** display at 100% scaling, with desktop icons hidden and no windows over the wallpaper.
- Add a `notes.txt` to each results subfolder: WE's version (Settings › About), the settings used, and anything that didn't go as described.
- Restore the user's wallpaper and `config.json` afterwards.
- Don't use the editor's File › Quit: it closes all of WE.

## 1. Soft shadows (PCSS) — #731 → `results/pcss/`

`pcss/` holds six small 3D scenes, each a white cube on a white ground lit by one shadow-casting light:

| Project | Light | Penumbra |
|---|---|---|
| `pcss-spot-penumbra-0`, `-1`, `-4` | a spot pointing straight down, left of the cube | 0, 1, 4 |
| `pcss-sun-penumbra-0`, `-1`, `-4` | a directional light from the front right | 0, 1, 4 |

They use only WE's own `generic4` shader and `util/white` texture, plus two box models (`make.py` writes them all).

1. Copy the six `pcss-*` folders into `…\steamapps\common\wallpaper_engine\projects\myprojects\` and restart WE. They appear in the browser under Installed.
2. Settings › Performance: Shadows **High**, Post-processing **Enabled**.
3. For each project, take two stills, each 2 s after the change:
   - Soft shadows (PCSS) **off**: `<project>-off.png`
   - Soft shadows (PCSS) **on**: `<project>-on.png`
4. Then Shadows **Ultra**, soft shadows **on**: `pcss-spot-penumbra-4-on-ultra.png` and `pcss-sun-penumbra-4-on-ultra.png`.

That's 14 PNGs. In `notes.txt`, say whether the Soft shadows option was greyed out at any shadow setting.

If WE won't open the projects (it may not read the hand-written `.mdl` files), build one scene by hand instead:
1. Create Wallpaper › 3D scene. Import `pcss/obj/ground.obj` and `pcss/obj/cube.obj`. Place the ground at 0 0 0 and the cube at 0 1 0, turned 0.5 rad about y.
2. Give both models a plain white material with lighting on.
3. Camera: eye 0 9 13, looking at 0 0.5 0, FOV 50.
4. Spot light: at -2 7 0 pointing straight down; inner cone 30, outer 40, radius 25, intensity 6, light source size 0.5, cast shadows on.
5. Capture as above with its Penumbra at 0, 1 and 4.
6. Replace it with a directional light (intensity 2, cast shadows on, high from the front right) and capture again, named `pcss-sun-…`.

Save that project's folder in `results/pcss/` too.

## 2. Hinata's volumetric light — PR #735 → `results/3352730400/`

Workshop 3352730400 (Hinata Uzumaki), the same wallpaper as the earlier `3352730400/vol_*` captures, now on build 27318331.

1. Settings › Performance: Post-processing **Enabled**, Shadows as the earlier captures (medium).
2. Take one still 10 s after applying the wallpaper with Volumetrics at each of: **off**, **Low**, **Medium**, **High**.
3. Name them `vol_off.png`, `vol_low.png`, `vol_medium.png`, `vol_high.png`.

OWE compares the mean brightness of x 300–700, y 0–400 (the spot's wedge, top left) against these.

## 3. A Quick Effects project — #732 → `results/quickeffects/`

Build 27318331 adds Create Wallpaper › Quick Effects. OWE needs the project WE writes, to check every Quick Effect plays.

1. Create Wallpaper › Quick Effects, with a landscape photo that has **sky and water** in it (cloud motion and water ripple need both), SFW.
2. Turn on as many Quick Effects as WE lets you combine. Make sure to include **reactive fog**, **cloud motion** and **water ripple**, plus depth parallax, heat haze, light shafts, snow or rain, screen drops, dust motes, sparkle and underwater.
3. If some effects exclude each other, make a second project with the rest.
4. Save each project, then zip its whole folder (it holds `project.json` and `scene.json`; WE's default output is `projects/myquickeffects`). Name the zips `quickeffects-1.zip` and `quickeffects-2.zip`.
5. Take a still of each project playing: `quickeffects-1.png`, `quickeffects-2.png`.
6. In `notes.txt`, list which effects each project has.

## 4. Particles fading near the camera — #730 → `results/near-fade/`

Build 27318331 fades 3D particles as they reach the camera (`g_ParticleNearFadePlane`). OWE needs to see how fast they fade.

Use Workshop **3378346807 (3D Snowflakes, rated Everyone)**, whose flakes fly at the viewer. If it doesn't show flakes passing close to the camera, use another SFW (Everyone) 3D particle wallpaper with snow or embers flying at the camera, and name it in `notes.txt`.

1. Settings › Performance: Post-processing **Enabled**, other settings at their defaults. Don't move the mouse during the capture.
2. 10 s after applying the wallpaper, take 3 stills 1 s apart: `near-fade-1.png`, `near-fade-2.png`, `near-fade-3.png`.
3. Record a 5 s clip of the same view at 30 fps (`near-fade.mp4`, ffmpeg gdigrab as in `shoot.ps1`).
4. In `notes.txt`, note the wallpaper ID, its user property values if any were changed, and the time after load each still was taken.
