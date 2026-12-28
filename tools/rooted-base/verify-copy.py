#!/usr/bin/env python3
"""Verify a filesystem-format conversion without executing any image content."""
import hashlib
import os
from pathlib import Path
import stat
import sys


def fail(path, field):
    raise SystemExit(f"Conversion mismatch {field}: {path}")


def paths(root):
    # No symlinks are dereferenced (including Android's absolute symlinks).
    result = {Path(".")}
    def onerror(error):
        raise error
    for folder, dirs, files in os.walk(root, followlinks=False, onerror=onerror):
        p = Path(folder)
        result.update((p / name).relative_to(root) for name in dirs + files)
    return result


def digest(path):
    with path.open("rb") as file:
        return hashlib.file_digest(file, "sha256").digest()


def compare(src, dst):
    before, after = paths(src), paths(dst)
    if before != after:
        fail(next(iter(before ^ after)), "path inventory")
    src_links, dst_links = {}, {}
    counted, xattrs, labels, capabilities, regular = 0, 0, 0, 0, 0
    for rel in sorted(before):
        a, b = src / rel, dst / rel
        sa, sb = a.lstat(), b.lstat()
        for field in ("st_mode", "st_uid", "st_gid", "st_mtime_ns"):
            if getattr(sa, field) != getattr(sb, field):
                fail(rel, field)
        names = set(os.listxattr(a, follow_symlinks=False))
        if names != set(os.listxattr(b, follow_symlinks=False)):
            fail(rel, "xattr inventory")
        for name in names:
            if os.getxattr(a, name, follow_symlinks=False) != os.getxattr(b, name, follow_symlinks=False):
                fail(rel, name)
        xattrs += len(names)
        labels += "security.selinux" in names
        capabilities += "security.capability" in names
        if not stat.S_ISDIR(sa.st_mode):
            ka, kb = (sa.st_dev, sa.st_ino), (sb.st_dev, sb.st_ino)
            if src_links.setdefault(ka, kb) != kb or dst_links.setdefault(kb, ka) != ka:
                fail(rel, "hardlink topology")
        if stat.S_ISREG(sa.st_mode):
            if sa.st_size != sb.st_size or digest(a) != digest(b):
                fail(rel, "file SHA-256")
            regular += 1
        elif stat.S_ISLNK(sa.st_mode):
            if os.readlink(a) != os.readlink(b):
                fail(rel, "symlink target")
        elif stat.S_ISCHR(sa.st_mode) or stat.S_ISBLK(sa.st_mode):
            if sa.st_rdev != sb.st_rdev:
                fail(rel, "device number")
        counted += 1
    print(f"Verified {counted} filesystem entries, {regular} regular file SHA-256 values, "
          f"{xattrs} extended attributes ({labels} SELinux labels, {capabilities} capabilities); "
          "owners, modes, mtimes, links and device nodes match")


if __name__ == "__main__":
    if len(sys.argv) != 3:
        raise SystemExit("Usage: verify-copy.py SOURCE DEST")
    compare(Path(sys.argv[1]), Path(sys.argv[2]))
