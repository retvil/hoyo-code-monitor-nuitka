"""Resolve templates directory (frozen-aware for PyInstaller AND Nuitka).

In PyInstaller onedir mode, _MEIPASS is the folder that contains the exe;
in Nuitka standalone (folder) mode, the data files (--include-data-dir)
are placed next to the .exe, so sys.executable's parent directory is the
source of truth. Both cases are handled here.

Source mode: the repo's `templates/` directory (relative to this file).
"""

from __future__ import annotations

import sys
from pathlib import Path


def templates_dir() -> Path:
    """Return the directory that holds the Jinja2 template tree."""
    # Source / development layout: src/templates.py -> src/../templates
    local = Path(__file__).resolve().parent.parent / "templates"
    if local.is_dir():
        return local

    # Frozen (PyInstaller or Nuitka): data files live beside the exe.
    exe_dir = Path(sys.executable).parent
    frozen_templates = exe_dir / "templates"
    if frozen_templates.is_dir():
        return frozen_templates

    # Last resort: fall back to the source path (will raise clearly at render
    # time).
    return local
