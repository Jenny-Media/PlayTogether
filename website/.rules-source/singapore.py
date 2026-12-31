"""Illustrated Singapore reference. All scoring outcomes are in the document."""
from pathlib import Path

FIELDS = {
    'title', 'rack', 'suits', 'honors', 'flowers', 'animals',
    'cat', 'mouse', 'chicken', 'centipede', 'first', 'second', 'when',
    'deal', 'later', 'total', 'opening', 'miss', 'question', 'pairs',
    'seat_title', 'winds', 'flower_example',
}


def tile(face, art=False):
    if art:
        face = f'<svg viewBox="0 0 64 72"><use href="#sg-{face}"/></svg>'
    return f'<span aria-hidden="true" class="sg-tile">{face}</span>'


def inventory(local):
    artwork = Path(__file__).with_name('singapore.svg').read_text(encoding='utf-8').strip()
    groups = [
        ('suits', 108, tile('dots', True) + tile('萬') + tile('bamboo', True)),
        ('honors', 28, tile('東') + tile('中')),
        ('flowers', 8, tile('梅') + tile('春')),
        ('animals', 4, tile('cat', True) + tile('mouse', True)),
    ]
    items = '\n'.join(
        f'          <div><dt>{faces}<span>{local[key]}</span></dt><dd>× {count}</dd></div>'
        for key, count, faces in groups
    )
    return f"""
        {artwork}
        <h3 class="sg-heading">{local['rack']}</h3>
        <dl class="sg-rack">
{items}
        </dl>"""


def scoring(local):
    return f"""
        <div class="rules-example sg-flowers">
          <h3>{local['seat_title']}</h3>
          <p><strong>{local['winds']}</strong></p>
          <p>{local['flower_example']}</p>
        </div>"""


def choice(local, group, options):
    labels = []
    for i, key in enumerate(options):
        icon = tile(key, True) if group != 'when' else ''
        checked = ' checked' if i == 0 else ''
        labels.append(
            f'<label><input type="radio" name="{group}" value="{key}"{checked}>'
            f'<span>{icon}{local[key]}</span></label>'
        )
    return (f'<fieldset class="sg-{group}"><legend>{local[group]}</legend>'
            f'<div>{"".join(labels)}</div></fieldset>')


def exercise(local):
    return f"""        <p>{local['pairs']}</p>
        <div class="sg-exercise">
          <h3>{local['example_title']}</h3>
          <div class="sg-controls" hidden>
            {choice(local, 'first', ('cat', 'chicken'))}
            {choice(local, 'second', ('mouse', 'centipede'))}
            {choice(local, 'when', ('deal', 'later'))}
          </div>
          <div role="status" aria-atomic="true">
            <div class="sg-on-deal"><strong>{local['total']} <b>12</b></strong><p>{local['opening']}</p></div>
            <div class="sg-on-draw"><strong>{local['total']} <b>6</b></strong><p>{local['example']}</p></div>
            <div class="sg-miss"><strong>{local['total']} <b>0</b></strong><p>{local['miss']}</p></div>
          </div>
        </div>"""
