"""Draw the badges of `badges/`: one SVG for each verdict of each axis.

Run it after changing a label, a verdict or a colour below:

    python3 tools/render_badges.py

Shields.io draws each badge, so that it sits well beside a README's other badges. The ASTRA
mark, `tools/badge-logo.svg`, is `logo/astra-compact-dark.svg` of astra-project/brand without
its title, description and class names. Shields.io embeds it as an image, which a README doesn't
show in an SVG that comes from a repository, so it is put back as the paths it is made of.
"""

from __future__ import annotations

import base64
import re
import urllib.parse
import urllib.request
from pathlib import Path

# The label and two of the levels have colours of astra-project/brand, tokens/colors.json.
# The brand has no green and no red: the green is this action's own, at the tone of the
# Lightcone palette, and the red is that palette's danger colour.
GROUND = "221F20"  # dark.ground: the label, under the mark for dark grounds
MET = "4B7A3B"  # fern green: the axis is met
PART = "4E5A70"  # light.link, blue ink: it is met in part
UNMET = "A45A43"  # Lightcone wax red: it isn't met
UNKNOWN = "4C4747"  # dark.rule: it isn't known

# axis: (label, {verdict: (message, colour)}). The verdict names the file, and is the value
# of the action's output.
BADGES = {
    "validity": ("ASTRA", {"valid": ("valid", MET), "invalid": ("invalid", UNMET)}),
    "data": (
        "data",
        {
            "public": ("public", MET),
            "restricted": ("restricted", PART),
            "unavailable": ("unavailable", UNMET),
            "unknown": ("unknown", UNKNOWN),
        },
    ),
    "repo": (
        "repo",
        {
            "open": ("open", MET),
            "no-license": ("no license", PART),
            "no-topic": ("no topic", PART),
            "private": ("private", UNMET),
            "unknown": ("unknown", UNKNOWN),
        },
    ),
    # The data and the repository in one word.
    "fair": (
        "FAIR",
        {
            "yes": ("yes", MET),
            "partly": ("partly", PART),
            "no": ("no", UNMET),
            "unknown": ("unknown", UNKNOWN),
        },
    ),
}

ROOT = Path(__file__).resolve().parent.parent
LOGO = (ROOT / "tools" / "badge-logo.svg").read_text(encoding="utf-8")


def text(part: str) -> str:
    """A label or a message in a Shields.io address, where `-` and `_` separate."""
    return urllib.parse.quote(part.replace("-", "--").replace("_", "__").replace(" ", "_"))


def render(label: str, message: str, colour: str) -> str:
    logo = urllib.parse.quote(base64.b64encode(LOGO.encode()).decode(), safe="")
    address = (
        f"https://img.shields.io/badge/{text(label)}-{text(message)}-{colour}"
        f"?labelColor={GROUND}&logo=data:image/svg%2Bxml;base64,{logo}"
    )
    request = urllib.request.Request(address, headers={"User-Agent": "astra-action"})
    with urllib.request.urlopen(request, timeout=30) as response:
        svg = response.read().decode("utf-8")
    image = re.search(r'<image x="(\d+)" y="(\d+)" width="(\d+)" height="(\d+)" href="[^"]*"/>', svg)
    paths = re.fullmatch(r"<svg [^>]*>(.*)</svg>\s*", LOGO, re.S)
    if image is None or paths is None:
        raise SystemExit(f"{label} {message}: not the badge, or the logo, this tool expects")
    x, y, width, height = image.groups()
    mark = f'<svg x="{x}" y="{y}" width="{width}" height="{height}" viewBox="0 0 32 32">{paths[1]}</svg>'
    return svg.replace(image[0], mark) + "\n"


def main() -> None:
    for axis, (label, verdicts) in BADGES.items():
        folder = ROOT / "badges" / axis
        folder.mkdir(parents=True, exist_ok=True)
        for verdict, (message, colour) in verdicts.items():
            (folder / f"{verdict}.svg").write_text(render(label, message, colour), encoding="utf-8")
            print(f"badges/{axis}/{verdict}.svg")


if __name__ == "__main__":
    main()
