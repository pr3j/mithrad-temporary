# One-shot icon generation from public/mithrad.png (transparent logo).
# Produces every size Mithrad needs and replaces the old dark/light icon pair.
from PIL import Image
import os

SRC = "public/mithrad.png"
im = Image.open(SRC)

# Normalize: true RGBA, trimmed transparent margins, square canvas.
im = im.convert("RGBA")
bbox = im.getbbox()
if bbox:
    im = im.crop(bbox)
side = max(im.size)
square = Image.new("RGBA", (side, side), (0, 0, 0, 0))
square.paste(im, ((side - im.width) // 2, (side - im.height) // 2))
im = square

def save(img, path, size):
    out = img.resize((size, size), Image.LANCZOS)
    os.makedirs(os.path.dirname(path), exist_ok=True)
    if path.endswith(".ico"):
        # Windows icons: 256 is the largest PNG-compressed layer inside .ico.
        out.save(path, sizes=[(16, 16), (24, 24), (32, 32), (48, 48), (64, 64), (128, 128), (256, 256)])
    else:
        out.save(path)
    print("wrote", path, size)

# ── src-tauri/icons (bundled app + tray icons) ────────────────────────────
for size, name in [(32, "32x32.png"), (192, "192x192.png"), (512, "512x512.png"),
                   (512, "icon.png"), (256, "icon-dark.png"), (256, "icon-light.png"),
                   (32, "tray-32.png"), (44, "tray-44.png")]:
    save(im, f"src-tauri/icons/{name}", size)
save(im, "src-tauri/icons/icon.ico", 256)

# .icns generation via Pillow's ICNS writer (macOS bundle icon).
save(im, "src-tauri/icons/icon.icns", 512)

# ── public/ (webview favicons + logo the UI references) ───────────────────
for size, name in [(16, "16x16.png"), (32, "32x32.png"), (96, "96x96.png"),
                   (192, "192x192.png"), (512, "512x512.png"),
                   (180, "apple-touch-icon.png"),
                   (192, "web-app-manifest-192x192.png"),
                   (512, "web-app-manifest-512x512.png"),
                   (512, "icon.png"), (256, "icon-dark.png"), (256, "icon-light.png")]:
    save(im, f"public/{name}", size)

print("done")
