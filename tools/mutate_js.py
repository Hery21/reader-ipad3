# Usage: mutate_js.py <file> <label> <old> <new>  (repo root): one edit, run npm test, restore.
import re, subprocess, sys
path, label, old, new = sys.argv[1:5]
src = open(path).read()
if src.count(old) != 1:
    print(f"{label:36s} NOT APPLIED (matched {src.count(old)} times)"); sys.exit(1)
open(path, "w").write(src.replace(old, new))
try:
    r = subprocess.run(["npm", "test"], capture_output=True, text=True)
    text = r.stdout + r.stderr
finally:
    open(path, "w").write(src)
failed = re.findall(r"^# fail (\d+)", text, re.M)
names = re.findall(r"^not ok \d+ - (.*)$", text, re.M)
if failed and failed[0] != "0": print(f"{label:36s} caught by {names[0] if names else 'a test'}")
elif "SyntaxError" in text: print(f"{label:36s} DID NOT PARSE")
else: print(f"{label:36s} SURVIVED  <-- no test noticed")
