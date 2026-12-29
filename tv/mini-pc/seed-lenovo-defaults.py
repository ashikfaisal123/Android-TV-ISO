"""Apply the public ISO defaults to the captured Arc preferences."""

import argparse
import xml.etree.ElementTree as ET


def seed_defaults(path):
    prefs = ET.parse(path)
    root = prefs.getroot()
    defaults = {
        "uhdpaper_enabled": ("boolean", "true"),
        "arc_saver_background": ("string", "UHD Paper"),
        "video_folder_home_enabled": ("boolean", "false"),
        "time_based_wallpaper_enabled": ("boolean", "false"),
        "unsplash_slideshow_enabled": ("boolean", "false"),
        "reddit_wallpaper_enabled": ("boolean", "false"),
        "openverse_slideshow_enabled": ("boolean", "false"),
    }
    for key, (kind, value) in defaults.items():
        name = f"flutter.{key}"
        node = root.find(f"*[@name='{name}']")
        if node is not None:
            root.remove(node)
        node = ET.SubElement(root, kind, name=name)
        if kind == "string":
            node.text = value
        else:
            node.set("value", value)

    provider = root.find("*[@name='flutter.wallpaper_provider_uuid']")
    if provider is not None:
        root.remove(provider)
    ET.indent(prefs)
    prefs.write(path, encoding="utf-8", xml_declaration=True)


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("prefs")
    seed_defaults(parser.parse_args().prefs)
