"""Render one HKMA classical hand. All four explanations work without scripts."""

FIELDS = set("""
    question base tile dots red method discard draw faan short short_note dots_note red_note both_note
    gain payments reference scale points one each total exceptions print
""".split())

# Base 100, regular wins only. Index by final faan (including any self-draw bonus).
DISCARD = {3: 32, 4: 64, 5: 96, 6: 128, 7: 192, 8: 256, 9: 384, 10: 512}


# Draw the honors in the same coordinate space as the suits so browser
# minimum font sizes cannot push the characters onto neighboring tiles.
HONORS = {
    '東': 'M1 6H25 M4 10H22V20H4Z M4 15H22 M13 2V30 M12 20Q9 25 1 28 M14 20Q17 25 25 28',
    '南': 'M2 6H24 M13 2V10 M3 30V10H23V27Q23 30 18 29 M9 12L11 17 M17 12L15 17 M6 17H20 M6 22H20 M13 17V29',
    '中': 'M3 23V9H23V23 M3 21H23 M13 2V30',
}


def tile(face):
    if face in HONORS:
        color = '#ae281f' if face == '中' else '#17272e'
        weight = 2.8 if face == '中' else 2
        marks = (f'<path d="{HONORS[face]}" stroke="{color}" stroke-width="{weight}" '
                 'stroke-linejoin="round" fill="none"/>')
    elif face == 'dots':
        marks = ''.join(
            f'<circle cx="{x}" cy="{y}" r="3.3" stroke="{color}" stroke-width="2" fill="none"/>'
            for x, y, color in [(6, 7, '#075341'), (20, 7, '#19446d'), (13, 16, '#b22e27'),
                                (6, 25, '#19446d'), (20, 25, '#075341')]
        )
    else:
        stems = {2: [(13, 9), (13, 23)], 3: [(13, 9), (7, 23), (19, 23)],
                 4: [(7, 9), (19, 9), (7, 23), (19, 23)]}
        marks = ''.join(f'<path transform="translate({x} {y})" stroke="#075341" stroke-width="2.5" '
                        'd="M0-6V6M-3-5H3M-3 0H3M-3 5H3"/>' for x, y in stems[face])
    return f'<span class="hk-tile"><svg viewBox="0 0 26 32">{marks}</svg></span>'


def lesson(local):
    def group(faces, key=''):
        finish = f'<span class="hk-final" data-face="{key}">{tile(faces[0])}</span>' if key else ''
        return '<span class="hk-set">' + ''.join(map(tile, faces)) + finish + '</span>'

    def choice(name, first, second):
        return f"""<fieldset>
              <legend>{local[name]}</legend>
              <div>
                <label><input type="radio" name="{name}" value="{first}" checked><span>{local[first]}</span></label>
                <label><input type="radio" name="{name}" value="{second}"><span>{local[second]}</span></label>
              </div>
            </fieldset>"""

    cases = []
    for face, source, note in [('dots', 'discard', 'short_note'), ('dots', 'draw', 'dots_note'),
                               ('red', 'discard', 'red_note'), ('red', 'draw', 'both_note')]:
        faan = 2 + (face == 'red') + (source == 'draw')
        payment = DISCARD.get(faan, 0)
        gain = payment // 2 * 3 if source == 'draw' else payment
        result = local['gain'].format(n=gain) if gain else local['short']
        cases.append(f"""            <div class="hk-case" data-case="{face}-{source}">
              <div class="hk-scenario">{local[face]} · {local[source]}</div>
              <strong>{local['faan'].format(n=faan)} · {result}</strong>
              <p>{local[note].format(share=payment // 2)}</p>
            </div>""")
    outcomes = '\n'.join(cases)
    labels = [local[key] for key in ('points', 'one', 'each', 'total')]
    headings = ''.join(f'<th scope="col">{label}</th>' for label in labels)

    def payment_row(faan, amount):
        cells = []
        for index, value in enumerate((faan, amount, amount // 2, amount // 2 * 3)):
            tag, attrs = ('th', ' scope="row"') if index == 0 else ('td', '')
            cells.append(f'<{tag}{attrs}><span class="hk-cell-label" aria-hidden="true">{labels[index]}</span>'
                         f'<span class="hk-amount">{value}</span></{tag}>')
        return '              <tr>' + ''.join(cells) + '</tr>'

    rows = '\n'.join(payment_row(n, amount) for n, amount in DISCARD.items())
    return f"""        <div id="three-faan">
          <div class="hk-header">
            <span>{local['scale']}</span>
            <button type="button" class="hk-print" hidden>{local['print']}</button>
          </div>
          <div class="hk-hand">
            <h3>{local['example_title']}</h3>
            <p>{local['example']}</p>
            <div class="hk-rack" aria-hidden="true">
              <div>{group([2, 3, 4])}{group('東東東')}{group('南南南')}</div>
              <div>{group(['dots', 'dots'], 'dots')}{group('中中', 'red')}</div>
            </div>
            <p>{local['base']}</p>
            <div class="hk-controls" hidden>
              {choice('tile', 'dots', 'red')}
              {choice('method', 'discard', 'draw')}
            </div>
            <div class="hk-results" role="status" aria-atomic="true">
{outcomes}
            </div>
          </div>
          <div id="payments">
            <h3 id="hk-payment-title">{local['payments']}</h3>
            <p>{local['reference']}</p>
            <table aria-labelledby="hk-payment-title">
              <thead><tr>{headings}</tr></thead>
              <tbody>
{rows}
              </tbody>
            </table>
            <p>{local['exceptions']}</p>
          </div>
        </div>"""
