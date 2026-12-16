#!/usr/bin/env python3
"""Check Listing.md's fields against App Store Connect's character limits."""
import os, re, sys
LIMITS = {"promo": 170, "description": 4000, "keywords": 100, "whatsnew": 4000,
          "reviewnotes": 4000, "whattotest": 4000}
text = open(os.path.join(os.path.dirname(os.path.abspath(__file__)), "Listing.md"), encoding="utf-8").read()
ok = True
for name, body in re.findall(r"<!-- field: (\w+) -->\n(.*?)\n<!-- /field -->", text, re.S):
    n, lim = len(body), LIMITS[name]
    ok &= n <= lim
    print(f"{name:12s} {n:5d} / {lim}  {'ok' if n <= lim else 'TOO LONG'}")
for label, lim in [("Name", 30), ("Subtitle", 30)]:
    value = re.search(rf"- \*\*{label}\*\* \(\d+\): (.+)", text).group(1)
    ok &= len(value) <= lim
    print(f"{label:12s} {len(value):5d} / {lim}  {'ok' if len(value) <= lim else 'TOO LONG'}")
sys.exit(0 if ok else 1)
