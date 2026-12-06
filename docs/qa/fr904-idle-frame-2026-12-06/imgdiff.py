"""Pixel diff of two PNGs: count of differing pixels, max channel delta, bounding box, and a mask PNG."""
import sys
from PIL import Image, ImageChops
a = Image.open(sys.argv[1]).convert("RGB"); b = Image.open(sys.argv[2]).convert("RGB")
diff = ImageChops.difference(a, b)
px = diff.load(); w, h = diff.size
count = 0; mx = 0; box = None
for y in range(h):
    for x in range(w):
        r, g, bl = px[x, y]
        m = max(r, g, bl)
        if m:
            count += 1; mx = max(mx, m)
            box = (min(box[0], x), min(box[1], y), max(box[2], x), max(box[3], y)) if box else (x, y, x, y)
print(f"differing_pixels={count} of {w*h} max_channel_delta={mx}/255 bbox={box}")
if len(sys.argv) > 3 and count:
    diff.point(lambda v: 255 if v else 0).save(sys.argv[3])
