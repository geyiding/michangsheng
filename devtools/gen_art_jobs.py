#!/usr/bin/env python3
"""Parse docs/美术风格与提示词.md and generate ddmai_gen.py batch jobs + slice manifest."""
import json
import re
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
ART_DOC = ROOT / "docs" / "美术风格与提示词.md"
SCRATCH = Path(r"C:\Users\Administrator\.gemini\antigravity\brain\753375a8-f3d1-41f6-9049-d86af4d01b7c\scratch")
RAW_DIR = SCRATCH / "art_raw"

STYLE_BIBLE = (
    "Cozy Chinese xianxia alchemy game art. Hand-painted flat gouache illustration with soft gradients "
    "and subtle rice-paper grain, thin warm dark-brown ink outlines (#3A281E) of even weight, "
    "warm muted palette: rice-paper cream (#F6F0E4), lacquer red-brown wood (#7A3422), "
    "verdigris bronze green (#3F7D6B), cinnabar red (#AA3428), soft gold (#E2B866), pale jade (#CFE3D2). "
    "Soft warm light from the upper left, shadows are darker shades of the same hue (never grey or black). "
    "Cute but refined proportions, calm and healing mood."
)

TRANSPARENT_TAIL = (
    "True transparent alpha background (RGBA PNG, alpha = 0), NO checkerboard pattern, "
    "NO gray-and-white transparency grid, NO solid white or colored background, "
    "NO grid lines, NO dividing boxes, NO borders, NO frames around cells, "
    "NO drop shadow, NO cast shadow, NO text, NO numbers, NO letters, NO watermark, "
    "NO outer glow or aura (glow is added in-engine)."
)


def to_transparent_prompt(prompt: str) -> str:
    p = prompt.replace("[Style Bible block]", STYLE_BIBLE)
    p = p.replace("with even white margins on all four sides", "with even empty transparent margins on all four sides")
    # Remove the trailing white-background block and replace with strict RGBA transparent tail
    idx = p.find("no grid lines,")
    if idx != -1:
        p = p[:idx].rstrip() + " " + TRANSPARENT_TAIL
    else:
        p = p.rstrip() + " " + TRANSPARENT_TAIL
    return p


def main():
    text = ART_DOC.read_text(encoding="utf-8")
    lines = text.splitlines()

    jobs = []
    manifest = {}

    # Parse §3 sprite sheets (#### H1.., P1.., U1.., C1.., S1..S3)
    i = 0
    while i < len(lines):
        m = re.match(r"^####\s+([A-Z]\d+)\s+·\s+(.+)$", lines[i])
        if m:
            sheet_id = m.group(1)
            title = m.group(2)
            is_3x2 = "3×2" in title or "3:2" in title
            cols, rows = (3, 2) if is_3x2 else (3, 3)
            size = "1536x1024" if is_3x2 else "1024x1024"

            # Find ```text block
            j = i + 1
            while j < len(lines) and not lines[j].startswith("```"):
                j += 1
            prompt_lines = []
            j += 1
            while j < len(lines) and not lines[j].startswith("```"):
                prompt_lines.append(lines[j])
                j += 1
            raw_prompt = "\n".join(prompt_lines).strip()

            # Find mapping table
            cells = []
            k = j + 1
            while k < len(lines) and not lines[k].startswith("#### ") and not lines[k].startswith("## "):
                row_m = re.match(r"^\|\s*第(\d+)行第(\d+)格\s*\|[^|]+\|[^|]+\|\s*`([^`]+)`\s*\|", lines[k])
                if row_m:
                    r_idx = int(row_m.group(1)) - 1
                    c_idx = int(row_m.group(2)) - 1
                    out_rel = row_m.group(3)
                    cells.append({"row": r_idx, "col": c_idx, "out": out_rel})
                k += 1

            raw_path = str(RAW_DIR / f"{sheet_id}.png")
            jobs.append({
                "id": sheet_id,
                "model": "gpt-image-2.6",
                "size": size,
                "quality": "high",
                "output_format": "png",
                "prompt": to_transparent_prompt(raw_prompt),
                "out": raw_path,
                "skip_existing": True,
            })
            manifest[sheet_id] = {
                "raw": raw_path,
                "cols": cols,
                "rows": rows,
                "kind": "prop" if sheet_id.startswith("S") else "icon",
                "cells": cells,
            }
            i = k
            continue

        # Parse §4 full backgrounds
        bg_m = re.match(r"^###\s+B(\d)\s+·\s+.+`([^`]+)`", lines[i])
        if bg_m:
            bg_num = bg_m.group(1)
            bg_file = bg_m.group(2)
            j = i + 1
            while j < len(lines) and not lines[j].startswith("```"):
                j += 1
            p1 = []
            j += 1
            while j < len(lines) and not lines[j].startswith("```"):
                p1.append(lines[j])
                j += 1
            base_bg_prompt = "\n".join(p1).strip().replace("[Style Bible block]", STYLE_BIBLE)

            if bg_num == "1":
                # Check variant block for bg_room_empty.png
                k = j + 1
                while k < len(lines) and not lines[k].startswith("```"):
                    k += 1
                p2 = []
                k += 1
                while k < len(lines) and not lines[k].startswith("```"):
                    p2.append(lines[k])
                    k += 1
                empty_prompt = base_bg_prompt + "\n" + "\n".join(p2).strip()
                raw_bg = str(RAW_DIR / "bg_room_empty.png")
                jobs.append({
                    "id": "B1_empty",
                    "model": "gpt-image-2.6",
                    "size": "1024x1536",
                    "quality": "high",
                    "output_format": "png",
                    "prompt": empty_prompt,
                    "out": raw_bg,
                    "skip_existing": True,
                })
                manifest["B1_empty"] = {
                    "raw": raw_bg,
                    "kind": "bg",
                    "out": "assets/image/bg/bg_room_empty.png",
                }
                i = k
                continue
            else:
                raw_bg = str(RAW_DIR / bg_file)
                jobs.append({
                    "id": f"B{bg_num}",
                    "model": "gpt-image-2.6",
                    "size": "1024x1536",
                    "quality": "high",
                    "output_format": "png",
                    "prompt": base_bg_prompt,
                    "out": raw_bg,
                    "skip_existing": True,
                })
                manifest[f"B{bg_num}"] = {
                    "raw": raw_bg,
                    "kind": "bg",
                    "out": f"assets/image/bg/{bg_file}",
                }
                i = j + 1
                continue
        i += 1

    # Add UI Nine-Slice Kit (3x2, 1536x1024, true transparent background)
    ui_kit_prompt = (
        f"{STYLE_BIBLE} A 3:2 sprite sheet of 6 separate game UI frame and button components laid out in a strict "
        "3-column by 2-row arrangement, designed for nine-slice UI scaling (straight stretchable edges, ornate corners). "
        "Row 1, left to right: "
        "(1) a large square rice-paper modal panel frame (#F6F0E4 center) bordered by dark red-brown lacquered wood (#7A3422) with thin soft gold corner cloud motifs (#E2B866); "
        "(2) a small square warm cream inventory slot tile (#ECE2CE center) with a neat thin red-brown wood border and subtle inner bevel; "
        "(3) a highlighted square inventory slot tile with a bright golden border (#E2B866) and glowing gold corner accents. "
        "Row 2, left to right: "
        "(1) a horizontal wide header plaque ribbon banner in lacquer red-brown wood (#7A3422) with gold edge trim and cream inner band (completely blank inside); "
        "(2) a horizontal rounded rectangular primary action button in vibrant cinnabar red (#AA3428) with top highlight, gold trim border, and dark wood bottom thickness (completely blank inside); "
        "(3) a horizontal rounded rectangular secondary action button in warm rice-paper cream (#F6F0E4) with a lacquer red-brown wood border and subtle bottom bevel (completely blank inside). "
        "Each UI piece is isolated and centered in its cell filling 76-82% of the cell with clear empty transparent margins around it, no overlap. "
        f"{TRANSPARENT_TAIL}"
    )
    ui_kit_raw = str(RAW_DIR / "UI_KIT.png")
    jobs.append({
        "id": "UI_KIT",
        "model": "gpt-image-2.6",
        "size": "1536x1024",
        "quality": "high",
        "output_format": "png",
        "prompt": ui_kit_prompt,
        "out": ui_kit_raw,
        "skip_existing": True,
    })
    manifest["UI_KIT"] = {
        "raw": ui_kit_raw,
        "cols": 3,
        "rows": 2,
        "kind": "ui_kit",
        "cells": [
            {"row": 0, "col": 0, "out": "assets/image/ui_kit/panel.png"},
            {"row": 0, "col": 1, "out": "assets/image/ui_kit/cell.png"},
            {"row": 0, "col": 2, "out": "assets/image/ui_kit/cell_sel.png"},
            {"row": 1, "col": 0, "out": "assets/image/ui_kit/pill_bar.png"},
            {"row": 1, "col": 1, "out": "assets/image/ui_kit/btn_primary.png"},
            {"row": 1, "col": 2, "out": "assets/image/ui_kit/btn_secondary.png"},
        ],
    }

    SCRATCH.mkdir(parents=True, exist_ok=True)
    RAW_DIR.mkdir(parents=True, exist_ok=True)
    jobs_file = SCRATCH / "art_jobs.json"
    manifest_file = SCRATCH / "slice_manifest.json"
    jobs_file.write_text(json.dumps(jobs, ensure_ascii=False, indent=2), encoding="utf-8")
    manifest_file.write_text(json.dumps(manifest, ensure_ascii=False, indent=2), encoding="utf-8")
    print(f"Generated {len(jobs)} art jobs -> {jobs_file}")
    print(f"Generated {len(manifest)} manifest entries -> {manifest_file}")


if __name__ == "__main__":
    main()
