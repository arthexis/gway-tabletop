"""Install a, revision-pinned Tabletop stdio provider for one user."""
import argparse
import hashlib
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
        for name in ("bridge.py", "tabletop_mcp.py", "tabletop.py", "lifecycle.py"):
            source = git("cat-file", "blob", revision + ":" + name)
            compile(source, name, "exec")
            archive.writestr(zipfile.ZipInfo(name), source)
        entry = git("cat-file", "blob", revision + ":native_entry.py")
        compile(entry, "__main__.py", "exec")
        archive.writestr(zipfile.ZipInfo("__main__.py"), entry)
    return buf.getvalue()


def root():
    home = Path.home().resolve(strict=True)
    base = Path(os.environ.get("LOCALAPPDATA", "")) if os.name == "nt" else home
    if (not base.is_absolute() or not base.is_relative_to(home)
            or base.resolve(strict=True) != base or (os.name == "nt" and len(base.drive) != 2)):
        raise ValueError("local user profile required")
    return base / "GWay Remote"


def private_acl(path):
    """Reject foreign owners, null DACLs and unexpected allow principals."""
    import ctypes as c
    from ctypes import wintypes as w
    api = c.WinDLL("advapi32", use_last_error=True)
    kernel = c.WinDLL("kernel32", use_last_error=True)
    token, descriptor, owner, acl = w.HANDLE(), c.c_void_p(), c.c_void_p(), c.c_void_p()
    # Current process pseudo-handle, TOKEN_QUERY, TokenUser.
    if not api.OpenProcessToken(w.HANDLE(-1), 8, c.byref(token)):
        raise c.WinError(c.get_last_error())
    try:
        user, size = c.create_string_buffer(512), w.DWORD()
        if not api.GetTokenInformation(token, 1, user, len(user), c.byref(size)):
            raise c.WinError(c.get_last_error())
        # SE_FILE_OBJECT, OWNER_SECURITY_INFORMATION | DACL_SECURITY_INFORMATION.
        rc = api.GetNamedSecurityInfoW(w.LPCWSTR(str(path)), 1, 5, c.byref(owner),
                                       None, c.byref(acl), None, c.byref(descriptor))
        if rc:
            raise c.WinError(rc)
        current = c.c_void_p.from_buffer(user)
        # Elevated hosted runners create files owned by their token's default
        # owner (Administrators). Only accept that SID when it is our own default.
        default = c.create_string_buffer(512)
        if not api.GetTokenInformation(token, 4, default, len(default), c.byref(size)):
            raise c.WinError(c.get_last_error())
        if not acl.value or not owner.value or not (
            api.EqualSid(owner, current) or
            (api.IsWellKnownSid(owner, 26) and api.EqualSid(owner, c.c_void_p.from_buffer(default)))
        ):
            raise ValueError("expected user token ownership and restrictive DACL")
        for i in range(w.WORD.from_address(acl.value + 4).value):
            ace = c.c_void_p()
            if not api.GetAce(acl, i, c.byref(ace)):
                raise c.WinError(c.get_last_error())
            kind = w.BYTE.from_address(ace.value).value
            if kind == 1:  # ACCESS_DENIED_ACE
                continue
            if kind != 0:
                raise ValueError("unsupported access entry")
            sid = c.c_void_p(ace.value + 8)
            if not (api.EqualSid(current, sid) or api.IsWellKnownSid(sid, 22)
                    or api.IsWellKnownSid(sid, 26)  # LocalSystem, Administrators
                    or c.string_at(sid, 12) == bytes.fromhex("010100000000000304000000")):  # OWNER RIGHTS
                raise ValueError("unexpected user in Remote ACL")
    finally:
        if descriptor.value:
            kernel.LocalFree(descriptor)
        kernel.CloseHandle(token)


def check(path, directory=False):
    info = path.lstat()
    if (getattr(info, "st_file_attributes", 0) & stat.FILE_ATTRIBUTE_REPARSE_POINT
            or not (stat.S_ISDIR if directory else stat.S_ISREG)(info.st_mode)
            or (not directory and info.st_nlink != 1)):
        raise ValueError("unexpected path or link")
    if os.name == "nt":
        private_acl(path)
    elif info.st_uid != os.getuid() or info.st_mode & 0o077:
        raise ValueError("private fixture directory required")


def publish(path, data):
    # Create complete files on the same volume. Never replace existing data.
    with tempfile.TemporaryDirectory(dir=path.parent) as tmp:
        stage = Path(tmp) / path.name
        with stage.open("xb") as f:
            f.write(data)
            f.flush()
            os.fsync(f.fileno())
        if os.name != "nt":
            stage.chmod(0o600)
        check(stage)
        if os.name == "nt":
            stage.rename(path)  # no overwrite on Windows
        else:
            os.link(stage, path)


def prepare(revision, install=False, uninstall=False):
    if sys.version_info < (3, 11) or (install and uninstall):
        raise ValueError("expected Python 3.11+ and one operation")
    data = bundle(revision)
    manifest = dict(revision=revision, sha256=hashlib.sha256(data).hexdigest())
    if not install and not uninstall:
        return manifest
    base = root()
    check(base, True)
    app, meta = base/"tabletop.pyz", base/"tabletop.json"
    expected = {app:data, meta:(json.dumps(manifest, sort_keys=True)+"\n").encode()}
    present = set()
    for path, content in expected.items():
        if os.path.lexists(path):
            check(path)
            if path.read_bytes() != content:
                raise ValueError("release conflict, refusing to overwrite")
            present.add(path)
    if uninstall:
        for path in (meta, app):
            if path in present:
                path.unlink()
    elif meta in present and app not in present:
        raise ValueError("dangling registration, remove it before reinstall")
    else:
        for path, content in expected.items():
            if path not in present:
                publish(path, content)
    return manifest


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__, allow_abbrev=False)
    parser.add_argument("--revision", required=True)
    group = parser.add_mutually_exclusive_group()
    group.add_argument("--install", action="store_true")
    group.add_argument("--uninstall", action="store_true")
    args = parser.parse_args()
    try:
        print(json.dumps(prepare(args.revision, args.install, args.uninstall)))
    except (OSError, ValueError, subprocess.SubprocessError) as exc:
        parser.error(str(exc))
