#!/usr/bin/env python3
"""Verify alpha transparency, slice sprite sheets, resize backgrounds, and install into assets/image/."""
import json
from pathlib import Path
from PIL import Image

ROOT = Path(__file__).resolve().parent.parent
SCRATCH = Path(r"C:\Users\Administrator\.gemini\antigravity\brain\753375a8-f3d1-41f6-9049-d86af4d01b7c\scratch")
MANIFEST = SCRATCH / "slice_manifest.json"


def check_transparency(img: Image.Image, name: str):
    if img.mode != "RGBA":
        return False, f"{name}: mode is {img.mode}, not RGBA"
    w, h = img.size
    corners = [
        img.getpixel((2, 2)),
        img.getpixel((w - 3, 2)),
        img.getpixel((2, h - 3)),
        img.getpixel((w - 3, h - 3)),
    ]
    bad_corners = [c for c in corners if c[3] > 20]
    if bad_corners:
        return False, f"{name}: corners opaque alpha={ [c[3] for c in corners] }"
    # Count transparent pixels across sampled grid
    step = max(1, w // 64)
    total = 0
    trans = 0
    for y in range(0, h, step):
        for x in range(0, w, step):
            total += 1
            if img.getpixel((x, y))[3] <= 16:
                trans += 1
    ratio = trans / max(1, total)
    if ratio < 0.08:
        return False, f"{name}: transparent pixel ratio too low ({ratio:.2%})"
    return True, f"alpha OK ({ratio:.1%})"


def trim_alpha(cell: Image.Image, thresh: int = 8) -> Image.Image:
    alpha = cell.getchannel("A")
    # Zero out near-transparent fringe noise
    bbox = alpha.point(lambda a: 255 if a > thresh else 0).getbbox()
    if not bbox:
        return cell
    return cell.crop(bbox)


def fit_icon(trimmed: Image.Image, target: int = 256, pad_ratio: float = 0.08) -> Image.Image:
    canvas = Image.new("RGBA", (target, target), (0, 0, 0, 0))
    usable = int(target * (1.0 - 2 * pad_ratio))
    tw, th = trimmed.size
    if tw == 0 or th == 0:
        return canvas
    scale = min(usable / tw, usable / th)
    nw = max(1, int(round(tw * scale)))
    nh = max(1, int(round(th * scale)))
    resized = trimmed.resize((nw, nh), Image.Resampling.LANCZOS)
    ox = (target - nw) // 2
    oy = (target - nh) // 2
    canvas.paste(resized, (ox, oy), resized)
    return canvas


def fit_prop(trimmed: Image.Image, max_dim: int = 384) -> Image.Image:
    tw, th = trimmed.size
    if tw == 0 or th == 0:
        return trimmed
    scale = min(1.0, max_dim / max(tw, th))
    nw = max(1, int(round(tw * scale)))
    nh = max(1, int(round(th * scale)))
    if nw == tw and nh == th:
        return trimmed
    return trimmed.resize((nw, nh), Image.Resampling.LANCZOS)


def main():
    manifest = json.loads(MANIFEST.read_text(encoding="utf-8"))
    failed = []
    ok_count = 0

    for sid, entry in manifest.items():
        raw_path = Path(entry["raw"])
        if not raw_path.is_file():
            failed.append(f"{sid}: missing raw file {raw_path}")
            continue

        img = Image.open(raw_path)
        kind = entry["kind"]

        if kind == "bg":
            out_path = ROOT / entry["out"]
            out_path.parent.mkdir(parents=True, exist_ok=True)
            # Resize 9:16 backgrounds to 720x1280 for fast mobile loading
            bg = img.convert("RGB").resize((720, 1280), Image.Resampling.LANCZOS)
            bg.save(out_path, format="PNG", optimize=True)
            ok_count += 1
            print(f"[BG] {sid} -> {entry['out']} (720x1280)")
            continue

        img = img.convert("RGBA")
        ok, msg = check_transparency(img, sid)
        if not ok:
            failed.append(msg)
            print(f"[FAIL-ALPHA] {msg}")
            continue

        w, h = img.size
        cols, rows = entry["cols"], entry["rows"]
        cw = w / cols
        ch = h / rows

        for c in entry["cells"]:
            r_idx, c_idx = c["row"], c["col"]
            x0 = int(round(c_idx * cw))
            y0 = int(round(r_idx * ch))
            x1 = int(round((c_idx + 1) * cw))
            y1 = int(round((r_idx + 1) * ch))
            cell = img.crop((x0, y0, x1, y1))
            trimmed = trim_alpha(cell)

            if kind == "icon":
                final_img = fit_icon(trimmed, 256, 0.08)
            elif kind == "prop":
                final_img = fit_prop(trimmed, 384)
            else:  # ui_kit
                final_img = fit_prop(trimmed, 512)

            out_path = ROOT / c["out"]
            out_path.parent.mkdir(parents=True, exist_ok=True)
            final_img.save(out_path, format="PNG", optimize=True)
            ok_count += 1

        print(f"[SHEET] {sid}: {len(entry['cells'])} cells sliced ({msg})")

    print(f"\nDone: {ok_count} assets written, {len(failed)} failed sheets.")
    if failed:
        for f in failed:
            print("  FAILED:", f)
        raise SystemExit(1)


if __name__ == "__main__":
    main()
