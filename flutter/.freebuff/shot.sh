#!/usr/bin/env bash
# usage: shot.sh <name>  -> captures to .freebuff/<name>.png and prints a
# color/structure summary (gold accent bbox, dominant colors, pixel counts)
set -u
NAME="$1"
ADB="/c/Users/Leonos/AppData/Local/Android/Sdk/platform-tools/adb.exe"
export MSYS_NO_PATHCONV=1
OUT=".freebuff/${NAME}.png"
timeout 40 "$ADB" shell screencap -p /data/local/tmp/t.png || { echo "capture failed"; exit 1; }
timeout 30 "$ADB" pull /data/local/tmp/t.png "$OUT" >/dev/null 2>&1 || { echo "pull failed"; exit 1; }
python - "$OUT" <<'EOF'
import sys
from PIL import Image
path = sys.argv[1]
im = Image.open(path).convert('RGB')
w, h = im.size
px = im.load()
print(f'{path}: {w}x{h}')

def count(pred, step=4):
    pts = [(x, y) for y in range(0, h, step) for x in range(0, w, step) if pred(px[x, y])]
    return pts

gold = count(lambda c: c[0] > 170 and 130 < c[1] < 210 and c[2] < 150)
red = count(lambda c: c[0] > 200 and c[1] < 110 and c[2] < 110)
cream = count(lambda c: c[0] > 225 and c[1] > 215 and c[2] > 195)
mid = len(gold) + len(red) + len(cream)
print(f'gold px{len(gold)*16} red px{len(red)*16} cream(text) px{len(cream)*16}')
if gold:
    xs = [p[0] for p in gold]; ys = [p[1] for p in gold]
    print(f'gold bbox x[{min(xs)}..{max(xs)}] y[{min(ys)}..{max(ys)}]')
small = im.resize((36, 64))
print('top colors:', [c for c in sorted(small.getcolors(36*64), reverse=True)[:4]])
print('very-dark bg fraction: %.1f%%' % (100.0*len(count(lambda c: sum(c) < 60, 8))*64/(w*h)))
EOF
