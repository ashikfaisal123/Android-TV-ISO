"""Split and verify ISO bytes; generate a self-contained Windows reconstructor."""
from pathlib import Path
import argparse
import hashlib
import json

parser = argparse.ArgumentParser()
parser.add_argument("source", type=Path)
parser.add_argument("output", type=Path)
parser.add_argument("--tag", required=True)
parser.add_argument("--expected-size", type=int, required=True)
parser.add_argument("--expected-sha256", required=True)
parser.add_argument("--part-size", type=int, default=1900 * 1024**2)
parser.add_argument("--repo", default="ashikfaisal123/Android-TV-ISO")
parser.add_argument("--commit", required=True)
parser.add_argument("--run-id", required=True)
parser.add_argument("--artifact-id", required=True)
args = parser.parse_args()

if not 0 < args.part_size < 2 * 1024**3:
    raise SystemExit("Part size must be strictly below 2 GiB")
if args.source.stat().st_size != args.expected_size:
    raise SystemExit("Source artifact size differs from the tested ISO")
args.output.mkdir(parents=True, exist_ok=False)
iso_name = "Android-TV-Intel-Installer.iso"
whole = hashlib.sha256()
parts = []
total = 0
with args.source.open("rb") as source:
    while total < args.expected_size:
        idx = len(parts) + 1
        name = f"{iso_name}.part{idx:02}"
        part_hash = hashlib.sha256()
        part_size = min(args.part_size, args.expected_size - total)
        left = part_size
        with (args.output / name).open("xb") as out:
            while left:
                block = source.read(min(left, 8 * 1024**2))
                if not block:
                    raise SystemExit("Unexpected end of source ISO")
                out.write(block)
                whole.update(block)
                part_hash.update(block)
                left -= len(block)
                total += len(block)
        parts.append({
            "name": name, "size_bytes": part_size,
            "sha256": part_hash.hexdigest(),
            "url": f"https://github.com/{args.repo}/releases/download/{args.tag}/{name}",
        })
    if source.read(1):
        raise SystemExit("Unexpected extra source bytes")
if whole.hexdigest() != args.expected_sha256.lower():
    raise SystemExit("Original artifact SHA-256 mismatch")
# Read the written parts again to verify reconstruction byte for byte.
joined = hashlib.sha256()
for part in parts:
    part_check = hashlib.sha256()
    with (args.output / part["name"]).open("rb") as stream:
        for block in iter(lambda: stream.read(8 * 1024**2), b""):
            joined.update(block)
            part_check.update(block)
    if part_check.hexdigest() != part["sha256"] or (args.output / part["name"]).stat().st_size != part["size_bytes"]:
        raise SystemExit(f"Written part failed validation: {part['name']}")
if joined.hexdigest() != args.expected_sha256.lower():
    raise SystemExit("The concatenated parts did not match the original ISO")
manifest = {
    "repo": args.repo, "tag": args.tag, "tested_commit": args.commit,
    "source_run_id": args.run_id, "source_artifact_id": args.artifact_id,
    "iso": {"name": iso_name, "size_bytes": total, "sha256": whole.hexdigest()},
    "parts": parts,
}
manifest_text = json.dumps(manifest, indent=2, ensure_ascii=True)
(args.output / "ISO-Manifest.json").write_text(manifest_text + "\n", encoding="utf-8")
(args.output / "SHA256SUMS.txt").write_text(
    "".join(f"{p['sha256']}  {p['name']}\n" for p in parts)
    + f"{whole.hexdigest()}  {iso_name}\n",
    encoding="ascii",
)
template = Path(__file__).with_name("Reconstruct-Android-TV-ISO.cmd.in").read_text(encoding="ascii")
if template.count("__MANIFEST_JSON__") != 1:
    raise SystemExit("Unexpected template manifest placeholder count")
script = template.replace("__MANIFEST_JSON__", manifest_text)
# cmd.exe expects CRLF line endings for a double-clickable Windows batch file.
(args.output / "Reconstruct-Android-TV-ISO.cmd").write_bytes(script.replace("\n", "\r\n").encode("ascii"))
print(f"Verified {total} bytes and {len(parts)} parts; SHA-256 {whole.hexdigest()}")
