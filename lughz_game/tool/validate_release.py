#!/usr/bin/env python3
"""Current release preflight entry point for the LUGHZ full repair bundle."""
from pathlib import Path
import runpy

script = Path(__file__).with_name('validate_lughz_012.py')
runpy.run_path(str(script), run_name='__main__')
