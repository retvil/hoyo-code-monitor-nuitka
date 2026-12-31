"""Jinja2 templates singleton (shared across web UI modules).

Frozen-aware: in PyInstaller onedir mode the data files live under
`_MEIPASS/_internal`; in Nuitka standalone (folder) mode they live beside
the .exe. This helper resolves both.
"""

from __future__ import annotations

import sys
from pathlib import Path

from fastapi.templating import Jinja2Templates


def _templates_dir() -> str:
    """Resolve the templates directory, accounting for frozen layouts.

    Source / development: `repo_root/templates` (sibling of `src/`).
    PyInstaller onedir:   `_MEIPASS/_internal/templates` or `_MEIPASS/templates`.
    Nuitka standalone:    `<exe_dir>/templates` (data files placed next to
    the .exe by `--include-data-dir`).
    """
    if getattr(sys, "frozen", False):
        meipass = getattr(sys, "_MEIPASS", None)
        if meipass:
            base = Path(meipass)
            internal = base / "_internal"
            candidate = internal / "templates" if internal.is_dir() else base / "templates"
            if candidate.is_dir():
                return str(candidate)
        # Nuitka standalone: data files live beside the executable.
        exe_templates = Path(sys.executable).parent / "templates"
        if exe_templates.is_dir():
            return str(exe_templates)

    return str(Path(__file__).resolve().parent.parent / "templates")


templates = Jinja2Templates(directory=_templates_dir())
