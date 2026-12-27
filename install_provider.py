"""Stage an inactive, revision-pinned Tabletop stdio provider for one user."""
import argparse
import io
import json
import os
from pathlib import Path
import re
import stat
import subprocess
import sys
import tempfile
import zipfile

SOURCE = Path(__file__).resolve().parent


def git(*args):
    return subprocess.check_output(
        ["git", "--no-replace-objects", "-C", str(SOURCE), *args],
        stdin=subprocess.DEVNULL, timeout=15)


def bundle(revision):
    if not re.fullmatch("[0-9a-f]{40}", revision):
        raise ValueError("expected a full lowercase Git commit")
    if git("rev-parse", "--verify", "HEAD").strip() != revision.encode():
        raise ValueError("checkout is not at requested commit")
    buf = io.BytesIO()
    with zipfile.ZipFile(buf, "w") as archive:
        for name in ("bridge.py", "tabletop_mcp.py"):
            source = git("cat-file", "blob", revision + ":" + name)
            compile(source, name, "exec")
            archive.writestr(zipfile.ZipInfo(name), source)
        archive.writestr(zipfile.ZipInfo("__main__.py"), "from tabletop_mcp import main\nmain()\n")
    return buf.getvalue()


def root():
    if os.name == "nt":
        base = Path(os.environ.get("LOCALAPPDATA", ""))
        if (not base.is_absolute() or len(base.drive) != 2
                or not base.is_relative_to(Path.home().resolve(strict=True))):
            raise ValueError("local user profile required")
    else:
        base = Path.home()
    if not base.is_absolute() or base.resolve(strict=True) != base:
        raise ValueError("expected canonical profile directory")
    return base / "GWay" / "Tabletop" / "releases"


def check(path, directory):
    info = path.lstat()
    if (getattr(info, "st_file_attributes", 0) & stat.FILE_ATTRIBUTE_REPARSE_POINT
            or not (stat.S_ISDIR if directory else stat.S_ISREG)(info.st_mode)):
        raise ValueError("unexpected path or link")
    if os.name != "nt" and (info.st_uid != os.getuid() or info.st_mode & 0o022):
        raise ValueError("untrusted installation path")


def prepare(revision, install=False):
    if sys.version_info < (3, 11):
        raise ValueError("Python 3.11+ required")
    data = bundle(revision)
    parent = root()
    target = parent / revision
    python = str(Path(sys.executable).resolve(strict=True))
    manifest = dict(source_id="tabletop", revision=revision, executable=python,
                    argv=[python, "-I", "-S", str(target / "provider.pyz")])
    if not install:
        return manifest
    if os.name == "nt" and sys.version_info < (3, 13):
        raise ValueError("Windows staging requires Python 3.13+ for private mkdir ACLs")
    for path in (parent.parent.parent, parent.parent, parent):
        path.mkdir(mode=0o700, exist_ok=True)
        check(path, True)
    expected = {"provider.pyz": data,
                "candidate.json": (json.dumps(manifest, sort_keys=True)+"\n").encode()}
    if not os.path.lexists(target):
        with tempfile.TemporaryDirectory(dir=parent) as tmp:
            stage = Path(tmp) / "release"
            stage.mkdir(mode=0o700)
            for name, content in expected.items():
                with (stage / name).open("xb") as f:
                    f.write(content)
            stage.rename(target)
    check(target, True)
    if {p.name for p in target.iterdir()} != set(expected):
        raise ValueError("unexpected release contents")
    for name, content in expected.items():
        check(target / name, False)
        if (target / name).read_bytes() != content:
            raise ValueError("release conflict, refusing to overwrite")
    return manifest


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__, allow_abbrev=False)
    parser.add_argument("--revision", required=True)
    parser.add_argument("--install", action="store_true", help="stage files only, never activate")
    args = parser.parse_args()
    try:
        print(json.dumps(prepare(args.revision, args.install)))
    except (OSError, ValueError, subprocess.SubprocessError) as exc:
        parser.error(str(exc))
