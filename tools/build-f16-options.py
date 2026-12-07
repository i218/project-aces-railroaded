"""Open F16-Transport.blend in Blender and pass Highway's checkout and Railroaded media."""
import importlib.util
import struct
import sys
from pathlib import Path

from mathutils import Matrix

highway, media = map(Path, sys.argv[sys.argv.index("--") + 1:])
spec = importlib.util.spec_from_file_location("highway_packed", highway / "tools/build_packed_cargo.py")
model = importlib.util.module_from_spec(spec)
spec.loader.exec_module(model)
model.media = media


def extract_cargo(build):
    cargo = []
    restraints = []
    lashing = model.lashing
    eye = model.tie_down_eye
    save = model.save_model

    def collect_restraint(*args, **kwargs):
        restraints.extend(lashing(*args, **kwargs))
        return []

    def collect_eye(*args, **kwargs):
        restraints.extend(eye(*args, **kwargs))
        return []

    model.lashing, model.tie_down_eye = collect_restraint, collect_eye
    model.save_model = lambda _, triangles: cargo.extend(triangles)
    try:
        build()
    finally:
        model.lashing, model.tie_down_eye, model.save_model = lashing, eye, save
    return cargo, restraints


for code, build in (("FA", model.build_assembled), ("FP", lambda: model.build_f16(False))):
    body, ties = extract_cargo(build)
    # Undo the road deck origins. Translate fittings together with the airframe.
    placement = Matrix.Translation((0, 0, -.402))
    for suffix, triangles in (("", body), ("Ties", ties)):
        adapted = [[(placement @ p, n, uv, material) for p, n, uv, material in triangle]
                   for triangle in triangles]
        model.save_model("AcesRailLoad" + code + suffix, adapted)

model.save_atlas("AcesRailF16Options")
texture = media / "textures/Vehicles/AcesRailF16Options.png"
data = texture.read_bytes()
chunks = bytearray(data[:8])
offset = 8
while offset < len(data):
    size, kind = struct.unpack_from(">I4s", data, offset)
    end = offset + size + 12
    if kind not in (b"eXIf", b"oFFs"):
        chunks.extend(data[offset:end])
    offset = end
texture.write_bytes(chunks)
