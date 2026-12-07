"""Preflight a mounted Android system image before using it as the unrooted target."""
import argparse
import sys
from pathlib import Path


def problems(root):
    system = root / "system"
    props = system / "build.prop"
    if not props.is_file():
        return ["Missing system/build.prop in mounted system image"]
    values = {}
    for line in props.read_text().splitlines():
        key, sep, value = line.strip().partition("=")
        if sep and not key.startswith("#"):
            values[key] = value
    errors = []
    for key, expected in (("ro.build.type", "user"), ("ro.debuggable", "0"),
                          ("ro.secure", "1")):
        if values.get(key) != expected:
            errors.append(f"{key}: expected {expected}, found {values.get(key, 'missing')}")
    # Inspect files in every bundled partition, including optional APK staging.
    forbidden = {"su", "magisk", "magiskinit", "magisk.apk", "kernelsu.apk",
                 "pcroot.apk", "pc-rootd", "ksud", "apd"}
    for entry in root.rglob("*"):
        if entry.name.lower() in forbidden and (entry.is_symlink() or entry.is_file()):
            errors.append(f"Root component in image: {entry.relative_to(root)}")
    return errors


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("mounted_image", type=Path)
    findings = problems(parser.parse_args().mounted_image)
    for finding in findings:
        print(finding, file=sys.stderr)
    sys.exit(bool(findings))
