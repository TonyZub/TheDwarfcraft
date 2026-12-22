#!/usr/bin/env python3
"""Validate Dwarfcraft 2D sprites and 4-layer dwarf sets (DEC-001/002/004).

Checks:
  - Dimensions (exact 512x512 px by default)
  - Format (PNG, RGBA)
  - Web budget file size (KB per layer and total per dwarf)
  - Alpha cleanliness (no dust 1<=a<=16, bounded anti-alias band, no bright white fringe)
  - Non-empty bounding box and safe margin from canvas edges (no clipping)
  - 4-layer rig anchor coverage & pixel overlap at joints (waist, neck, shoulder)

Exit code: 0 if all checks pass, 1 if any check fails.
"""

from __future__ import annotations

import argparse
import sys
from dataclasses import dataclass, field
from pathlib import Path
from typing import Dict, List, Optional, Tuple

import numpy as np
from PIL import Image

from rig_spec import (
    CANVAS_HEIGHT,
    CANVAS_WIDTH,
    FEET_GROUND_TOLERANCE_PX,
    JOINTS,
    LAYER_ORDER,
    LAYER_SPECS,
    MAX_ALPHA_DUST_RATIO,
    MAX_BRIGHT_FRINGE_RATIO,
    MAX_DWARF_TOTAL_KB,
    MAX_LAYER_SIZE_KB,
    MAX_SEMI_ALPHA_RATIO,
    MIN_CANVAS_MARGIN_PX,
    MIN_JOINT_OVERLAP_PX,
    WARN_LAYER_SIZE_KB,
)


@dataclass
class SpriteReport:
    path: Path
    size: Tuple[int, int]
    mode: str
    size_kb: float
    bbox: Optional[Tuple[int, int, int, int]]
    opaque_pixels: int
    dust_ratio: float
    semi_ratio: float
    bright_fringe_ratio: float
    errors: List[str] = field(default_factory=list)
    warnings: List[str] = field(default_factory=list)


def _dilate_once(mask: np.ndarray) -> np.ndarray:
    out = mask.copy()
    out[1:, :] |= mask[:-1, :]
    out[:-1, :] |= mask[1:, :]
    out[:, 1:] |= mask[:, :-1]
    out[:, :-1] |= mask[:, 1:]
    return out


def validate_single_sprite(
    path: Path,
    expected_size: Tuple[int, int] = (CANVAS_WIDTH, CANVAS_HEIGHT),
    max_kb: float = MAX_LAYER_SIZE_KB,
    warn_kb: float = WARN_LAYER_SIZE_KB,
    require_transparency: bool = True,
    margin_px: int = MIN_CANVAS_MARGIN_PX,
) -> Tuple[SpriteReport, Optional[np.ndarray]]:
    """Validate one PNG sprite and return (report, alpha_array)."""
    if not path.exists():
        rep = SpriteReport(path, (0, 0), "MISSING", 0.0, None, 0, 0.0, 0.0, 0.0, errors=[f"File not found: {path}"])
        return rep, None

    size_kb = path.stat().st_size / 1024.0
    img = Image.open(path)
    img_format = img.format
    mode = img.mode
    size = img.size

    errors: List[str] = []
    warnings: List[str] = []

    if img_format != "PNG":
        errors.append(f"Expected PNG format, got {img_format}")
    if size != expected_size:
        errors.append(f"Expected size {expected_size[0]}x{expected_size[1]}, got {size[0]}x{size[1]}")
    if mode != "RGBA":
        errors.append(f"Expected RGBA mode, got {mode}")

    if size_kb > max_kb:
        errors.append(f"File size {size_kb:.1f} KB exceeds Web budget limit {max_kb:.1f} KB")
    elif size_kb > warn_kb:
        warnings.append(f"File size {size_kb:.1f} KB exceeds soft warning threshold {warn_kb:.1f} KB")

    rgba = np.array(img.convert("RGBA"), dtype=np.uint8)
    rgb = rgba[:, :, :3].astype(np.float32)
    alpha = rgba[:, :, 3]

    nonzero_mask = alpha > 0
    opaque_pixels = int(np.sum(nonzero_mask))
    if opaque_pixels == 0:
        errors.append("Image is completely transparent (empty)")
        rep = SpriteReport(path, size, mode, size_kb, None, 0, 0.0, 0.0, 0.0, errors, warnings)
        return rep, alpha

    ys, xs = np.where(nonzero_mask)
    bbox = (int(xs.min()), int(ys.min()), int(xs.max()), int(ys.max()))

    dust_pixels = int(np.sum((alpha >= 1) & (alpha <= 16)))
    semi_pixels = int(np.sum((alpha >= 1) & (alpha <= 254)))
    dust_ratio = dust_pixels / opaque_pixels
    semi_ratio = semi_pixels / opaque_pixels

    # Bright neutral fringe on exterior semi-transparent boundary
    transparent = alpha == 0
    outer_edge = _dilate_once(transparent) & nonzero_mask
    luma = 0.299 * rgb[:, :, 0] + 0.587 * rgb[:, :, 1] + 0.114 * rgb[:, :, 2]
    sat = np.max(rgb, axis=2) - np.min(rgb, axis=2)
    bright_fringe_pixels = int(np.sum(outer_edge & (alpha <= 215) & (luma >= 200.0) & (sat <= 35.0)))
    outer_edge_count = max(1, int(np.sum(outer_edge)))
    bright_fringe_ratio = bright_fringe_pixels / outer_edge_count

    if require_transparency:
        if not np.any(transparent):
            errors.append("Sprite has no transparent background pixels (missing alpha cutout)")
        if dust_ratio > MAX_ALPHA_DUST_RATIO:
            errors.append(
                f"Alpha dust detected: {dust_pixels} px ({dust_ratio * 100:.2f}% > {MAX_ALPHA_DUST_RATIO * 100:.2f}%)"
            )
        if semi_ratio > MAX_SEMI_ALPHA_RATIO:
            errors.append(
                f"Too many semi-transparent pixels: {semi_ratio * 100:.2f}% > {MAX_SEMI_ALPHA_RATIO * 100:.2f}%"
            )
        if bright_fringe_ratio > MAX_BRIGHT_FRINGE_RATIO:
            errors.append(
                f"Bright white fringe on outer outline: {bright_fringe_pixels}/{outer_edge_count} edge px "
                f"({bright_fringe_ratio * 100:.2f}% > {MAX_BRIGHT_FRINGE_RATIO * 100:.2f}%)"
            )

        x0, y0, x1, y1 = bbox
        if x0 < margin_px or y0 < margin_px or x1 > size[0] - 1 - margin_px or y1 > size[1] - 1 - margin_px:
            errors.append(
                f"Sprite clips canvas safe margin ({margin_px}px): bbox={bbox} on {size[0]}x{size[1]}"
            )

    rep = SpriteReport(
        path=path,
        size=size,
        mode=mode,
        size_kb=size_kb,
        bbox=bbox,
        opaque_pixels=opaque_pixels,
        dust_ratio=dust_ratio,
        semi_ratio=semi_ratio,
        bright_fringe_ratio=bright_fringe_ratio,
        errors=errors,
        warnings=warnings,
    )
    return rep, alpha


def _has_coverage_near(alpha: np.ndarray, point: Tuple[int, int], radius: int = 16) -> int:
    h, w = alpha.shape
    px, py = point
    y0, y1 = max(0, py - radius), min(h, py + radius + 1)
    x0, x1 = max(0, px - radius), min(w, px + radius + 1)
    patch = alpha[y0:y1, x0:x1]
    return int(np.sum(patch >= 200))


def validate_dwarf_dir(dwarf_dir: Path) -> Tuple[bool, List[str]]:
    """Validate all 4 required layers and joint alignment/overlap for a dwarf set."""
    messages: List[str] = []
    ok = True
    alphas: Dict[str, np.ndarray] = {}
    reports: Dict[str, SpriteReport] = {}
    total_kb = 0.0

    messages.append(f"=== Validating 4-layer dwarf set: {dwarf_dir} ===")
    for layer_name in LAYER_ORDER:
        spec = LAYER_SPECS[layer_name]
        layer_path = dwarf_dir / spec.filename
        rep, alpha = validate_single_sprite(layer_path, require_transparency=True)
        reports[layer_name] = rep
        total_kb += rep.size_kb
        if alpha is not None:
            alphas[layer_name] = alpha

        status = "PASS" if not rep.errors else "FAIL"
        messages.append(
            f"  [{status}] {spec.filename:<14} {rep.size[0]}x{rep.size[1]} {rep.mode:<4} "
            f"{rep.size_kb:6.1f} KB  bbox={rep.bbox}  "
            f"semi={rep.semi_ratio*100:4.1f}% dust={rep.dust_ratio*100:4.2f}% fringe={rep.bright_fringe_ratio*100:4.2f}%"
        )
        for w in rep.warnings:
            messages.append(f"         WARN: {w}")
        for e in rep.errors:
            messages.append(f"         ERR : {e}")
            ok = False

    if total_kb > MAX_DWARF_TOTAL_KB:
        messages.append(f"  [FAIL] Total 4-layer size {total_kb:.1f} KB exceeds limit {MAX_DWARF_TOTAL_KB:.1f} KB")
        ok = False
    else:
        messages.append(f"  [PASS] Total 4-layer size: {total_kb:.1f} KB / {MAX_DWARF_TOTAL_KB:.1f} KB budget")

    if len(alphas) < len(LAYER_ORDER):
        return False, messages

    # Rig anchor & overlap checks
    rig_errors: List[str] = []
    feet = JOINTS["feet"]
    waist = JOINTS["waist"]
    neck = JOINTS["neck"]
    shoulder = JOINTS["shoulder"]

    legs_bbox = reports["legs"].bbox
    torso_bbox = reports["torso"].bbox
    head_bbox = reports["head"].bbox

    if legs_bbox is not None:
        if abs(legs_bbox[3] - feet[1]) > FEET_GROUND_TOLERANCE_PX:
            rig_errors.append(
                f"legs.png bottom y={legs_bbox[3]} deviates from feet.y={feet[1]} by >{FEET_GROUND_TOLERANCE_PX}px"
            )
        if legs_bbox[1] > waist[1] - 6:
            rig_errors.append(f"legs.png top y={legs_bbox[1]} does not overlap above waist.y={waist[1]} (-6px)")

    if torso_bbox is not None:
        if torso_bbox[3] < waist[1] + 6:
            rig_errors.append(f"torso.png bottom y={torso_bbox[3]} does not overlap below waist.y={waist[1]} (+6px)")
        if torso_bbox[1] > neck[1] - 4:
            rig_errors.append(f"torso.png top y={torso_bbox[1]} does not reach neck.y={neck[1]} (-4px)")

    if head_bbox is not None:
        if head_bbox[3] < neck[1] + 8:
            rig_errors.append(f"head.png bottom y={head_bbox[3]} does not overlap below neck.y={neck[1]} (+8px)")
        if head_bbox[1] >= neck[1] - 60:
            rig_errors.append(f"head.png top y={head_bbox[1]} is too low relative to neck.y={neck[1]}")

    # Check pixel presence at joint pivots
    for layer_name, joint_name in (("legs", "waist"), ("torso", "waist"), ("torso", "neck"), ("torso", "shoulder"), ("head", "neck"), ("front_arm", "shoulder")):
        cov = _has_coverage_near(alphas[layer_name], JOINTS[joint_name], radius=20)
        if cov < 40:
            rig_errors.append(
                f"{layer_name}.png has insufficient solid coverage near {joint_name}={JOINTS[joint_name]} ({cov} px < 40)"
            )

    # Check pairwise solid overlap between adjacent layers
    pairs = [
        ("legs", "torso", "waist"),
        ("torso", "head", "neck"),
        ("torso", "front_arm", "shoulder"),
    ]
    for a_name, b_name, joint_name in pairs:
        overlap_px = int(np.sum((alphas[a_name] >= 200) & (alphas[b_name] >= 200)))
        if overlap_px < MIN_JOINT_OVERLAP_PX:
            rig_errors.append(
                f"Low overlap between {a_name} and {b_name} at {joint_name}: {overlap_px} px < {MIN_JOINT_OVERLAP_PX} px"
            )
        else:
            messages.append(f"  [PASS] Joint overlap {a_name} & {b_name} ({joint_name}): {overlap_px} px")

    for e in rig_errors:
        messages.append(f"  [FAIL] RIG: {e}")
        ok = False

    return ok, messages


def main() -> int:
    parser = argparse.ArgumentParser(description="Validate Dwarfcraft sprites against DEC-001/002/004 specs.")
    parser.add_argument("files", nargs="*", type=Path, help="Individual PNG files to validate")
    parser.add_argument("--mannequin", type=Path, default=None, help="Validate a base mannequin template PNG")
    parser.add_argument("--dwarf-dir", type=Path, action="append", default=[], help="Validate a 4-layer dwarf directory")
    args = parser.parse_args()

    if not args.files and not args.mannequin and not args.dwarf_dir:
        # Default project validation targets
        default_mannequin = Path("assets/dwarves/base_mannequin.png")
        default_ref = Path("assets/dwarves/ref_dwarf")
        if default_mannequin.exists():
            args.mannequin = default_mannequin
        if default_ref.exists():
            args.dwarf_dir.append(default_ref)

    all_ok = True

    if args.mannequin is not None:
        rep, _ = validate_single_sprite(
            args.mannequin,
            max_kb=250.0,
            warn_kb=180.0,
            require_transparency=False,
        )
        status = "PASS" if not rep.errors else "FAIL"
        print(f"=== Mannequin template: {args.mannequin} ===")
        print(f"  [{status}] {rep.path.name} {rep.size[0]}x{rep.size[1]} {rep.mode} {rep.size_kb:.1f} KB")
        for w in rep.warnings:
            print(f"         WARN: {w}")
        for e in rep.errors:
            print(f"         ERR : {e}")
            all_ok = False

    for f in args.files:
        rep, _ = validate_single_sprite(f, require_transparency=True)
        status = "PASS" if not rep.errors else "FAIL"
        print(
            f"[{status}] {f} {rep.size[0]}x{rep.size[1]} {rep.mode} {rep.size_kb:.1f} KB "
            f"bbox={rep.bbox} semi={rep.semi_ratio*100:.1f}% dust={rep.dust_ratio*100:.2f}% fringe={rep.bright_fringe_ratio*100:.2f}%"
        )
        for w in rep.warnings:
            print(f"  WARN: {w}")
        for e in rep.errors:
            print(f"  ERR : {e}")
            all_ok = False

    for d in args.dwarf_dir:
        ok, msgs = validate_dwarf_dir(d)
        for m in msgs:
            print(m)
        if not ok:
            all_ok = False

    print("RESULT:", "PASS" if all_ok else "FAIL")
    return 0 if all_ok else 1


if __name__ == "__main__":
    raise SystemExit(main())
