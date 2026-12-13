import os
from pathlib import Path
import sys

from PIL import ImageGrab


def capture(pid_file, output):
    pid = Path(pid_file).read_text().strip()
    variables = dict(
        item.split(b"=", 1)
        for item in Path(f"/proc/{pid}/environ").read_bytes().split(b"\0")
        if b"=" in item
    )
    os.environ["XAUTHORITY"] = os.fsdecode(variables[b"XAUTHORITY"])
    display = os.fsdecode(variables[b"DISPLAY"])
    with ImageGrab.grab(xdisplay=display) as image:
        image.save(output)


if __name__ == "__main__":
    capture(*sys.argv[1:])
