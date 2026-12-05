"""Apply the TV settings while preserving the base vendor's codec entries."""
import sys
import xml.etree.ElementTree as ET

base = ET.parse(sys.argv[1]).getroot()
profile = ET.parse(sys.argv[2]).getroot()
if base.tag != "MediaCodecs" or profile.tag != "MediaCodecs":
    raise SystemExit("Unexpected vendor codec XML")
for group in profile:
    destination = base.find(group.tag)
    if destination is None:
        destination = ET.SubElement(base, group.tag)
    for entry in group:
        existing = next((item for item in destination
                         if item.tag == entry.tag and item.get("name") == entry.get("name")), None)
        if existing is None:
            destination.append(entry)
        elif entry.tag == "Domain":
            existing.set("enabled", "true")
        elif ET.tostring(existing, encoding="unicode").strip() != ET.tostring(entry, encoding="unicode").strip():
            raise SystemExit(f"Conflicting codec override: {entry.get('name')}")
ET.indent(base)
print(ET.tostring(base, encoding="unicode"))
