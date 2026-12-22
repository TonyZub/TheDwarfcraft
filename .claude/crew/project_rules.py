"""Правила проекта Dwarfcraft поверх общих зон и проверок crew.

check(ctx) — защита от переполнения лимита 24 MiB inline-медиа в Antigravity (`request inline media budget exceeded`):
  1. Запрещает `read_file` / `Read` на тяжёлые картинки (по умолчанию > 250 КБ для `art`, > 1024 КБ для остальных ролей),
     подсказывая сделать компактное JPEG-превью (<= 768 px, quality=75, ~70-120 КБ) через Pillow или проверить скриптом.
  2. Ведёт накопительный счётчик байтов картинок по текущей сессии (`state/<роль>.agy.session`) в
     `state/<роль>.media_budget.json` и останавливает чтение новых картинок при достижении страховочного порога
     (по умолчанию 16 МБ, с запасом 8 МБ до 24 MiB, чтобы не сломать `/compact`). При старте новой сессии счётчик
     сбрасывается автоматически.

Пороги настраиваются в `.claude/crew/roles.json` (`custom.media_guard`). Тесты — `.claude/crew/project_tests/`.
"""
import json
import os
import time
import uuid
from pathlib import Path

IMAGE_TOOLS = {"read_file", "Read"}
IMAGE_EXTS = {".png", ".jpg", ".jpeg", ".webp", ".bmp", ".gif", ".tif", ".tiff"}
DEFAULT_MAX_FILE_KB = {"art": 250, "*": 1024}
DEFAULT_MAX_SESSION_MB = 16.0


def _session_key(root: Path, role: str) -> str:
    state = root / ".claude/crew/state"
    for suffix in (f"{role}.agy.session", f"{role}.codex.session", f"{role}.session"):
        p = state / suffix
        try:
            if p.is_file():
                val = p.read_text(encoding="utf-8").strip()
                if val:
                    return val
        except OSError:
            pass
    return "default"


def _budget_path(root: Path, role: str) -> Path:
    return root / ".claude/crew/state" / f"{role}.media_budget.json"


def _read_budget(path: Path, session_id: str) -> tuple[int, int]:
    try:
        data = json.loads(path.read_text(encoding="utf-8"))
    except (OSError, ValueError):
        return 0, 0
    if not isinstance(data, dict) or data.get("session") != session_id:
        return 0, 0
    used = data.get("bytes")
    files = data.get("files")
    return (int(used) if isinstance(used, (int, float)) and used >= 0 else 0,
            int(files) if isinstance(files, int) and files >= 0 else 0)


def _write_budget(path: Path, session_id: str, used_bytes: int, files: int) -> None:
    path.parent.mkdir(parents=True, exist_ok=True)
    tmp = path.with_name(f".{path.name}.{os.getpid()}.{uuid.uuid4().hex[:6]}.tmp")
    payload = {"session": session_id, "bytes": used_bytes, "files": files, "updated_at": time.time()}
    try:
        tmp.write_text(json.dumps(payload) + "\n", encoding="utf-8")
        for k in range(10):
            try:
                os.replace(tmp, path)
                return
            except PermissionError:
                if k == 9:
                    raise
                time.sleep(0.03)
    except OSError:
        try:
            tmp.unlink(missing_ok=True)
        except OSError:
            pass


def _limit_kb_for(role: str, guard: dict) -> float:
    raw = guard.get("max_file_kb")
    if isinstance(raw, (int, float)):
        return float(raw)
    if isinstance(raw, dict):
        if role in raw and isinstance(raw[role], (int, float)):
            return float(raw[role])
        if "*" in raw and isinstance(raw["*"], (int, float)):
            return float(raw["*"])
    return float(DEFAULT_MAX_FILE_KB.get(role, DEFAULT_MAX_FILE_KB["*"]))


def _max_session_mb(guard: dict) -> float:
    val = guard.get("max_session_mb")
    if isinstance(val, (int, float)) and val > 0:
        return float(val)
    return DEFAULT_MAX_SESSION_MB


def check(ctx):
    if ctx.tool not in IMAGE_TOOLS:
        return None
    raw_path = ctx.args.get("Path") or ctx.args.get("path") or ctx.args.get("file_path") or ""
    if not isinstance(raw_path, str) or not raw_path.strip():
        return None
    path = ctx.normalize_path(raw_path)
    if path is None or path.suffix.lower() not in IMAGE_EXTS:
        return None
    try:
        if not path.is_file():
            return None
        size_bytes = path.stat().st_size
    except OSError:
        return None

    guard = (ctx.custom.get("media_guard") or {}) if isinstance(ctx.custom, dict) else {}
    limit_kb = _limit_kb_for(ctx.role, guard)
    size_kb = size_bytes / 1024.0
    if limit_kb > 0 and size_kb > limit_kb:
        return (
            f"Защита от лимита 24 MiB (agy inline media budget): `{path.name}` весит {size_kb:.0f} КБ "
            f"(лимит для `{ctx.role}` — {limit_kb:.0f} КБ). Не открывай тяжёлые картинки через read_file — "
            f"они остаются в истории до конца сессии и ломают даже /compact. Сделай компактное JPEG-превью "
            f"(<= 768 px, quality=75, ~70-120 КБ) в `sandbox/{ctx.role}/` через Python/Pillow "
            f"(или `tools/art/assemble_preview.py`) и открой превью; размеры и альфу проверяй скриптом."
        )

    max_mb = _max_session_mb(guard)
    max_bytes = int(max_mb * 1024 * 1024)
    sid = _session_key(ctx.root, ctx.role)
    bpath = _budget_path(ctx.root, ctx.role)
    used_bytes, files = _read_budget(bpath, sid)
    if used_bytes + size_bytes > max_bytes:
        used_mb = used_bytes / (1024.0 * 1024.0)
        return (
            f"Защита от лимита 24 MiB: сессия `{ctx.role}` уже накопила {used_mb:.1f} МБ картинок "
            f"(страховочный порог {max_mb:.0f} МБ). Не открывай новые изображения в этой сессии — "
            f"проверяй метрики Python-скриптом или сообщи `manager` для сброса сессии через "
            f"`crew restart {ctx.role} --new`."
        )

    _write_budget(bpath, sid, used_bytes + size_bytes, files + 1)
    return None
