#!/usr/bin/env python3
"""Generate the Dwarfcraft 512x512 reference mannequin template (DEC-002).

Produces:
  - assets/dwarves/base_mannequin.png : annotated engineering template with 4 layer
    silhouettes, overlap zones, 64px grid, facing indicator, and exact joint markers.
  - Optional --clean-guide <path>     : clean unannotated silhouette guide for
    image generation (compact reference under 512x512 / <150 KB).
"""

from __future__ import annotations

import argparse
from pathlib import Path
from typing import Tuple

from PIL import Image, ImageDraw

from rig_spec import CANVAS_HEIGHT, CANVAS_WIDTH, JOINTS


OUTLINE = (20, 18, 24, 255)
OUTLINE_W = 6


def _draw_capsule(
    draw: ImageDraw.ImageDraw,
    p0: Tuple[int, int],
    p1: Tuple[int, int],
    radius: int,
    fill: Tuple[int, int, int, int],
    outline: Tuple[int, int, int, int] = OUTLINE,
    outline_w: int = OUTLINE_W,
) -> None:
    """Draw a rounded thick limb/segment connecting p0 and p1."""
    # Outline pass
    draw.line([p0, p1], fill=outline, width=radius * 2 + outline_w * 2)
    for px, py in (p0, p1):
        r = radius + outline_w
        draw.ellipse([px - r, py - r, px + r, py + r], fill=outline)
    # Fill pass
    draw.line([p0, p1], fill=fill, width=radius * 2)
    for px, py in (p0, p1):
        r = radius
        draw.ellipse([px - r, py - r, px + r, py + r], fill=fill)


def _draw_layer_silhouettes(img: Image.Image, annotated: bool) -> None:
    fx, fy = JOINTS["feet"]
    wx, wy = JOINTS["waist"]
    nx, ny = JOINTS["neck"]
    sx, sy = JOINTS["shoulder"]

    # 1. LEGS layer (cool steel-blue)
    legs_layer = Image.new("RGBA", img.size, (0, 0, 0, 0))
    d = ImageDraw.Draw(legs_layer)
    legs_fill = (82, 134, 198, 225) if annotated else (110, 150, 195, 255)
    # Pelvis/hips overlap above waist (y = wy - 18 .. wy + 24)
    d.rounded_rectangle([wx - 68, wy - 18, wx + 68, wy + 34], radius=24, fill=legs_fill, outline=OUTLINE, width=OUTLINE_W)
    # Back leg (left) + boot facing right
    d.rounded_rectangle([wx - 66, wy + 12, wx - 14, fy - 14], radius=16, fill=legs_fill, outline=OUTLINE, width=OUTLINE_W)
    d.rounded_rectangle([wx - 72, fy - 34, wx + 4, fy], radius=14, fill=(62, 102, 156, 235), outline=OUTLINE, width=OUTLINE_W)
    # Front leg (right) + boot facing right
    d.rounded_rectangle([wx + 6, wy + 12, wx + 58, fy - 14], radius=16, fill=legs_fill, outline=OUTLINE, width=OUTLINE_W)
    d.rounded_rectangle([wx + 2, fy - 34, wx + 82, fy], radius=14, fill=(62, 102, 156, 235), outline=OUTLINE, width=OUTLINE_W)
    img.alpha_composite(legs_layer)

    # 2. TORSO layer (emerald green)
    torso_layer = Image.new("RGBA", img.size, (0, 0, 0, 0))
    d = ImageDraw.Draw(torso_layer)
    torso_fill = (76, 174, 118, 225) if annotated else (95, 170, 120, 255)
    # Barrel dwarf chest overlapping waist downwards (+20px) and neck upwards (-16px)
    d.rounded_rectangle([wx - 86, ny - 16, wx + 86, wy + 20], radius=48, fill=torso_fill, outline=OUTLINE, width=OUTLINE_W)
    # Belt band near waist
    d.rounded_rectangle([wx - 82, wy - 18, wx + 82, wy + 12], radius=10, fill=(138, 96, 56, 235), outline=OUTLINE, width=4)
    d.rounded_rectangle([wx - 16, wy - 20, wx + 24, wy + 14], radius=6, fill=(235, 192, 74, 240), outline=OUTLINE, width=4)
    img.alpha_composite(torso_layer)

    # 3. HEAD layer (warm amber/gold, with beard overlap + helmet silhouette facing +X)
    head_layer = Image.new("RGBA", img.size, (0, 0, 0, 0))
    d = ImageDraw.Draw(head_layer)
    head_fill = (242, 186, 84, 230) if annotated else (238, 188, 128, 255)
    helmet_fill = (165, 174, 190, 235)
    beard_fill = (196, 106, 48, 235)

    # Helmet/headgear zone (y ~ 72..148; bare head crown ~ y=104)
    d.chord([nx - 76, ny - 156, nx + 76, ny - 40], start=180, end=360, fill=helmet_fill, outline=OUTLINE, width=OUTLINE_W)
    d.rounded_rectangle([nx - 82, ny - 104, nx + 84, ny - 80], radius=10, fill=(135, 145, 162, 240), outline=OUTLINE, width=OUTLINE_W)
    # Face/head ellipse overlapping neck (crown around y=104)
    d.ellipse([nx - 66, ny - 92, nx + 74, ny + 26], fill=head_fill, outline=OUTLINE, width=OUTLINE_W)
    # Facing +X features: eye and big dwarf nose
    d.ellipse([nx + 24, ny - 60, nx + 42, ny - 38], fill=OUTLINE)
    d.ellipse([nx + 42, ny - 46, nx + 84, ny - 12], fill=(248, 170, 124, 245), outline=OUTLINE, width=OUTLINE_W)
    # Beard overlapping collar/torso down to ny + 56
    d.polygon(
        [
            (nx - 52, ny - 16),
            (nx + 76, ny - 14),
            (nx + 64, ny + 44),
            (nx + 10, ny + 62),
            (nx - 42, ny + 42),
        ],
        fill=beard_fill,
        outline=OUTLINE,
    )
    # Re-stroke beard contour for crisp thick outline
    beard_pts = [
        (nx - 52, ny - 16),
        (nx + 76, ny - 14),
        (nx + 64, ny + 44),
        (nx + 10, ny + 62),
        (nx - 42, ny + 42),
        (nx - 52, ny - 16),
    ]
    d.line(beard_pts, fill=OUTLINE, width=OUTLINE_W, joint="curve")
    img.alpha_composite(head_layer)

    # 4. FRONT ARM layer (terracotta coral, shoulder pivot at sx, sy)
    arm_layer = Image.new("RGBA", img.size, (0, 0, 0, 0))
    d = ImageDraw.Draw(arm_layer)
    arm_fill = (224, 96, 86, 210) if annotated else (210, 108, 92, 255)
    elbow = (sx + 48, sy + 54)
    hand = (sx + 124, sy + 42)
    _draw_capsule(d, (sx, sy), elbow, radius=24, fill=arm_fill)
    _draw_capsule(d, elbow, hand, radius=22, fill=arm_fill)
    # Shoulder pauldron overlap disc (radius 30 around shoulder pivot for +/-30 deg rotation)
    d.ellipse([sx - 30, sy - 30, sx + 30, sy + 30], fill=(205, 76, 68, 220), outline=OUTLINE, width=OUTLINE_W)
    # Simple weapon handle + axe head zone in hand
    d.line([(hand[0] - 8, hand[1] + 46), (hand[0] + 24, hand[1] - 78)], fill=(120, 78, 44, 240), width=14)
    d.line([(hand[0] - 8, hand[1] + 46), (hand[0] + 24, hand[1] - 78)], fill=OUTLINE, width=4)
    axe_poly = [
        (hand[0] + 10, hand[1] - 68),
        (hand[0] + 74, hand[1] - 92),
        (hand[0] + 84, hand[1] - 42),
        (hand[0] + 64, hand[1] - 12),
        (hand[0] + 14, hand[1] - 34),
    ]
    d.polygon(axe_poly, fill=(182, 192, 208, 230), outline=OUTLINE)
    d.line(axe_poly + [axe_poly[0]], fill=OUTLINE, width=OUTLINE_W, joint="curve")
    # Fist over handle
    d.ellipse([hand[0] - 20, hand[1] - 18, hand[0] + 20, hand[1] + 18], fill=(242, 182, 134, 240), outline=OUTLINE, width=OUTLINE_W)
    img.alpha_composite(arm_layer)


def _draw_annotations(img: Image.Image) -> None:
    overlay = Image.new("RGBA", img.size, (0, 0, 0, 0))
    d = ImageDraw.Draw(overlay)

    # 64px engineering grid
    for x in range(0, CANVAS_WIDTH, 64):
        color = (120, 130, 145, 70) if x != 256 else (60, 140, 220, 140)
        d.line([(x, 0), (x, CANVAS_HEIGHT)], fill=color, width=1 if x != 256 else 2)
    for y in range(0, CANVAS_HEIGHT, 64):
        d.line([(0, y), (CANVAS_WIDTH, y)], fill=(120, 130, 145, 70), width=1)

    # Ground line (feet.y)
    fx, fy = JOINTS["feet"]
    d.line([(16, fy), (CANVAS_WIDTH - 16, fy)], fill=(220, 60, 60, 200), width=2)

    # Safe margin frame (4px) and UI guide boxes (headgear top zone + weapon right zone)
    d.rectangle([4, 4, CANVAS_WIDTH - 5, CANVAS_HEIGHT - 5], outline=(160, 160, 170, 140), width=1)
    d.rectangle([140, 16, 372, 96], outline=(215, 130, 10, 140), width=1)
    d.text((146, 20), "HEADGEAR / HORNS ZONE (y 16..96)", fill=(175, 100, 10, 220))
    d.rectangle([372, 160, 504, 420], outline=(190, 30, 180, 120), width=1)
    d.text((376, 164), "WEAPON ZONE", fill=(160, 30, 150, 210))
    d.text((376, 178), "x 372..504", fill=(160, 30, 150, 210))

    # Facing arrow (+X)
    d.line([(388, 34), (476, 34)], fill=(30, 30, 38, 230), width=4)
    d.polygon([(476, 24), (496, 34), (476, 44)], fill=(30, 30, 38, 230))
    d.text((388, 14), "FACING +X", fill=(30, 30, 38, 255))

    # Footer & layer legend (clean bottom-left margin below feet line)
    d.text((10, 478), "DWARFCRAFT 512x512 RIG (DEC-002)", fill=(24, 24, 32, 255))
    d.text((10, 492), "Z: 0 Legs | 1 Torso | 2 Head | 3 FrontArm", fill=(55, 60, 72, 255))

    # Joint crosshairs & labels
    joint_colors = {
        "feet": (220, 40, 40, 255),
        "waist": (20, 150, 75, 255),
        "neck": (215, 130, 10, 255),
        "shoulder": (190, 30, 180, 255),
    }
    label_offsets = {
        "feet": (14, 6),
        "waist": (106, -8),
        "neck": (96, -8),
        "shoulder": (-190, -10),
    }

    for name, (jx, jy) in JOINTS.items():
        col = joint_colors[name]
        # White halo + colored crosshair
        d.ellipse([jx - 11, jy - 11, jx + 11, jy + 11], fill=(255, 255, 255, 230), outline=col, width=3)
        d.line([(jx - 16, jy), (jx + 16, jy)], fill=col, width=2)
        d.line([(jx, jy - 16), (jx, jy + 16)], fill=col, width=2)

        ox, oy = label_offsets[name]
        tx, ty = jx + ox, jy + oy
        label = f"{name} ({jx},{jy})"
        # Leader line if offset is far
        if abs(ox) > 25:
            lx = tx + 118 if ox < 0 else tx - 4
            d.line([(jx, jy), (lx, ty + 6)], fill=col, width=2)
        # Backing pill
        bbox = d.textbbox((tx, ty), label)
        d.rectangle([bbox[0] - 4, bbox[1] - 2, bbox[2] + 4, bbox[3] + 2], fill=(255, 255, 255, 225), outline=col, width=1)
        d.text((tx, ty), label, fill=(20, 20, 26, 255))

    img.alpha_composite(overlay)


def build_mannequin(output: Path, clean_guide: Path | None = None) -> None:
    # Annotated engineering template (light neutral backdrop for high readability in docs/Godot)
    base = Image.new("RGBA", (CANVAS_WIDTH, CANVAS_HEIGHT), (244, 245, 248, 255))
    _draw_layer_silhouettes(base, annotated=True)
    _draw_annotations(base)
    output.parent.mkdir(parents=True, exist_ok=True)
    base.save(output, format="PNG", optimize=True)
    print(f"Wrote mannequin template: {output} ({output.stat().st_size / 1024.0:.1f} KB)")

    if clean_guide is not None:
        guide = Image.new("RGBA", (CANVAS_WIDTH, CANVAS_HEIGHT), (255, 255, 255, 255))
        _draw_layer_silhouettes(guide, annotated=False)
        clean_guide.parent.mkdir(parents=True, exist_ok=True)
        guide.save(clean_guide, format="PNG", optimize=True)
        print(f"Wrote clean silhouette guide: {clean_guide} ({clean_guide.stat().st_size / 1024.0:.1f} KB)")


def main() -> int:
    parser = argparse.ArgumentParser(description="Build Dwarfcraft 512x512 base mannequin PNG.")
    parser.add_argument(
        "--output",
        type=Path,
        default=Path("assets/dwarves/base_mannequin.png"),
        help="Output path for annotated mannequin PNG",
    )
    parser.add_argument(
        "--clean-guide",
        type=Path,
        default=None,
        help="Optional output path for clean unannotated silhouette guide (e.g. sandbox/art/mannequin_guide.png)",
    )
    args = parser.parse_args()
    build_mannequin(args.output, args.clean_guide)
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
