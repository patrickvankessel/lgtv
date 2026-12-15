#!/usr/bin/env python3
from PIL import Image
import sys
p = sys.argv[1] if len(sys.argv) > 1 else '/root/lgtv/staging/tests/shots/bt-latest.png'
im = Image.open(p).convert('L').resize((240, 135))
px = list(im.getdata())
e = 0
n = 0
for i in range(len(px) - 1):
    if (i + 1) % 240:
        e += abs(px[i] - px[i + 1])
        n += 1
print(round(e / n, 2))
