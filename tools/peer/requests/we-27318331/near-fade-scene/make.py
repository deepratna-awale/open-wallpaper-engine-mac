#!/usr/bin/env python3
"""Writes the near-fade test project: a fixed 3D camera and eight white square particles, one per
column, at 0.25 to 8 units from the eye (two projects: nearz 0.01 and 1), each sized to cover the same share of the screen. With no
near fade every square is equally bright; WE's g_ParticleNearFadePlane dims the near ones."""
import json, math, os

HERE = os.path.dirname(os.path.abspath(__file__))
OUT = HERE
NEAR_ZS = [0.01, 1.0]
EYE_Z = 10.0
FOV = 50.0
DISTANCES = [0.25, 0.5, 1.0, 1.5, 2.0, 3.0, 5.0, 8.0]
SCREEN_SIZE = 0.08  # each square's height as a share of the screen height


def write(path, value):
    full = os.path.join(OUT, PROJECT, path)
    os.makedirs(os.path.dirname(full), exist_ok=True)
    with open(full, "w", encoding="utf-8") as f:
        json.dump(value, f, indent=1)


def project(near):
    half = math.tan(math.radians(FOV / 2))  # half the view's height at distance 1
    objects = []
    for index, distance in enumerate(DISTANCES):
        # Columns from -0.7 to +0.7 of the half-width (16:9), all on the horizon line.
        column = -0.7 + 1.4 * index / (len(DISTANCES) - 1)
        x = column * half * 16 / 9 * distance
        size = SCREEN_SIZE * 2 * half * distance
        name = f"square-{distance:g}"
        write(f"particles/{name}.json", {
            "material": "materials/nearfade/square.json",
            "maxcount": 1,
            "starttime": 0,
            "emitter": [{"name": "boxrandom", "rate": 1000, "origin": "0 0 0",
                         "distancemin": "0 0 0", "distancemax": "0 0 0"}],
            "initializer": [
                {"name": "lifetimerandom", "min": 100000, "max": 100000},
                {"name": "sizerandom", "min": size, "max": size},
                {"name": "colorrandom", "min": "255 255 255", "max": "255 255 255"},
                {"name": "alpharandom", "min": 1, "max": 1},
            ],
            "operator": [{"name": "movement", "gravity": "0 0 0", "drag": 0}],
        })
        objects.append({"id": index + 1, "name": name, "particle": f"particles/{name}.json",
                        "origin": f"{x:.5f} 0.00000 {EYE_Z - distance:.5f}",
                        "angles": "0.00000 0.00000 0.00000", "scale": "1.00000 1.00000 1.00000",
                        "visible": True})
    write("materials/nearfade/square.json", {"passes": [{
        "shader": "genericparticle", "blending": "translucent", "cullmode": "nocull",
        "depthtest": "disabled", "depthwrite": "disabled", "textures": ["util/white"]}]})
    write("scene.json", {
        "camera": {"eye": f"0.00000 0.00000 {EYE_Z:.5f}", "center": "0.00000 0.00000 0.00000",
                   "up": "0.00000 1.00000 0.00000"},
        "general": {"ambientcolor": "0.2 0.2 0.2", "skylightcolor": "0.2 0.2 0.2",
                    "clearcolor": "0.00000 0.00000 0.00000", "clearenabled": True, "bloom": False,
                    "hdr": False, "camerafade": False, "cameraparallax": False, "camerashake": False,
                    "camerapreview": True, "fov": FOV, "nearz": near, "farz": 1000.0, "zoom": 1.0,
                    "orthogonalprojection": None},
        "objects": objects, "version": 3})
    write("project.json", {"file": "scene.json", "title": PROJECT, "type": "scene",
                           "general": {"properties": {}}})


def main():
    global PROJECT
    for near in NEAR_ZS:
        PROJECT = f"near-fade-nearz-{near:g}"
        project(near)


if __name__ == "__main__":
    main()
