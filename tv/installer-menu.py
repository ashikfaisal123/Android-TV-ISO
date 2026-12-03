"""Add the interactive installer to the pinned ISO's normal and loopback menus."""
import re
import sys
from pathlib import Path

menu = Path(sys.argv[1]).read_text()
menu = re.sub(r'^menuentry "Secure Boot:[^"\n]*" \{\n[^}]*\}\n?', '', menu, flags=re.M)
entry = re.search(r'^menuentry "LineageOS" \{\n.*?^\}', menu, re.M | re.S)
if entry is None or "pc.live=1" not in entry[0] or "set default=0" not in menu:
    sys.exit("Unsupported upstream live menu")
installer = entry[0].replace('"LineageOS"', '"Install Android TV to internal SSD"', 1)
installer = installer.replace("pc.live=1", "pc.live=1 androidboot.tvinstaller=1", 1)
live = menu[entry.start():].replace('menuentry "LineageOS"', 'menuentry "Try Android TV 17 from USB"', 1)
print(menu[:entry.start()] + installer + "\n\n" + live, end="")
