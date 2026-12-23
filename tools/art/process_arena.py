#!/usr/bin/env python3
"""Post-process, optimize, validate, and preview 720x1280 RGB arena backgrounds for Dwarfcraft."""

from __future__ import annotations

import argparse
import math
from pathlib import Path
from typing import List, Tuple

import numpy as np
from PIL import Image, ImageDraw, ImageOps

TARGET_W = 720
TARGET_H = 1280
MAX_ARENA_KB = 490.0


def _apply_hud_vignette(arr: np.ndarray, top_strength: float, bottom_strength: float) -> np.ndarray:
    """Optionally apply gentle top (0..320) and bottom (960..1280) darkening for HUD & button legibility."""
    out = arr.astype(np.float32)
    h = out.shape[0]
    y = np.arange(h, dtype=np.float32)[:, None, None]

    if top_strength > 0.0:
        # Smooth ramp from 1 - top_strength at y=0 to 1.0 at y=340
        t = np.clip(y / 340.0, 0.0, 1.0)
        smooth_t = t * t * (3.0 - 2.0 * t)
        top_mult = (1.0 - top_strength) + top_strength * smooth_t
        out *= top_mult

    if bottom_strength > 0.0:
        # Smooth ramp from 1.0 at y=940 down to 1 - bottom_strength at y=1280
        b = np.clip((y - 940.0) / 340.0, 0.0, 1.0)
        smooth_b = b * b * (3.0 - 2.0 * b)
        bot_mult = 1.0 - bottom_strength * smooth_b
        out *= bot_mult

    return np.clip(np.round(out), 0, 255).astype(np.uint8)


def _quantize_step(arr: np.ndarray, step: int) -> np.ndarray:
    if step <= 1:
        return arr
    q = np.clip(np.round(arr.astype(np.float32) / step) * step, 0, 255).astype(np.uint8)
    return q


def _psnr(a: np.ndarray, b: np.ndarray) -> float:
    mse = float(np.mean((a.astype(np.float32) - b.astype(np.float32)) ** 2))
    if mse <= 1e-9:
        return 99.0
    return 10.0 * math.log10((255.0 * 255.0) / mse)


def process_arena(
    src_path: Path,
    dst_path: Path,
    shift_y: int = 0,
    top_darken: float = 0.0,
    bottom_darken: float = 0.0,
    max_kb: float = MAX_ARENA_KB,
    centering_y: float = 0.5,
) -> dict:
    """Fit raw arena to 720x1280 RGB, optionally darken HUD bands, and optimize PNG size <= max_kb."""
    raw = Image.open(src_path).convert("RGB")
    fitted = ImageOps.fit(raw, (TARGET_W, TARGET_H), method=Image.Resampling.LANCZOS, centering=(0.5, centering_y))

    if shift_y != 0:
        # Shift vertically and clamp edge rows to keep 720x1280 cleanly
        arr_s = np.array(fitted)
        shifted = np.empty_like(arr_s)
        if shift_y > 0:
            shifted[:shift_y] = arr_s[0:1]
            shifted[shift_y:] = arr_s[:-shift_y]
        else:
            k = -shift_y
            shifted[:-k] = arr_s[k:]
            shifted[-k:] = arr_s[-1:]
        fitted = Image.fromarray(shifted, mode="RGB")

    base_arr = np.array(fitted)
    if top_darken > 0.0 or bottom_darken > 0.0:
        base_arr = _apply_hud_vignette(base_arr, top_darken, bottom_darken)

    dst_path.parent.mkdir(parents=True, exist_ok=True)

    # Try progressive subtle RGB step quantization (1, 4, 6, 8, 10, 12) until <= max_kb
    chosen_step = 1
    chosen_psnr = 99.0
    chosen_kb = 0.0
    for step in (1, 4, 6, 8, 10, 12, 16):
        cand = _quantize_step(base_arr, step)
        Image.fromarray(cand, mode="RGB").save(dst_path, format="PNG", optimize=True, compress_level=9)
        size_kb = dst_path.stat().st_size / 1024.0
        chosen_step = step
        chosen_psnr = _psnr(base_arr, cand)
        chosen_kb = size_kb
        if size_kb <= max_kb:
            break

    final_arr = np.array(Image.open(dst_path).convert("RGB"), dtype=np.float32)
    luma = 0.299 * final_arr[:, :, 0] + 0.587 * final_arr[:, :, 1] + 0.114 * final_arr[:, :, 2]
    info = {
        "path": str(dst_path),
        "size": (TARGET_W, TARGET_H),
        "kb": chosen_kb,
        "step": chosen_step,
        "psnr": chosen_psnr,
        "top_luma": float(luma[0:320].mean()),
        "mid_luma": float(luma[320:740].mean()),
        "floor_luma": float(luma[740:960].mean()),
        "bot_luma": float(luma[960:1280].mean()),
    }
    print(
        f"[ARENA] {dst_path.name}: {TARGET_W}x{TARGET_H} RGB, {chosen_kb:.1f} KB "
        f"(step={chosen_step}, PSNR={chosen_psnr:.2f} dB) | "
        f"luma top={info['top_luma']:.1f} mid={info['mid_luma']:.1f} "
        f"floor={info['floor_luma']:.1f} bot={info['bot_luma']:.1f}"
    )
    return info


def _assemble_dwarf(parts_dir: Path, head_id: str, torso_id: str, legs_id: str, flip_x: bool = False) -> Image.Image:
    canvas = Image.new("RGBA", (512, 512), (0, 0, 0, 0))
    for path in (
        parts_dir / f"legs/{legs_id}.png",
        parts_dir / f"torso/{torso_id}_torso.png",
        parts_dir / f"head/{head_id}.png",
        parts_dir / f"torso/{torso_id}_front_arm.png",
    ):
        canvas.alpha_composite(Image.open(path).convert("RGBA"))
    if flip_x:
        canvas = canvas.transpose(Image.Transpose.FLIP_LEFT_RIGHT)
    return canvas


def build_arena_preview(
    arena_paths: List[Path],
    parts_dir: Path,
    output: Path,
    tile_w: int = 192,
    quality: int = 75,
    draw_guides: bool = True,
) -> None:
    """Build compact <=768px wide JPEG comparing arenas side-by-side with 2 overlaid dwarves + HUD zones."""
    scale = tile_w / float(TARGET_W)
    tile_h = int(round(TARGET_H * scale))
    cols = len(arena_paths)
    sheet = Image.new("RGB", (cols * tile_w, tile_h), (24, 24, 30))

    # Two distinct colorful dwarves to check readability & floor alignment
    left_dwarf = _assemble_dwarf(parts_dir, "head_horned", "torso_blacksmith", "legs_iron_boots", flip_x=False)
    right_dwarf = _assemble_dwarf(parts_dir, "head_crown", "torso_brewer", "legs_kilt", flip_x=True)

    # Scale matches DuelScreen: DwarfView scale 0.62 -> 512 * 0.62 = 317 px; feet pivot at (256, 472) -> y_feet = 865
    dw_size = int(round(512 * 0.62))
    left_s = left_dwarf.resize((dw_size, dw_size), Image.Resampling.LANCZOS)
    right_s = right_dwarf.resize((dw_size, dw_size), Image.Resampling.LANCZOS)
    feet_offset_y = int(round(472 * 0.62))
    feet_y = 865
    left_cx, right_cx = 192, 528

    for idx, apath in enumerate(arena_paths):
        full = Image.open(apath).convert("RGBA")
        if full.size != (TARGET_W, TARGET_H):
            full = ImageOps.fit(full, (TARGET_W, TARGET_H), method=Image.Resampling.LANCZOS)

        overlay = Image.new("RGBA", (TARGET_W, TARGET_H), (0, 0, 0, 0))
        od = ImageDraw.Draw(overlay)

        # Ground shadows under both dwarves
        for cx in (left_cx, right_cx):
            od.ellipse([cx - 72, feet_y - 16, cx + 72, feet_y + 18], fill=(12, 8, 14, 130))

        # Subtle semi-transparent HUD & button zone indicators if requested
        if draw_guides:
            od.rectangle([12, 12, TARGET_W - 12, 260], fill=(16, 14, 24, 70), outline=(255, 220, 120, 140), width=2)
            od.rectangle([12, 990, TARGET_W - 12, TARGET_H - 12], fill=(16, 14, 24, 70), outline=(140, 210, 255, 140), width=2)
            # Floor band y=740..960 guides
            od.line([(0, 740), (TARGET_W, 740)], fill=(100, 255, 140, 170), width=2)
            od.line([(0, 865), (TARGET_W, 865)], fill=(255, 120, 100, 170), width=2)
            od.line([(0, 960), (TARGET_W, 960)], fill=(100, 255, 140, 170), width=2)

        full.alpha_composite(overlay)
        full.alpha_composite(left_s, (left_cx - dw_size // 2, feet_y - feet_offset_y))
        full.alpha_composite(right_s, (right_cx - dw_size // 2, feet_y - feet_offset_y))

        tile = full.convert("RGB").resize((tile_w, tile_h), Image.Resampling.LANCZOS)
        td = ImageDraw.Draw(tile)
        td.rectangle([0, 0, tile_w - 1, tile_h - 1], outline=(50, 56, 68), width=2)
        td.rectangle([4, 4, tile_w - 5, 22], fill=(18, 20, 26))
        td.text((8, 7), apath.stem, fill=(245, 245, 250))
        sheet.paste(tile, (idx * tile_w, 0))

    output.parent.mkdir(parents=True, exist_ok=True)
    sheet.save(output, format="JPEG", quality=quality, optimize=True)
    print(f"[PREVIEW] {output} ({sheet.size[0]}x{sheet.size[1]}, {output.stat().st_size / 1024.0:.1f} KB)")


def main() -> int:
    parser = argparse.ArgumentParser(description="Process and preview 720x1280 RGB Dwarfcraft arena backgrounds.")
    sub = parser.add_subparsers(dest="cmd", required=True)

    p_proc = sub.add_parser("process", help="Fit, optionally darken HUD bands, and optimize PNG <= 490 KB.")
    p_proc.add_argument("src", type=Path)
    p_proc.add_argument("dst", type=Path)
    p_proc.add_argument("--shift-y", type=int, default=0)
    p_proc.add_argument("--top-darken", type=float, default=0.0)
    p_proc.add_argument("--bottom-darken", type=float, default=0.0)
    p_proc.add_argument("--centering-y", type=float, default=0.5)
    p_proc.add_argument("--max-kb", type=float, default=MAX_ARENA_KB)

    p_prev = sub.add_parser("preview", help="Build compact JPEG preview sheet with overlaid dwarves.")
    p_prev.add_argument("arenas", nargs="+", type=Path)
    p_prev.add_argument("--parts-dir", type=Path, default=Path("assets/dwarves/parts"))
    p_prev.add_argument("--output", type=Path, default=Path("sandbox/art/arenas_preview.jpg"))
    p_prev.add_argument("--tile-w", type=int, default=192)
    p_prev.add_argument("--quality", type=int, default=75)
    p_prev.add_argument("--no-guides", action="store_true")

    args = parser.parse_args()
    if args.cmd == "process":
        process_arena(
            args.src,
            args.dst,
            shift_y=args.shift_y,
            top_darken=args.top_darken,
            bottom_darken=args.bottom_darken,
            max_kb=args.max_kb,
            centering_y=args.centering_y,
        )
    elif args.cmd == "preview":
        build_arena_preview(
            args.arenas,
            args.parts_dir,
            args.output,
            tile_w=args.tile_w,
            quality=args.quality,
            draw_guides=not args.no_guides,
        )
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
