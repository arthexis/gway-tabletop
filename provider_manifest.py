"""Render a GWay v1 manifest to stdout. No installation or registry writes."""

import argparse
import json
import os
from pathlib import Path
import re
import stat


def manifest(revision, executable):
    if not re.fullmatch("[a-f0-9]{40}", revision):
        raise ValueError("full revision required")
    path = Path(executable)
    if (not path.is_absolute() or ".." in path.parts or str(path) != executable
            or path.resolve(strict=True) != path):
        raise ValueError("canonical absolute path required")
    mode = path.lstat().st_mode
    if not stat.S_ISREG(mode) or mode & 0o022 or not os.access(path, os.X_OK):
        raise ValueError("unsafe executable")
    return dict(source_id="tabletop", revision=revision, executable=executable, argv=[executable])


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--revision", required=True)
    parser.add_argument("--executable", required=True)
    print(json.dumps(manifest(**vars(parser.parse_args()))))
