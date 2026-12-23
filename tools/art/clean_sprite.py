#!/usr/bin/env python3
"""Post-processing utility for Dwarfcraft 2D cartoon sprites (Style A, DEC-001).

Removes solid background (white or chroma-key) using flood-fill from image borders,
decontaminates bright fringe/halo along dark outlines, strips alpha dust and tiny
disconnected speckles, optionally places/scales the sprite onto a 512x512 canvas,
and saves an optimized RGBA PNG.
"""

from __future__ import annotations

import argparse
from collections import deque
from pathlib import Path
from typing import Tuple

import numpy as np
from PIL import Image


def _estimate_bg_color(rgb: np.ndarray, sample: int = 8) -> np.ndarray:
    """Estimate background RGB from the four corners of the image."""
    h, w, _ = rgb.shape
    s = max(1, min(sample, h // 4, w // 4))
    corners = np.concatenate(
        [
            rgb[:s, :s].reshape(-1, 3),
            rgb[:s, w - s :].reshape(-1, 3),
            rgb[h - s :, :s].reshape(-1, 3),
            rgb[h - s :, w - s :].reshape(-1, 3),
        ],
        axis=0,
    )
    return np.median(corners, axis=0)


def _flood_fill_background(
    rgb: np.ndarray,
    bg_color: np.ndarray,
    tolerance: float,
    alpha: np.ndarray | None = None,
) -> np.ndarray:
    """Return boolean mask of exterior pixels connected to borders within tolerance."""
    h, w, _ = rgb.shape
    diff = np.linalg.norm(rgb.astype(np.float32) - bg_color.astype(np.float32), axis=2)
    is_bg_candidate = diff <= tolerance
    if alpha is not None:
        is_bg_candidate = is_bg_candidate | (alpha <= 16)

    visited = np.zeros((h, w), dtype=bool)
    queue: deque[Tuple[int, int]] = deque()

    for x in range(w):
        if is_bg_candidate[0, x] and not visited[0, x]:
            visited[0, x] = True
            queue.append((0, x))
        if is_bg_candidate[h - 1, x] and not visited[h - 1, x]:
            visited[h - 1, x] = True
            queue.append((h - 1, x))
    for y in range(h):
        if is_bg_candidate[y, 0] and not visited[y, 0]:
            visited[y, 0] = True
            queue.append((y, 0))
        if is_bg_candidate[y, w - 1] and not visited[y, w - 1]:
            visited[y, w - 1] = True
            queue.append((y, w - 1))

    while queue:
        cy, cx = queue.popleft()
        for ny, nx in ((cy - 1, cx), (cy + 1, cx), (cy, cx - 1), (cy, cx + 1)):
            if 0 <= ny < h and 0 <= nx < w and not visited[ny, nx] and is_bg_candidate[ny, nx]:
                visited[ny, nx] = True
                queue.append((ny, nx))

    return visited


def _remove_small_components(mask: np.ndarray, min_pixels: int) -> np.ndarray:
    """Remove disconnected foreground speckles smaller than min_pixels."""
    h, w = mask.shape
    visited = np.zeros((h, w), dtype=bool)
    keep = np.zeros((h, w), dtype=bool)

    for y in range(h):
        for x in range(w):
            if not mask[y, x] or visited[y, x]:
                continue
            comp = []
            q: deque[Tuple[int, int]] = deque([(y, x)])
            visited[y, x] = True
            while q:
                cy, cx = q.popleft()
                comp.append((cy, cx))
                for ny in range(max(0, cy - 1), min(h, cy + 2)):
                    for nx in range(max(0, cx - 1), min(w, cx + 2)):
                        if mask[ny, nx] and not visited[ny, nx]:
                            visited[ny, nx] = True
                            q.append((ny, nx))
            if len(comp) >= min_pixels:
                for cy, cx in comp:
                    keep[cy, cx] = True
    return keep


def _dilate_once(mask: np.ndarray) -> np.ndarray:
    """4-connected 1-pixel binary dilation."""
    h, w = mask.shape
    out = mask.copy()
    out[1:, :] |= mask[:-1, :]
    out[:-1, :] |= mask[1:, :]
    out[:, 1:] |= mask[:, :-1]
    out[:, :-1] |= mask[:, 1:]
    return out


INK_OUTLINE_RGB = np.array([22.0, 18.0, 24.0], dtype=np.float32)  # Style A dark ink (#161218)


def hard_defringe_ink(
    img: Image.Image,
    ink_rgb: np.ndarray = INK_OUTLINE_RGB,
    passes: int = 2,
) -> Image.Image:
    """Eliminate any bright/white alpha halo along Style A dark-ink sprite edges.

    1. Strips bleached neutral outer 1px rim pixels (bright residuals from #FFFFFF bg).
    2. Replaces RGB of all boundary semi-transparent pixels (0 < alpha < 255) that are
       lighter than the dark ink outline with ink_rgb, keeping smooth anti-aliased alpha
       so sprites blend cleanly over dark backgrounds (e.g., tavern_arena.png).
    3. Removes alpha dust (<= 24) and zeros RGB on fully transparent pixels.
    """
    rgba = np.array(img.convert("RGBA"), dtype=np.uint8)
    rgb = rgba[:, :, :3].astype(np.float32)
    alpha = rgba[:, :, 3].astype(np.float32)

    for _ in range(max(1, passes)):
        transparent = alpha == 0.0
        edge1 = _dilate_once(transparent) & (alpha > 0.0)
        luma = 0.299 * rgb[:, :, 0] + 0.587 * rgb[:, :, 1] + 0.114 * rgb[:, :, 2]
        sat = np.max(rgb, axis=2) - np.min(rgb, axis=2)

        # Remove very bright bleached semi-transparent fringe completely
        very_bright_semi = edge1 & (alpha < 255.0) & (luma >= 185.0) & (sat <= 40.0)
        alpha[very_bright_semi] = 0.0

        # Bleached opaque 1px rim pixels sitting right against transparency (e.g. hole borders):
        # if very white -> strip; if mid-light gray -> recolor to dark ink with softened alpha.
        transparent = alpha == 0.0
        edge1 = _dilate_once(transparent) & (alpha > 0.0)
        bleached_opaque_hi = edge1 & (alpha == 255.0) & (luma >= 195.0) & (sat <= 35.0)
        alpha[bleached_opaque_hi] = 0.0

        bleached_opaque_mid = edge1 & (alpha == 255.0) & (luma >= 115.0) & (luma < 195.0) & (sat <= 35.0)
        if np.any(bleached_opaque_mid):
            rgb[bleached_opaque_mid] = ink_rgb
            # Soften alpha proportionally so contour stays crisp without thickening
            t = np.clip((195.0 - luma[bleached_opaque_mid]) / 80.0, 0.35, 1.0)
            alpha[bleached_opaque_mid] = np.round(t * 255.0)

    # Final pass: recolor ALL remaining semi-transparent boundary pixels (edge1 + edge2)
    # whose luminance exceeds dark ink so ZERO white/gray halo can survive over dark backgrounds.
    transparent = alpha == 0.0
    edge1 = _dilate_once(transparent) & (alpha > 0.0)
    edge2 = _dilate_once(edge1) & (alpha > 0.0)
    border_band = edge1 | edge2

    luma = 0.299 * rgb[:, :, 0] + 0.587 * rgb[:, :, 1] + 0.114 * rgb[:, :, 2]
    sat = np.max(rgb, axis=2) - np.min(rgb, axis=2)

    semi_bright = border_band & (alpha > 0.0) & (alpha < 255.0) & (luma >= 60.0)
    if np.any(semi_bright):
        rgb[semi_bright] = ink_rgb

    # Any lingering opaque bright neutral 1px rim next to transparency -> clamp to ink
    rim_bright = edge1 & (alpha == 255.0) & (luma >= 115.0) & (sat <= 35.0)
    if np.any(rim_bright):
        rgb[rim_bright] = ink_rgb

    # Clean alpha dust and zero RGB on fully transparent pixels
    alpha[alpha <= 24.0] = 0.0
    rgb[alpha == 0.0] = 0.0

    out = np.dstack([np.round(rgb).astype(np.uint8), np.round(alpha).astype(np.uint8)])
    return Image.fromarray(out, mode="RGBA")


def clean_rgba(
    img: Image.Image,
    bg_mode: str = "auto",
    tolerance: float = 42.0,
    feather: float = 28.0,
    min_component: int = 80,
    defringe_passes: int = 2,
    strip_interior_bg: bool = False,
) -> Image.Image:
    """Extract clean RGBA sprite with dark-outline fringe decontamination."""
    rgba = np.array(img.convert("RGBA"), dtype=np.uint8)
    rgb = rgba[:, :, :3].astype(np.float32)
    alpha = rgba[:, :, 3].astype(np.float32)

    if bg_mode == "white":
        bg_color = np.array([255.0, 255.0, 255.0], dtype=np.float32)
    elif bg_mode == "magenta":
        bg_color = np.array([255.0, 0.0, 255.0], dtype=np.float32)
    elif bg_mode == "green":
        bg_color = np.array([0.0, 255.0, 0.0], dtype=np.float32)
    else:
        bg_color = _estimate_bg_color(rgb)

    exterior_bg = _flood_fill_background(rgb, bg_color, tolerance, alpha)
    alpha[exterior_bg] = 0.0

    if strip_interior_bg:
        diff_all = np.linalg.norm(rgb - bg_color, axis=2)
        alpha[diff_all <= tolerance * 0.7] = 0.0

    # Soft anti-aliased transition only on pixels directly adjacent to exterior background.
    if feather > 0:
        border_band = _dilate_once(exterior_bg) & (~exterior_bg)
        border_band_2 = _dilate_once(border_band) & (~exterior_bg)
        diff = np.linalg.norm(rgb - bg_color, axis=2)
        bg_dist_hi = tolerance + feather
        soft_mask = border_band_2 & (diff < bg_dist_hi) & (alpha > 0)
        if np.any(soft_mask):
            # Map distance [tolerance .. tolerance+feather] -> alpha [0 .. 255]
            t = np.clip((diff[soft_mask] - tolerance) / max(1.0, feather), 0.0, 1.0)
            new_a = np.minimum(alpha[soft_mask], t * 255.0)
            alpha[soft_mask] = new_a

            # Decontaminate background color from semi-transparent edge pixels:
            # C_obs = a * C_fg + (1 - a) * C_bg  =>  C_fg = (C_obs - (1 - a) * C_bg) / a
            a_norm = np.clip(new_a / 255.0, 0.05, 1.0)[:, None]
            unmixed = (rgb[soft_mask] - (1.0 - a_norm) * bg_color[None, :]) / a_norm
            rgb[soft_mask] = np.clip(unmixed, 0.0, 255.0)

    # Extra defringe passes for bright white halo along outer boundary (Style A black outlines).
    for _ in range(defringe_passes):
        transparent = alpha <= 20.0
        edge = _dilate_once(transparent) & (~transparent)
        luma = 0.299 * rgb[:, :, 0] + 0.587 * rgb[:, :, 1] + 0.114 * rgb[:, :, 2]
        sat = np.max(rgb, axis=2) - np.min(rgb, axis=2)
        bright_fringe = edge & (luma > 185.0) & (sat < 35.0) & (alpha < 245.0)
        alpha[bright_fringe] = 0.0
        # Darken remaining semi-transparent bright outer edge pixels toward outline ink.
        edge_semi = edge & (alpha > 0.0) & (alpha < 235.0) & (luma > 160.0) & (sat < 40.0)
        if np.any(edge_semi):
            rgb[edge_semi] = np.minimum(rgb[edge_semi], 45.0)

    # Hard threshold alpha dust and near-opaque pixels for crisp cartoon look.
    alpha[alpha <= 20.0] = 0.0
    alpha[alpha >= 238.0] = 255.0

    # Remove tiny disconnected speckles.
    fg_mask = alpha > 0.0
    if min_component > 1:
        keep_mask = _remove_small_components(fg_mask, min_component)
        alpha[~keep_mask] = 0.0

    # Zero RGB on fully transparent pixels for better PNG compression.
    fully_transparent = alpha == 0.0
    rgb[fully_transparent] = 0.0

    out = np.dstack([np.round(rgb).astype(np.uint8), np.round(alpha).astype(np.uint8)])
    return hard_defringe_ink(Image.fromarray(out, mode="RGBA"), passes=max(1, defringe_passes))


def place_on_canvas(
    img: Image.Image,
    canvas_size: int,
    anchor_x: int,
    anchor_y: int,
    target_height: int | None = None,
    target_width: int | None = None,
    align_x: str = "center",
    align_y: str = "bottom",
) -> Image.Image:
    """Crop tight to alpha bbox, scale proportionally, and place relative to anchor."""
    bbox = img.getbbox()
    if bbox is None:
        return Image.new("RGBA", (canvas_size, canvas_size), (0, 0, 0, 0))
    cropped = img.crop(bbox)
    cw, ch = cropped.size

    scale = 1.0
    if target_height is not None and target_width is not None:
        scale = min(target_width / cw, target_height / ch)
    elif target_height is not None:
        scale = target_height / ch
    elif target_width is not None:
        scale = target_width / cw

    if abs(scale - 1.0) > 1e-3:
        nw = max(1, int(round(cw * scale)))
        nh = max(1, int(round(ch * scale)))
        cropped = cropped.resize((nw, nh), Image.Resampling.LANCZOS)
        # Re-clean dust and Lanczos bright ringing along the outer boundary.
        arr = np.array(cropped, dtype=np.uint8)
        rgb = arr[:, :, :3].astype(np.float32)
        a = arr[:, :, 3]
        a[a <= 24] = 0
        a[a >= 242] = 255
        tr = a == 0
        edge = _dilate_once(tr) & (~tr)
        luma = 0.299 * rgb[:, :, 0] + 0.587 * rgb[:, :, 1] + 0.114 * rgb[:, :, 2]
        sat = np.max(rgb, axis=2) - np.min(rgb, axis=2)
        bright_edge = edge & (a <= 220) & (luma >= 165.0) & (sat <= 40.0)
        if np.any(bright_edge):
            arr[bright_edge, 0] = 24
            arr[bright_edge, 1] = 20
            arr[bright_edge, 2] = 26
        arr[a == 0, :3] = 0
        cropped = hard_defringe_ink(Image.fromarray(arr, mode="RGBA"), passes=1)
        cw, ch = nw, nh

    if align_x == "left":
        px = anchor_x
    elif align_x == "right":
        px = anchor_x - cw
    else:
        px = anchor_x - cw // 2

    if align_y == "top":
        py = anchor_y
    elif align_y == "center":
        py = anchor_y - ch // 2
    else:
        py = anchor_y - ch

    canvas = Image.new("RGBA", (canvas_size, canvas_size), (0, 0, 0, 0))
    # Direct paste (without mask=cropped) preserves exact RGBA alpha without squaring alpha values.
    canvas.paste(cropped, (int(px), int(py)))
    return canvas


def punch_interior_holes(
    img: Image.Image,
    seeds: list[Tuple[int, int]] | None = None,
    auto_detect: bool = False,
    tolerance: float = 52.0,
    feather: float = 28.0,
    defringe_passes: int = 2,
) -> Tuple[Image.Image, int]:
    """Remove enclosed interior pure-white background pockets with edge decontamination.

    Works either from explicit pixel seeds (x, y) inside each hole or via auto-detection
    of pure-white (#FFFFFF) neutral islands (>= 40 px, >= 30 px at RGB>=253, sat<=4).
    Returns (cleaned_rgba_image, removed_pixel_count).
    """
    rgba = np.array(img.convert("RGBA"), dtype=np.uint8)
    rgb = rgba[:, :, :3].astype(np.float32)
    alpha = rgba[:, :, 3].astype(np.float32)
    h, w = alpha.shape
    bg_color = np.array([255.0, 255.0, 255.0], dtype=np.float32)

    sat = np.max(rgb, axis=2) - np.min(rgb, axis=2)
    diff = np.linalg.norm(rgb - bg_color, axis=2)
    # Candidate interior background pixels: bright & neutral (stops cleanly at dark outlines or warm/colored fills)
    is_hole_candidate = (alpha > 0.0) & (diff <= tolerance) & (sat <= 26.0)

    seed_points: list[Tuple[int, int]] = []
    if seeds:
        for sx, sy in seeds:
            if 0 <= sx < w and 0 <= sy < h and is_hole_candidate[sy, sx]:
                seed_points.append((sy, sx))

    if auto_detect:
        pure_white = (alpha >= 200.0) & (np.min(rgb, axis=2) >= 248.0) & (sat <= 4.0)
        vis_pw = np.zeros((h, w), dtype=bool)
        for y in range(h):
            for x in range(w):
                if pure_white[y, x] and not vis_pw[y, x]:
                    q_pw: deque[Tuple[int, int]] = deque([(y, x)])
                    vis_pw[y, x] = True
                    pts = []
                    while q_pw:
                        cy, cx = q_pw.popleft()
                        pts.append((cy, cx))
                        for ny, nx in ((cy - 1, cx), (cy + 1, cx), (cy, cx - 1), (cy, cx + 1)):
                            if 0 <= ny < h and 0 <= nx < w and pure_white[ny, nx] and not vis_pw[ny, nx]:
                                vis_pw[ny, nx] = True
                                q_pw.append((ny, nx))
                    very_white = sum(1 for cy, cx in pts if np.min(rgb[cy, cx]) >= 253.0)
                    if len(pts) >= 40 and very_white >= 30:
                        seed_points.append(pts[0])

    hole_mask = np.zeros((h, w), dtype=bool)
    queue: deque[Tuple[int, int]] = deque()
    for sy, sx in seed_points:
        if not hole_mask[sy, sx]:
            hole_mask[sy, sx] = True
            queue.append((sy, sx))

    while queue:
        cy, cx = queue.popleft()
        for ny, nx in ((cy - 1, cx), (cy + 1, cx), (cy, cx - 1), (cy, cx + 1)):
            if 0 <= ny < h and 0 <= nx < w and not hole_mask[ny, nx] and is_hole_candidate[ny, nx]:
                hole_mask[ny, nx] = True
                queue.append((ny, nx))

    removed = int(np.sum(hole_mask))
    if removed == 0:
        return img.convert("RGBA"), 0

    alpha[hole_mask] = 0.0

    # Local feather + color decontamination ONLY along the newly cut hole perimeter
    border_band = _dilate_once(hole_mask) & (~hole_mask) & (alpha > 0.0)
    border_band_2 = _dilate_once(border_band) & (~hole_mask) & (alpha > 0.0)
    if feather > 0:
        bg_dist_hi = tolerance + feather
        soft_mask = border_band_2 & (diff < bg_dist_hi) & (sat <= 32.0)
        if np.any(soft_mask):
            t = np.clip((diff[soft_mask] - tolerance) / max(1.0, feather), 0.0, 1.0)
            new_a = np.minimum(alpha[soft_mask], t * 255.0)
            alpha[soft_mask] = new_a
            a_norm = np.clip(new_a / 255.0, 0.05, 1.0)[:, None]
            unmixed = (rgb[soft_mask] - (1.0 - a_norm) * bg_color[None, :]) / a_norm
            rgb[soft_mask] = np.clip(unmixed, 0.0, 255.0)

    # Local defringe passes around the punched hole boundary (keeps dark outline crisp without white halo)
    local_zone = _dilate_once(_dilate_once(border_band_2)) | border_band_2
    for _ in range(defringe_passes):
        transparent = alpha <= 20.0
        edge = _dilate_once(transparent) & (~transparent) & local_zone
        luma = 0.299 * rgb[:, :, 0] + 0.587 * rgb[:, :, 1] + 0.114 * rgb[:, :, 2]
        bright_fringe = edge & (luma > 175.0) & (sat < 35.0) & (alpha < 248.0)
        alpha[bright_fringe] = 0.0
        edge_semi = edge & (alpha > 0.0) & (alpha < 240.0) & (luma > 140.0) & (sat < 40.0)
        if np.any(edge_semi):
            rgb[edge_semi] = np.minimum(rgb[edge_semi], 36.0)

    # Clean dust in local zone and zero RGB on fully transparent pixels
    alpha[local_zone & (alpha <= 24.0)] = 0.0
    alpha[local_zone & (alpha >= 240.0)] = 255.0
    rgb[alpha == 0.0] = 0.0

    out = np.dstack([np.round(rgb).astype(np.uint8), np.round(alpha).astype(np.uint8)])
    cleaned_img = hard_defringe_ink(Image.fromarray(out, mode="RGBA"), passes=1)
    cleaned_arr = np.array(cleaned_img, dtype=np.uint8)
    return cleaned_img, int(np.sum((cleaned_arr[:, :, 3] == 0) & (rgba[:, :, 3] > 0)))


def main() -> int:
    parser = argparse.ArgumentParser(description="Clean and place a Dwarfcraft sprite onto 512x512 RGBA PNG.")
    parser.add_argument("input", type=Path, help="Input image path")
    parser.add_argument("output", type=Path, help="Output PNG path")
    parser.add_argument("--bg", choices=["auto", "white", "magenta", "green"], default="auto")
    parser.add_argument("--tolerance", type=float, default=42.0)
    parser.add_argument("--feather", type=float, default=26.0)
    parser.add_argument("--min-component", type=int, default=80)
    parser.add_argument("--defringe", type=int, default=2)
    parser.add_argument("--strip-interior-bg", action="store_true")
    parser.add_argument("--strip-white-holes", action="store_true", help="Auto-detect and remove enclosed pure-white background holes")
    parser.add_argument("--hole-seed", action="append", default=[], help="Explicit x,y seed inside an interior white hole (repeatable)")
    parser.add_argument("--holes-only", action="store_true", help="Only punch interior holes on an already-cleaned RGBA PNG")
    parser.add_argument("--defringe-only", action="store_true", help="Only run hard ink defringe on an already-cleaned RGBA PNG")
    parser.add_argument("--canvas", type=int, default=0, help="Target square canvas size (0 = keep original size)")
    parser.add_argument("--anchor", type=str, default="256,472", help="Anchor x,y for placement")
    parser.add_argument("--target-height", type=int, default=None)
    parser.add_argument("--target-width", type=int, default=None)
    parser.add_argument("--align-x", choices=["left", "center", "right"], default="center")
    parser.add_argument("--align-y", choices=["top", "center", "bottom"], default="bottom")
    args = parser.parse_args()

    img = Image.open(args.input)
    parsed_seeds: list[Tuple[int, int]] = []
    for raw_seed in args.hole_seed:
        sx, sy = (int(v.strip()) for v in raw_seed.split(","))
        parsed_seeds.append((sx, sy))

    if args.defringe_only:
        cleaned = hard_defringe_ink(img, passes=max(1, args.defringe))
    elif args.holes_only:
        cleaned, removed_px = punch_interior_holes(
            img,
            seeds=parsed_seeds,
            auto_detect=args.strip_white_holes,
            tolerance=args.tolerance,
            feather=args.feather,
            defringe_passes=args.defringe,
        )
        print(f"Punched interior holes: removed {removed_px} px")
    else:
        cleaned = clean_rgba(
            img,
            bg_mode=args.bg,
            tolerance=args.tolerance,
            feather=args.feather,
            min_component=args.min_component,
            defringe_passes=args.defringe,
            strip_interior_bg=args.strip_interior_bg,
        )
        if args.strip_white_holes or parsed_seeds:
            cleaned, removed_px = punch_interior_holes(
                cleaned,
                seeds=parsed_seeds,
                auto_detect=args.strip_white_holes,
                tolerance=args.tolerance,
                feather=args.feather,
                defringe_passes=args.defringe,
            )
            print(f"Punched interior holes: removed {removed_px} px")

    if args.canvas > 0:
        ax, ay = (int(v.strip()) for v in args.anchor.split(","))
        cleaned = place_on_canvas(
            cleaned,
            canvas_size=args.canvas,
            anchor_x=ax,
            anchor_y=ay,
            target_height=args.target_height,
            target_width=args.target_width,
            align_x=args.align_x,
            align_y=args.align_y,
        )

    args.output.parent.mkdir(parents=True, exist_ok=True)
    cleaned.save(args.output, format="PNG", optimize=True)
    size_kb = args.output.stat().st_size / 1024.0
    print(f"Saved {args.output} ({cleaned.size[0]}x{cleaned.size[1]}, {size_kb:.1f} KB, bbox={cleaned.getbbox()})")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
