"""Split a variable font into a regular and a bold file.

split-font FONT INDEX FAMILY DIRECTORY: writes FAMILY to DIRECTORY, or nothing
if the font is not variable and so has files of its own for its weights.
"""

import subprocess
import sys
from pathlib import Path

from fontTools.ttLib import TTFont

STYLES = {"Regular": 400, "Bold": 700}
# Family, unique ID, full, PostScript and typographic family names
NAMES = {1: "{0}", 3: "{0} {1}", 4: "{0} {1}", 6: "{2}-{1}", 16: "{0}"}


def split(path, index, family, directory):
    for style, weight in STYLES.items():
        font = TTFont(path, fontNumber=index)
        if "fvar" not in font:
            return
        axes = {axis.axisTag: axis for axis in font["fvar"].axes}
        place = {tag: axis.defaultValue for tag, axis in axes.items()}
        if "wght" in axes:
            axis = axes["wght"]
            place["wght"] = min(max(weight, axis.minValue), axis.maxValue)
        output = Path(directory) / f"{family.lower().replace(' ', '-')}-{style}.ttf"
        # fontTools could do this too, but takes minutes for a Chinese font
        subprocess.run(
            [
                "hb-subset",
                f"--face-index={index}",
                "--unicodes=*",
                "--glyphs=*",
                "--layout-features=*",
                "--layout-scripts=*",
                "--name-IDs=*",
                "--notdef-outline",
                "--instance=" + ",".join(f"{tag}={at}" for tag, at in place.items()),
                f"--output-file={output}",
                path,
            ],
            check=True,
        )
        font = TTFont(output, recalcBBoxes=False, recalcTimestamp=False)

        names = font["name"]
        names.names = [name for name in names.names if name.nameID not in (17, 25)]
        for name in names.names:
            if name.nameID in NAMES:
                pattern = NAMES[name.nameID]
                name.string = pattern.format(family, style, family.replace(" ", ""))
            elif name.nameID == 2:
                name.string = style
        bold = style == "Bold"
        font["OS/2"].usWeightClass = weight
        font["OS/2"].fsSelection = 0x20 if bold else 0x40
        font["head"].macStyle = 1 if bold else 0
        font.save(output)


if __name__ == "__main__":
    split(sys.argv[1], int(sys.argv[2]), sys.argv[3], sys.argv[4])
