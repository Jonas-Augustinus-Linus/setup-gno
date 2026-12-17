"""Run gno-matcher.json over captured gno output the way the Actions runner
does: per line, the first matcher whose regexp matches makes one annotation.

    python3 test/matcher.py gno-matcher.json output.txt

Prints one line per annotation. Exits 1 if no line matched, or if a line that
starts a gno error (it carries "(code=" and is not indented) matched nothing,
or matched only gno-other although it names a .gno file, line and column. That
is how a change in gno's output format would show up.
"""
import json
import re
import sys

LOCATED = re.compile(r"\.gno:\d+:\d+")

matchers = json.load(open(sys.argv[1], encoding="utf-8"))["problemMatcher"]
found, missed = 0, []
for line in open(sys.argv[2], encoding="utf-8"):
    line = line.rstrip("\r\n")
    for matcher in matchers:
        pattern = matcher["pattern"][0]
        m = re.search(pattern["regexp"], line)
        if m:
            if matcher["owner"] == "gno-other" and LOCATED.search(line):
                missed.append(line)
            else:
                fields = {k: m.group(v) for k, v in pattern.items() if k != "regexp"}
                print(matcher["owner"], json.dumps(fields, sort_keys=True))
                found += 1
            break
    else:
        if "(code=" in line and not line[:1].isspace():
            missed.append(line)

for line in missed:
    print("NOT MATCHED:", line)
sys.exit(0 if found and not missed else 1)
