"""Single source of truth for Dwarfcraft 512x512 4-layer cut-out rig (DEC-002).

All layer sprites share the same 512x512 canvas (origin top-left, +X right, +Y down).
Default facing direction is right (+X); right-side fighter mirrors DwarfView with scale.x = -1.
In Godot Sprite2D (with centered = false), place each layer inside its pivot Node2D
and set Sprite2D.offset = -Vector2(joint_x, joint_y).
"""

from __future__ import annotations

from dataclasses import dataclass
from typing import Dict, Tuple

CANVAS_WIDTH: int = 512
CANVAS_HEIGHT: int = 512
CANVAS_SIZE: Tuple[int, int] = (CANVAS_WIDTH, CANVAS_HEIGHT)

FACING: str = "right"  # +X

# Joint coordinates on the 512x512 template canvas (x, y) in pixels.
JOINTS: Dict[str, Tuple[int, int]] = {
    "feet": (256, 472),      # DwarfView / BodyRig ground pivot
    "waist": (256, 376),     # Legs <-> Torso seam
    "neck": (256, 232),      # HeadRoot pivot
    "shoulder": (216, 268),  # FrontArm pivot
}

# Z-order from bottom to top inside BodyRig.
LAYER_ORDER: Tuple[str, ...] = ("legs", "torso", "head", "front_arm")

LAYER_PIVOT_JOINT: Dict[str, str] = {
    "legs": "feet",
    "torso": "waist",
    "head": "neck",
    "front_arm": "shoulder",
}

# Web/APK budget limits (DEC-004: target full Web build <= 15-25 MB).
MAX_LAYER_SIZE_KB: float = 150.0
WARN_LAYER_SIZE_KB: float = 100.0
MAX_DWARF_TOTAL_KB: float = 350.0
MIN_CANVAS_MARGIN_PX: int = 4

# Alpha cleanliness thresholds (Style A thick black outline, DEC-001).
MAX_ALPHA_DUST_RATIO: float = 0.001       # pixels with 1 <= a <= 16 vs opaque pixels
MAX_SEMI_ALPHA_RATIO: float = 0.14        # pixels with 1 <= a <= 254 vs opaque pixels
MAX_BRIGHT_FRINGE_RATIO: float = 0.0      # strictly 0.00%: zero bright/halo edge pixels on dark tavern bg

# Minimum overlap between connected layers (pixels) to avoid gaps at +/-30 deg rotation.
MIN_JOINT_OVERLAP_PX: int = 150
FEET_GROUND_TOLERANCE_PX: int = 10


@dataclass(frozen=True)
class LayerSpec:
    name: str
    filename: str
    pivot_joint: str
    z_index: int
    # Expected bounding guidance (x0, y0, x1, y1) for mannequin silhouette
    guide_box: Tuple[int, int, int, int]


LAYER_SPECS: Dict[str, LayerSpec] = {
    "legs": LayerSpec(
        name="legs",
        filename="legs.png",
        pivot_joint="feet",
        z_index=0,
        guide_box=(176, 356, 336, 472),
    ),
    "torso": LayerSpec(
        name="torso",
        filename="torso.png",
        pivot_joint="waist",
        z_index=1,
        guide_box=(166, 214, 346, 398),
    ),
    "head": LayerSpec(
        name="head",
        filename="head.png",
        pivot_joint="neck",
        z_index=2,
        guide_box=(154, 68, 358, 286),
    ),
    "front_arm": LayerSpec(
        name="front_arm",
        filename="front_arm.png",
        pivot_joint="shoulder",
        z_index=3,
        guide_box=(184, 236, 438, 372),
    ),
}


def godot_local_joint_positions() -> Dict[str, Tuple[int, int]]:
    """Return joint positions relative to DwarfView origin (feet = (0, 0))."""
    fx, fy = JOINTS["feet"]
    return {name: (jx - fx, jy - fy) for name, (jx, jy) in JOINTS.items()}
