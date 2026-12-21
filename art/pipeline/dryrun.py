"""Build every catalog building whose builder exists (no render) to catch
errors fast: python dryrun.py [ids|all]"""
import sys, os, traceback
HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
import bpy
import buildings_catalog as CAT
from lumi import building_types as BT
from lumi import buildings as K

cat = CAT.by_id()
ids = list(cat) if len(sys.argv) < 2 or sys.argv[1] == "all" else sys.argv[1].split(",")
bad = 0
for bid in ids:
    spec = cat[bid]
    if spec["base_mesh"] not in BT.BUILDERS:
        continue
    try:
        bpy.ops.wm.read_factory_settings(use_empty=True)
        K.reset()
        K.setup_render(256, 8)
        K.lights()
        K.iso_camera(spec["footprint_w"], 256)
        bd = BT.build(spec)
        for ph in (0.0, 0.37, 0.99):
            bd.animate(ph)
        emit = [o.name for o in bpy.data.objects if getattr(o, "lightgroup", "") == "emit"]
        if spec["has_emissive"] and not emit:
            print(f"[{bid}] WARNING emissive building without emit objects")
        print(f"[{bid}] ok objs={len(bpy.data.objects)} emit={len(emit)} anims={len(bd.anims)}")
    except Exception:
        bad += 1
        print(f"[{bid}] ERROR")
        traceback.print_exc()
print("errors:", bad)
