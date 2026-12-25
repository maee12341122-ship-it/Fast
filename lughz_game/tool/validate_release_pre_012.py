#!/usr/bin/env python3
"""Compatibility entry point for the retired pre-012 validator.

The old script asserted features that have since intentionally evolved. Keep
its historical path working, but delegate to the current release checks.
"""
from __future__ import annotations

from pathlib import Path
import subprocess
import sys

ROOT = Path(__file__).resolve().parents[1]
for script in (
    'tool/validate_lughz_012.py',
    'tool/validate_release_additions.py',
    'tool/validate_catalogue_data.py',
):
    subprocess.run([sys.executable, str(ROOT / script)], cwd=ROOT, check=True)
