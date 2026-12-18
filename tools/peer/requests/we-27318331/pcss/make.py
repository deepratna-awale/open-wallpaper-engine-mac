# Writes the six pcss-* scene projects and obj/ next to this script.
import json, os, struct, shutil, math
OUT = os.path.dirname(os.path.abspath(__file__))
MATERIAL = 'materials/pcss/lit.json'

def cstr(s): return s.encode() + b'\0'
def u32(v): return struct.pack('<I', v)
def blob(b): return u32(len(b)) + b

def box(size, centre):
    faces = [((1,0,0),(0,0,-1),(0,1,0)), ((-1,0,0),(0,0,1),(0,1,0)), ((0,1,0),(1,0,0),(0,0,-1)),
             ((0,-1,0),(1,0,0),(0,0,1)), ((0,0,1),(1,0,0),(0,1,0)), ((0,0,-1),(-1,0,0),(0,1,0))]
    verts, idx = [], []
    for f, (n, u, v) in enumerate(faces):
        for (su, sv), (tu, tv) in zip([(-1,-1),(1,-1),(1,1),(-1,1)], [(0,1),(1,1),(1,0),(0,0)]):
            unit = [n[i] + su*u[i] + sv*v[i] for i in range(3)]
            p = [centre[i] + unit[i]*size[i]/2 for i in range(3)]
            verts += p + list(n) + [tu, tv]
        b = f*4; idx += [b, b+1, b+2, b, b+2, b+3]
    return verts, idx

def mdl(size, centre):
    verts, idx = box(size, centre)
    d = cstr('MDLV0013') + u32(0x3 | 0x8) + u32(1) + u32(1) + cstr(MATERIAL) + u32(0)
    d += blob(struct.pack('<%df' % len(verts), *verts)) + blob(struct.pack('<%dH' % len(idx), *idx)) + cstr('')
    return d

LIGHTS = {
    # A spot above and to the left of the cube, pointing straight down (its local +X turned to -Y).
    'spot': {'light': 'lspot', 'origin': '-2.00000 7.00000 0.00000', 'angles': '0.00000 0.00000 -1.57080',
             'innercone': 30.0, 'outercone': 40.0, 'radius': 25.0, 'intensity': 6.0},
    # A sun low from the front right, so the cube throws a long shadow back and to the left.
    'sun': {'light': 'ldirectional', 'origin': '0.00000 10.00000 0.00000', 'angles': '0.00000 2.53073 0.95993',
            'intensity': 2.0, 'cascadedistance0': 8.0, 'cascadedistance1': 20.0, 'cascadedistance2': 60.0},
}

def scene(light, penumbra):
    general = {"ambientcolor": "0.20000 0.20000 0.20000", "skylightcolor": "0.20000 0.20000 0.20000",
               "clearcolor": "0.50000 0.60000 0.70000", "clearenabled": True, "bloom": False, "hdr": False,
               "camerafade": False, "cameraparallax": False, "camerashake": False, "camerapreview": True,
               "fov": 50.0, "nearz": 0.1, "farz": 1000.0, "zoom": 1.0, "orthogonalprojection": None,
               "lightconfig": {"spot": 1, "spotshadow": 1, "directional": 1, "directionalshadow": 1}}
    lightObject = {"id": 3, "name": "light", "castshadow": True, "color": "1.00000 1.00000 1.00000",
                   "exponent": 2.0, "penumbra": penumbra, "lightsourcesize": 0.5,
                   "parallaxDepth": "0.00000 0.00000", **LIGHTS[light]}
    return {"camera": {"eye": "0.00000 9.00000 13.00000", "center": "0.00000 0.50000 0.00000", "up": "0.00000 1.00000 0.00000"},
            "general": general,
            "objects": [
                {"id": 1, "name": "ground", "model": "models/pcss/ground.mdl", "origin": "0.00000 0.00000 0.00000",
                 "angles": "0.00000 0.00000 0.00000", "scale": "1.00000 1.00000 1.00000", "visible": True},
                {"id": 2, "name": "cube", "model": "models/pcss/cube.mdl", "origin": "0.00000 1.00000 0.00000",
                 "angles": "0.00000 0.50000 0.00000", "scale": "1.00000 1.00000 1.00000", "visible": True},
                lightObject],
            "version": 3}

for n in os.listdir(OUT):
    if n.startswith('pcss-') or n == 'obj': shutil.rmtree(os.path.join(OUT, n))
material = {"passes": [{"shader": "generic4", "blending": "normal", "cullmode": "normal", "depthtest": "enabled",
                        "depthwrite": "enabled", "textures": ["util/white"], "combos": {"LIGHTING": 1}}]}
names = []
for light in LIGHTS:
    for penumbra in (0, 1, 4):
        name = 'pcss-%s-penumbra-%d' % (light, penumbra)
        names.append(name)
        root = os.path.join(OUT, name)
        for sub in ('models/pcss', 'materials/pcss'):
            os.makedirs(os.path.join(root, sub))
        open(os.path.join(root, 'models/pcss/ground.mdl'), 'wb').write(mdl((24, 0.2, 24), (0, -0.1, 0)))
        open(os.path.join(root, 'models/pcss/cube.mdl'), 'wb').write(mdl((2, 2, 2), (0, 0, 0)))
        json.dump(material, open(os.path.join(root, MATERIAL), 'w'), indent=1)
        json.dump(scene(light, float(penumbra)), open(os.path.join(root, 'scene.json'), 'w'), indent=1)
        json.dump({"file": "scene.json", "title": name, "type": "scene", "general": {"properties": {}}},
                  open(os.path.join(root, 'project.json'), 'w'), indent=1)
# The same shapes as OBJ, for the fallback in steps.md.
def obj(size, centre, path):
    verts, idx = box(size, centre)
    with open(path, 'w') as f:
        for i in range(0, len(verts), 8):
            f.write('v %g %g %g\n' % tuple(verts[i:i+3]))
        for i in range(0, len(verts), 8):
            f.write('vn %g %g %g\n' % tuple(verts[i+3:i+6]))
        for i in range(0, len(idx), 3):
            a, b, c = (j + 1 for j in idx[i:i+3])
            f.write('f %d//%d %d//%d %d//%d\n' % (a, a, b, b, c, c))
os.makedirs(os.path.join(OUT, 'obj'))
obj((24, 0.2, 24), (0, -0.1, 0), os.path.join(OUT, 'obj/ground.obj'))
obj((2, 2, 2), (0, 0, 0), os.path.join(OUT, 'obj/cube.obj'))
print('wrote', sorted(n for n in os.listdir(OUT) if n.startswith('pcss-')))
