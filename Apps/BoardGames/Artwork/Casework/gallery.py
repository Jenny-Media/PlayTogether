"""Assemble an offline comparison from native QA captures and current mobile art."""

import argparse
import base64
import json
from pathlib import Path

from PIL import Image, ImageChops

from verify import ART, CASES, LOCK, ROOT, fingerprint, image, require

NAMES = {"junqi": "军棋", "xiangqi": "中国象棋", "star": "跳棋",
         "gomoku": "五子棋", "chess": "国际象棋", "go": "围棋"}
VIEWS = {"home": "Vision Pro · Home", "window": "Vision Pro · Window", "vision": "Vision Pro · Free",
         "phone": "iPhone", "ipad": "iPad"}
REFERENCES = ROOT / "References"
NOTES = {
    "junqi": "Red and blue trays match the first two seats. Face-down pieces share one neutral back.",
    "xiangqi": "Compare 砲 in black and 炮 in red on warm pearwood. Check both sets of numbers on the light wood, including the ones behind the raised pieces.",
    "star": "The trays and playing marbles use the same six agates. Check the white symbols on orange and teal.",
    "gomoku": "Both views use the same stone profile. Grid lines should disappear beneath the stones.",
    "chess": "Boxwood and blackwood in the case and on the spatial board. The overhead view keeps readable silhouettes.",
    "go": "Slate and shell on the kaya board. Compare the reflections on both colors in a populated position.",
}
ZOOM = """
<dialog aria-labelledby="detail"><button type="button">Close</button><img alt=""><p id="detail"></p></dialog>
<script>
const dialog = document.querySelector('dialog');
for (const image of document.querySelectorAll('figure img')) {
    const button = document.createElement('button');
    button.setAttribute('aria-label', 'Enlarge ' + image.alt);
    image.replaceWith(button);
    button.append(image);
    button.onclick = () => {
        dialog.querySelector('img').src = image.src;
        dialog.querySelector('p').textContent = image.alt;
        dialog.showModal();
    };
}
dialog.onclick = () => dialog.close();
</script>"""


def frame(path, label):
    encoded = base64.b64encode(path.read_bytes()).decode()
    mime = "png" if path.suffix == ".png" else "jpeg"
    return f'<img loading="lazy" alt="{label}" src="data:image/{mime};base64,{encoded}">'


def change_fraction(before, after):
    """Ignore small differences in antialiasing. Review larger changes visually."""
    with Image.open(before) as a, Image.open(after) as b:
        require(a.size == b.size, f"{after.name}: capture framing changed")
        diff = ImageChops.difference(a.convert("RGB"), b.convert("RGB"))
        # A pixel counts once if any channel changes by more than 32/255.
        r, g, blue = diff.split()
        counts = ImageChops.lighter(ImageChops.lighter(r, g), blue).histogram()
        return sum(counts[33:]) / sum(counts)


def build(output, captures):
    output.mkdir(parents=True, exist_ok=True)
    refs = json.loads(LOCK.read_text()) if LOCK.exists() else {}
    current = fingerprint()
    changed = sorted(k for k in refs.keys() | current.keys() if refs.get(k) != current.get(k))
    rows = []
    drift = []
    missing = []
    lost = []

    def figure(name, file, label):
        base = REFERENCES / file
        shot = captures / file if captures else base
        lost_reference = not base.is_file() and f"Artwork/Casework/References/{file}" in refs
        if lost_reference:
            lost.append(file)
            label += " · Approved reference missing"
        if not shot.is_file():
            if captures:
                missing.append(file)
            message = "Capture missing" if captures else ("Comparison unavailable" if lost_reference else "Reference pending")
            preview = f'<div class="pending">{message}</div>'
        else:
            if captures and base.is_file():
                delta = change_fraction(base, shot)
                label += f" · {delta:.1%} changed"
                if delta > 0.01:
                    drift.append(file)
            elif captures and not lost_reference:
                label += " · First capture, awaiting approval"
            preview = frame(shot, name + " " + label)
        return f"<figure>{preview}<figcaption>{label}</figcaption></figure>"

    for game in CASES:
        name = NAMES[game]
        views = [figure(name, f"{prefix}-{game}.jpg", label) for prefix, label in VIEWS.items()]
        pieces = "".join(frame(image(key), key) for key in ART[game] if key != "GoKaya")
        detail = ""
        if game == "junqi":
            detail = '<div class="extra">'
            for file, caption in [("teams.jpg", "四国军棋 · iOS, 360 pt"),
                                  ("spatial-teams.jpg", "四国军棋 · visionOS")]:
                detail += figure(name, file, caption)
            detail += ('<p>Two viewpoints on the same deployment. Orange sees blue’s ranks. '
                       'Red sees green’s. Opposing ranks stay hidden.</p></div>')
        rows.append(f'<section id="{game}"><h2>{name}</h2><p>{NOTES[game]}</p><div class="grid">{"".join(views)}</div>'
                    f'<div class="pieces">{pieces}</div>{detail}</section>')
    status = "New simulator captures against the recorded references." if captures else "Recorded simulator views."
    if changed:
        status += " The inputs or exports changed. Refresh the native views before approval."
    links = "".join(f'<a href="#{key}">{label}</a>' for key, label in NAMES.items())
    (output / "index.html").write_text(f"""<!doctype html><html lang="en"><meta charset="utf-8">
<meta name="viewport" content="width=device-width,initial-scale=1"><title>同桌棋院 · Six sets</title>
<style>
*{{box-sizing:border-box}}body{{margin:auto;padding:3%;max-width:1540px;background:#f7f5ee;color:#203730;font:16px/1.5 system-ui}}
h1{{font:500 clamp(32px,5vw,60px) Georgia,serif;margin:10px 0}}h2{{margin:12px 0}}a{{color:inherit;text-decoration:none}}
nav{{position:sticky;top:0;background:#f7f5ee;padding:14px 0;display:flex;gap:18px;overflow:auto;white-space:nowrap}}
section{{scroll-margin-top:56px;border-top:1px solid #bfc7ba;padding:12px 0 30px}}
.grid{{display:grid;grid-template-columns:repeat(5,1fr);gap:14px}}
figure{{margin:0;text-align:center;font-weight:550;font-size:14px}}
figure button{{display:block;border:none;padding:0;width:100%;background:none;cursor:zoom-in}}
figure img{{width:100%;display:block;border-radius:12px;object-fit:contain}}
.pending{{display:grid;place-items:center;aspect-ratio:1;border:1px dashed #82968e;border-radius:12px}}
.grid figure{{display:flex;flex-direction:column;justify-content:center}}
figcaption{{margin-top:8px}}
dialog{{border:none;border-radius:18px;background:#f7f5ee;color:inherit;text-align:center;padding:16px;cursor:zoom-out}}
dialog img{{display:block;border-radius:10px;max-width:80vw;max-height:76vh}}
dialog p{{margin:10px 0 0}}dialog button{{border:none;border-radius:16px;padding:.5em 1em;color:white;background:#203730;cursor:pointer;margin-bottom:12px}}
dialog::backdrop{{background:#102620c9}}
.pieces,.extra{{display:flex;flex-wrap:wrap;gap:9px;align-items:center;margin-top:14px}}
.pieces img{{width:min(13vw,72px);max-height:72px;object-fit:contain}}
.extra figure{{width:min(100%,400px)}}.extra p{{max-width:34ch;padding:0 16px}}
@media(max-width:800px){{.grid{{grid-template-columns:repeat(2,1fr)}}}}
</style><body><strong>同桌棋院 &nbsp; / &nbsp; ARTWORK REVIEW</strong><h1>From the case to the board</h1>
<p>{status} The strip below each row shows the current exported pieces before live markings.</p>
<nav>{links}</nav>{"".join(rows)}{ZOOM}</body></html>""")
    require(not lost, "Missing approved references: " + ", ".join(lost))
    require(not missing, "Missing native captures: " + ", ".join(missing))
    require(not drift, "Review native changes above 1% of pixels: " + ", ".join(drift))


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--output", required=True, type=Path)
    parser.add_argument("--captures", type=Path, help="Folder of fresh, identically framed simulator views")
    args = parser.parse_args()
    build(args.output, args.captures)
