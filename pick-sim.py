# Prints the simulator to use. Usage: pick-sim.py iphone|ipad   (same choice as the Mac's build script)
import io, subprocess
os_env = {"iphone": "iPhone", "ipad": "iPad"}
import os, sys
os.environ["FAMILY"] = os_env[sys.argv[1]]
os.environ["SDK"] = subprocess.run(["xcrun", "--sdk", "iphonesimulator", "--show-sdk-version"], capture_output=True, text=True).stdout.strip() or "999"
sys.stdin = io.StringIO(subprocess.run(["xcrun", "simctl", "list", "devices", "available", "-j"], capture_output=True, text=True, check=True).stdout)
import json, os, re, sys
d = json.load(sys.stdin)["devices"]
sdk = tuple(int(x) for x in (os.environ.get("SDK", "999").split(".") + ["0", "0"])[:3] if x.isdigit())
family = os.environ["FAMILY"]
def ver(rt):
    m = re.search(r"iOS-(\d+)-(\d+)(?:-(\d+))?", rt)
    return tuple(int(x or 0) for x in m.groups()) if m else None
def iphone(name):
    m = re.match(r"iPhone (\d+)( Pro)?", name)
    return (int(m.group(1)), 1 if m.group(2) else 0) if m else (0, 0)
def ipad(name):
    for tier, prefix in ((3, "iPad Pro"), (2, "iPad Air"), (0, "iPad mini")):
        if name.startswith(prefix): return (tier, name)
    return (1, name)
model = iphone if family == "iPhone" else ipad
best = None
for rt, devs in d.items():
    v = ver(rt)
    if v is None or v[:2] > sdk[:2]: continue
    for x in devs:
        if not x["name"].startswith(family): continue
        key = (v, model(x["name"]))
        if best is None or key > best[0]: best = (key, x["udid"])
print(best[1] if best else "")
