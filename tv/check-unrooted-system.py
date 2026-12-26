"""Preflight a mounted Android system image before using it as the unrooted target."""
import argparse
import sys
from pathlib import Path


def problems(root):
    system = root / "system"
    props = system / "build.prop"
    if not props.is_file():
        return ["Missing system/build.prop in mounted system image"]
    # Different Android releases store the default adbd flags in different
    # partitions. Conflicting values across the product must fail preflight.
    property_files = {props}
    for partition in (root, system, root / "vendor", root / "product",
                      root / "system_ext", root / "odm", system / "vendor",
                      system / "product", system / "system_ext", system / "odm"):
        for name in ("build.prop", "default.prop", "prop.default",
                     "etc/build.prop", "etc/prop.default"):
            candidate = partition / name
            if candidate.is_file() and candidate.resolve().is_relative_to(root.resolve()):
                property_files.add(candidate)
    values = {}
    for path in sorted(property_files):
        for line in path.read_text().splitlines():
            key, sep, value = line.strip().partition("=")
            if sep and not key.startswith("#"):
                values.setdefault(key.strip(), []).append((path.relative_to(root), value.strip()))
    errors = []
    for key, expected in (("ro.build.type", "user"), ("ro.debuggable", "0"),
                          ("ro.secure", "1"), ("ro.build.version.release", "17"),
                          ("ro.build.version.sdk", "37")):
        settings = values.get(key, [])
        if not settings:
            errors.append(f"{key}: expected {expected}, missing")
        for path, value in settings:
            if value != expected:
                errors.append(f"{path}: {key} expected {expected}, found {value}")
    for key in ("ro.adb.secure", "persist.sys.root_access", "service.adb.root"):
        forbidden_value = "0" if key == "ro.adb.secure" else None
        for path, value in values.get(key, []):
            if (forbidden_value is not None and value == forbidden_value) or (
                    forbidden_value is None and value not in ("", "0")):
                errors.append(f"{path}: unexpected {key}={value}")
    # Inspect files in every bundled partition, including optional APK staging.
    forbidden = {"su", "magisk", "magiskinit", "magisk.apk", "kernelsu.apk",
                 "pcroot.apk", "pc-rootd", "pcroot-client", "adb_root",
                 "ksud", "apd", "magiskpolicy",
                 "zygisk", "resetprop", "supersu.apk", "magiskmanager.apk"}
    for entry in root.rglob("*"):
        if entry.name.lower() in forbidden and (entry.is_symlink() or entry.is_file()):
            errors.append(f"Root component in image: {entry.relative_to(root).as_posix()}")
    return errors


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("mounted_image", type=Path)
    findings = problems(parser.parse_args().mounted_image)
    for finding in findings:
        print(finding, file=sys.stderr)
    sys.exit(bool(findings))
