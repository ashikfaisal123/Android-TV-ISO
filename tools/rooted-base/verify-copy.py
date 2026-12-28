#!/usr/bin/env python3
"""Verify a filesystem-format conversion without executing any image content."""
import hashlib
import os
from pathlib import Path
import stat
import sys


def mode_relation(source, destination):
    if source == destination:
        return "identical"
    # Linux ordinary symlinks ignore their permission bits; ext4 creates them
    # with 0777. Never normalize a regular file, directory or special inode.
    # All other symlink metadata and its literal target are checked separately.
    if stat.S_ISLNK(source) and stat.S_ISLNK(destination) and stat.S_IMODE(destination) == 0o777:
        return "symlink-normalized"
    return "mismatch"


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
        raise SystemExit(f"Conversion path inventory mismatch: missing={len(before-after)} extra={len(after-before)}")
    src_links, dst_links = {}, {}
    counted, xattrs, labels, capabilities, regular, normalized = 0, 0, 0, 0, 0, 0
    count_errors = 0

    def mismatch(path, detail):
        nonlocal count_errors
        count_errors += 1
        if count_errors <= 80:
            print(f"Conversion mismatch {detail}: {path}", file=sys.stderr)

    for rel in sorted(before):
        a, b = src / rel, dst / rel
        sa, sb = a.lstat(), b.lstat()
        relation = mode_relation(sa.st_mode, sb.st_mode)
        if relation == "mismatch":
            mismatch(rel, f"st_mode source={sa.st_mode:#o} destination={sb.st_mode:#o}")
        elif relation == "symlink-normalized":
            normalized += 1
            if normalized <= 24:
                print(f"Ordinary symlink mode normalized {sa.st_mode:#o} -> {sb.st_mode:#o}: {rel}")
        # Do not open unexpected file types.
        if stat.S_IFMT(sa.st_mode) != stat.S_IFMT(sb.st_mode):
            continue
        for field in ("st_uid", "st_gid", "st_mtime_ns"):
            if getattr(sa, field) != getattr(sb, field):
                mismatch(rel, f"{field} source={getattr(sa, field)} destination={getattr(sb, field)}")
        names = set(os.listxattr(a, follow_symlinks=False))
        other_names = set(os.listxattr(b, follow_symlinks=False))
        if names != other_names:
            mismatch(rel, f"xattr inventory source_only={sorted(names-other_names)} destination_only={sorted(other_names-names)}")
        for name in names & other_names:
            if os.getxattr(a, name, follow_symlinks=False) != os.getxattr(b, name, follow_symlinks=False):
                # Do not log any xattr values.
                mismatch(rel, name)
        xattrs += len(names)
        labels += "security.selinux" in names
        capabilities += "security.capability" in names
        if not stat.S_ISDIR(sa.st_mode):
            ka, kb = (sa.st_dev, sa.st_ino), (sb.st_dev, sb.st_ino)
            if src_links.setdefault(ka, kb) != kb or dst_links.setdefault(kb, ka) != ka:
                mismatch(rel, "hardlink topology")
        if stat.S_ISREG(sa.st_mode):
            if sa.st_size != sb.st_size or digest(a) != digest(b):
                mismatch(rel, "file SHA-256")
            regular += 1
        elif stat.S_ISLNK(sa.st_mode):
            if os.readlink(a) != os.readlink(b):
                mismatch(rel, "symlink target")
        elif stat.S_ISCHR(sa.st_mode) or stat.S_ISBLK(sa.st_mode):
            if sa.st_rdev != sb.st_rdev:
                mismatch(rel, "device number")
        counted += 1
    if count_errors:
        raise SystemExit(f"Failed conversion: {count_errors} mismatches across {len(before)} entries; "
                         f"{normalized} ordinary symlink modes normalized (not counted as failures)")
    print(f"Verified {counted} filesystem entries, {regular} regular file SHA-256 values, "
          f"{xattrs} extended attributes ({labels} SELinux labels, {capabilities} capabilities); "
          f"owners, permission-bearing modes, mtimes, exact links and device nodes match; "
          f"{normalized} ordinary symlink mode normalizations to ext4 0777")


if __name__ == "__main__":
    if len(sys.argv) != 3:
        raise SystemExit("Usage: verify-copy.py SOURCE DEST")
    compare(Path(sys.argv[1]), Path(sys.argv[2]))
