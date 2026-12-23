#!/usr/bin/env python3
"""Render a compact contact sheet in sandbox/art/ to visually verify a 4-layer dwarf set.

Shows:
  Row 1: legs, torso, head, front_arm on a checkerboard (verifying clean cutout & no fringe)
  Row 2: assembled neutral pose + rig markers, strike swing (-30 deg arm, +12 deg head),
         guard pose (+35 deg arm, -8 deg head), taunt pose (+25 deg arm, -22 deg head).
"""

from __future__ import annotations

import argparse
from pathlib import Path
from typing import Dict, Optional, Tuple

from PIL import Image, ImageDraw

from rig_spec import CANVAS_HEIGHT, CANVAS_WIDTH, JOINTS, LAYER_ORDER


def _checkerboard(w: int, h: int, cell: int = 16) -> Image.Image:
    bg = Image.new("RGBA", (w, h), (226, 230, 236, 255))
    d = ImageDraw.Draw(bg)
    for y in range(0, h, cell):
        for x in range(0, w, cell):
            if ((x // cell) + (y // cell)) % 2 == 1:
                d.rectangle([x, y, x + cell - 1, y + cell - 1], fill=(200, 206, 214, 255))
    return bg


def _rotate_around(img: Image.Image, pivot: Tuple[int, int], angle_deg: float) -> Image.Image:
    """Rotate 512x512 RGBA sprite around pivot (PIL angle: positive = counter-clockwise)."""
    if abs(angle_deg) < 1e-3:
        return img
    return img.rotate(angle_deg, resample=Image.Resampling.BICUBIC, center=pivot, expand=False)


def _load_arena_tile(arena_path: Optional[Path]) -> Optional[Image.Image]:
    if arena_path is None or not arena_path.exists():
        return None
    arena = Image.open(arena_path).convert("RGBA")
    aw, ah = arena.size
    # Crop the playable middle-lower tavern wall + wood ring band where fighters stand (y ~ 340..980 on 720x1280)
    y0 = int(ah * 0.30)
    y1 = min(ah, y0 + aw)
    crop = arena.crop((0, y0, aw, y1))
    return crop.resize((CANVAS_WIDTH, CANVAS_HEIGHT), Image.Resampling.LANCZOS)


def _compose_pose(
    layers: Dict[str, Image.Image],
    head_deg: float = 0.0,
    arm_deg: float = 0.0,
    draw_markers: bool = False,
    bg_tile: Optional[Image.Image] = None,
) -> Image.Image:
    canvas = bg_tile.copy() if bg_tile is not None else _checkerboard(CANVAS_WIDTH, CANVAS_HEIGHT, cell=16)
    canvas.alpha_composite(layers["legs"])
    canvas.alpha_composite(layers["torso"])
    canvas.alpha_composite(_rotate_around(layers["head"], JOINTS["neck"], head_deg))
    canvas.alpha_composite(_rotate_around(layers["front_arm"], JOINTS["shoulder"], arm_deg))

    if draw_markers:
        d = ImageDraw.Draw(canvas)
        fy = JOINTS["feet"][1]
        d.line([(0, fy), (CANVAS_WIDTH, fy)], fill=(220, 40, 40, 180), width=2)
        for name, (jx, jy) in JOINTS.items():
            d.ellipse([jx - 7, jy - 7, jx + 7, jy + 7], fill=(255, 255, 255, 220), outline=(220, 30, 30, 255), width=2)
            d.line([(jx - 11, jy), (jx + 11, jy)], fill=(220, 30, 30, 255), width=2)
            d.line([(jx, jy - 11), (jx, jy + 11)], fill=(220, 30, 30, 255), width=2)
    return canvas


def build_contact_sheet(dwarf_dir: Path, output: Path, tile_size: int = 192, quality: int = 75) -> None:
    layers: Dict[str, Image.Image] = {}
    for name in LAYER_ORDER:
        layers[name] = Image.open(dwarf_dir / f"{name}.png").convert("RGBA")

    cols, rows = 4, 2
    sheet = Image.new("RGBA", (cols * tile_size, rows * tile_size), (32, 36, 44, 255))
    draw = ImageDraw.Draw(sheet)

    # Row 0: individual layers on checkerboard
    for i, name in enumerate(LAYER_ORDER):
        tile = _checkerboard(CANVAS_WIDTH, CANVAS_HEIGHT, cell=24)
        tile.alpha_composite(layers[name])
        tile_s = tile.resize((tile_size, tile_size), Image.Resampling.LANCZOS)
        sheet.paste(tile_s, (i * tile_size, 0))
        draw.rectangle([i * tile_size, 0, (i + 1) * tile_size - 1, tile_size - 1], outline=(50, 56, 68, 255), width=2)
        draw.rectangle([i * tile_size + 4, 4, i * tile_size + 110, 22], fill=(24, 28, 36, 210))
        draw.text((i * tile_size + 8, 7), f"Z{i}: {name}", fill=(245, 245, 250, 255))

    # Row 1: assembled neutral + animated joint-stress poses (+/-30 deg)
    poses = [
        ("Assembled + Joints", 0.0, 0.0, True),
        ("Strike (arm +32, head -10)", -10.0, 32.0, False),
        ("Guard (arm -32, head +8)", 8.0, -32.0, False),
        ("Taunt (arm -20, head +24)", 24.0, -20.0, False),
    ]
    for i, (label, h_deg, a_deg, markers) in enumerate(poses):
        pose = _compose_pose(layers, head_deg=h_deg, arm_deg=a_deg, draw_markers=markers)
        pose_s = pose.resize((tile_size, tile_size), Image.Resampling.LANCZOS)
        sheet.paste(pose_s, (i * tile_size, tile_size))
        draw.rectangle(
            [i * tile_size, tile_size, (i + 1) * tile_size - 1, 2 * tile_size - 1],
            outline=(50, 56, 68, 255),
            width=2,
        )
        draw.rectangle([i * tile_size + 4, tile_size + 4, i * tile_size + 186, tile_size + 22], fill=(24, 28, 36, 210))
        draw.text((i * tile_size + 8, tile_size + 7), label, fill=(245, 245, 250, 255))

    output.parent.mkdir(parents=True, exist_ok=True)
    sheet.convert("RGB").save(output, format="JPEG", quality=quality, optimize=True)
    print(f"Wrote contact sheet: {output} ({sheet.size[0]}x{sheet.size[1]}, {output.stat().st_size / 1024.0:.1f} KB)")


def build_parts_preview(
    items: list[tuple[str, Path]],
    ref_dir: Path,
    slot: str,
    output: Path,
    tile_size: int = 192,
    quality: int = 75,
    bg_tile: Optional[Image.Image] = None,
) -> None:
    """Build compact <=768px wide JPEG preview: Row 0 = isolated parts on bg/checkerboard, Row 1 = assembled on ref_dwarf."""
    ref_layers = {n: Image.open(ref_dir / f"{n}.png").convert("RGBA") for n in LAYER_ORDER}
    cols = max(1, len(items))
    rows = 2
    sheet = Image.new("RGBA", (cols * tile_size, rows * tile_size), (32, 36, 44, 255))
    draw = ImageDraw.Draw(sheet)

    for i, (label, path) in enumerate(items):
        img = Image.open(path).convert("RGBA")
        tile = bg_tile.copy() if bg_tile is not None else _checkerboard(CANVAS_WIDTH, CANVAS_HEIGHT, cell=24)
        tile.alpha_composite(img)
        tile_s = tile.resize((tile_size, tile_size), Image.Resampling.LANCZOS)
        sheet.paste(tile_s, (i * tile_size, 0))
        draw.rectangle([i * tile_size, 0, (i + 1) * tile_size - 1, tile_size - 1], outline=(50, 56, 68, 255), width=2)
        draw.rectangle([i * tile_size + 4, 4, i * tile_size + tile_size - 6, 22], fill=(24, 28, 36, 210))
        draw.text((i * tile_size + 8, 7), label, fill=(245, 245, 250, 255))

        combo = dict(ref_layers)
        combo[slot] = img
        pose = _compose_pose(combo, draw_markers=True, bg_tile=bg_tile)
        pose_s = pose.resize((tile_size, tile_size), Image.Resampling.LANCZOS)
        sheet.paste(pose_s, (i * tile_size, tile_size))
        draw.rectangle([i * tile_size, tile_size, (i + 1) * tile_size - 1, 2 * tile_size - 1], outline=(50, 56, 68, 255), width=2)
        draw.rectangle([i * tile_size + 4, tile_size + 4, i * tile_size + tile_size - 6, tile_size + 22], fill=(24, 28, 36, 210))
        draw.text((i * tile_size + 8, tile_size + 7), f"on ref ({slot})", fill=(245, 245, 250, 255))

    output.parent.mkdir(parents=True, exist_ok=True)
    sheet.convert("RGB").save(output, format="JPEG", quality=quality, optimize=True)
    print(f"Wrote parts preview: {output} ({sheet.size[0]}x{sheet.size[1]}, {output.stat().st_size / 1024.0:.1f} KB)")


def build_combo_sheet(
    parts_dir: Path,
    combos: list[tuple[str, str, str, str]],
    output: Path,
    tile_size: int = 192,
    quality: int = 75,
    bg_tile: Optional[Image.Image] = None,
) -> None:
    """Build compact <=4-column x 2-row sheet: Row 0 = neutral + markers, Row 1 = action pose for each combo."""
    cols = len(combos)
    rows = 2
    sheet = Image.new("RGBA", (cols * tile_size, rows * tile_size), (32, 36, 44, 255))
    draw = ImageDraw.Draw(sheet)
    stress = [
        ("Strike", -10.0, 32.0),
        ("Guard", 8.0, -32.0),
        ("Taunt", 24.0, -20.0),
        ("Strike", -10.0, 32.0),
    ]

    for i, (label, h_id, t_id, l_id) in enumerate(combos):
        layers = {
            "legs": Image.open(parts_dir / f"legs/{l_id}.png").convert("RGBA"),
            "torso": Image.open(parts_dir / f"torso/{t_id}_torso.png").convert("RGBA"),
            "head": Image.open(parts_dir / f"head/{h_id}.png").convert("RGBA"),
            "front_arm": Image.open(parts_dir / f"torso/{t_id}_front_arm.png").convert("RGBA"),
        }
        p0 = _compose_pose(layers, draw_markers=True, bg_tile=bg_tile).resize((tile_size, tile_size), Image.Resampling.LANCZOS)
        sheet.paste(p0, (i * tile_size, 0))
        draw.rectangle([i * tile_size, 0, (i + 1) * tile_size - 1, tile_size - 1], outline=(50, 56, 68, 255), width=2)
        draw.rectangle([i * tile_size + 4, 4, i * tile_size + tile_size - 6, 22], fill=(24, 28, 36, 210))
        draw.text((i * tile_size + 8, 7), label, fill=(245, 245, 250, 255))

        s_label, hd, ad = stress[i % len(stress)]
        p1 = _compose_pose(layers, head_deg=hd, arm_deg=ad, draw_markers=False, bg_tile=bg_tile).resize((tile_size, tile_size), Image.Resampling.LANCZOS)
        sheet.paste(p1, (i * tile_size, tile_size))
        draw.rectangle([i * tile_size, tile_size, (i + 1) * tile_size - 1, 2 * tile_size - 1], outline=(50, 56, 68, 255), width=2)
        draw.rectangle([i * tile_size + 4, tile_size + 4, i * tile_size + tile_size - 6, tile_size + 22], fill=(24, 28, 36, 210))
        draw.text((i * tile_size + 8, tile_size + 7), f"{s_label} pose", fill=(245, 245, 250, 255))

    output.parent.mkdir(parents=True, exist_ok=True)
    sheet.convert("RGB").save(output, format="JPEG", quality=quality, optimize=True)
    print(f"Wrote combo sheet: {output} ({sheet.size[0]}x{sheet.size[1]}, {output.stat().st_size / 1024.0:.1f} KB)")


def main() -> int:
    parser = argparse.ArgumentParser(description="Build compact visual verification contact sheet for 4-layer dwarf.")
    parser.add_argument("--dwarf-dir", type=Path, default=Path("assets/dwarves/ref_dwarf"))
    parser.add_argument("--output", type=Path, default=Path("sandbox/art/ref_preview_sheet.jpg"))
    parser.add_argument("--tile-size", type=int, default=192)
    parser.add_argument("--quality", type=int, default=75)
    parser.add_argument("--arena", type=Path, default=None, help="Optional arena PNG background (e.g. assets/arenas/tavern_arena.png)")
    parser.add_argument("--slot-preview", choices=["head", "legs", "torso", "front_arm"], default=None)
    parser.add_argument("--parts", nargs="*", type=Path, default=[])
    parser.add_argument("--stage2-combos", type=Path, default=None, help="Parts dir to render 3 Stage 2 combos")
    parser.add_argument("--stage5b-combos", type=Path, default=None, help="Parts dir to render 4 Stage 5B expansion combos")
    args = parser.parse_args()

    bg_tile = _load_arena_tile(args.arena)

    if args.stage5b_combos is not None:
        combos = [
            ("Miner+Bruiser+Spring", "head_miner", "torso_berserker", "legs_spring_boots"),
            ("Crown+Skald+Kilt", "head_crown", "torso_skald", "legs_kilt"),
            ("Miner+Skald+Kilt", "head_miner", "torso_skald", "legs_kilt"),
            ("Crown+Bruiser+Spring", "head_crown", "torso_berserker", "legs_spring_boots"),
        ]
        build_combo_sheet(args.stage5b_combos, combos, args.output, tile_size=args.tile_size, quality=args.quality, bg_tile=bg_tile)
    elif args.stage2_combos is not None:
        combos = [
            ("Bucket+Smith+Boots", "head_bucket", "torso_blacksmith", "legs_iron_boots"),
            ("Bard+Brewer+Slip", "head_bard", "torso_brewer", "legs_slippers"),
            ("Horned+Bouncer+Peg", "head_horned", "torso_bouncer", "legs_pegleg"),
        ]
        build_combo_sheet(args.stage2_combos, combos, args.output, tile_size=args.tile_size, quality=args.quality, bg_tile=bg_tile)
    elif args.slot_preview is not None:
        items = [(p.stem, p) for p in args.parts]
        build_parts_preview(items, args.dwarf_dir, args.slot_preview, args.output, tile_size=args.tile_size, quality=args.quality, bg_tile=bg_tile)
    else:
        build_contact_sheet(args.dwarf_dir, args.output, args.tile_size, args.quality)
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
