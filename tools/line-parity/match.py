"""Compare the Korean and English screenshots of the same screens.

Usage: python3 match.py <ko-capture-dir> <en-capture-dir> [--json out.json]
1. Layout: every text row of a screen should sit at the same height and share an edge
   or its middle in both languages. The first row that does not is where they part.
2. Copy: for each bilingual pair of the Swift sources found on a screen in both languages,
   reports line counts, the last line's fill relative to the block's widest line, and
   rule violations.
"""
import difflib, glob, json, os, re, subprocess, sys

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.abspath(os.path.join(HERE, '../..'))
HANGUL = re.compile('[가-힣]')

def literals(src):
    """(start, end, text) of every string literal, with interpolations left as written."""
    out, i = [], 0
    while i < len(src):
        if src.startswith('//', i):
            i = src.find('\n', i) % (len(src) + 1)
        elif src.startswith('"""', i):
            i = src.find('"""', i + 3) + 3
        elif src[i] == '"':
            j, depth = i + 1, 0
            while src[j] != '"' or depth:
                if src[j] == '\\' and src[j + 1] == '(' or depth and src[j] == '(':
                    depth += 1; j += src[j] == '\\'
                elif src[j] == '\\':
                    j += 1
                elif depth and src[j] == ')':
                    depth -= 1
                j += 1
            out.append((i, j + 1, src[i + 1:j])); i = j + 1
        else:
            i += 1
    return out

def norm(s):
    s = re.sub(r'\\\(.*?\)', '\x00', s)            # interpolation -> wildcard marker
    s = s.replace('\\n', ' ').replace("\\'", "'").replace('\\"', '"')
    return re.sub(r'\s+', '', s).replace('’', "'").lower()

def pairs():
    """Korean text followed by its English: language.text, Copy, labelled pairs, joined with +."""
    out = []
    for path in sorted(glob.glob(f'{ROOT}/GlassTable/Sources/**/*.swift', recursive=True) + glob.glob(f'{ROOT}/GlassTableDrills/Sources/**/*.swift', recursive=True)):
        src = open(path, encoding='utf-8').read()
        texts = []
        for start, end, text in literals(src):
            if texts and re.fullmatch(r'\s*\+\s*', src[texts[-1][1]:start]):
                texts[-1] = (texts[-1][0], end, texts[-1][2] + text)
            else:
                texts.append((start, end, text))
        for (start, end, ko), (after, _, en) in zip(texts, texts[1:]):
            if not HANGUL.search(ko) or HANGUL.search(en) or not re.fullmatch(r'\s*,\s*(\w+:\s*)?', src[end:after]):
                continue
            if len(norm(ko).replace('\x00', '')) < 4:  # too short to locate reliably
                continue
            out.append({'file': os.path.relpath(path, ROOT), 'line': src.count('\n', 0, start) + 1, 'ko': ko, 'en': en})
    return out

def ocr(files):
    res = subprocess.run([os.path.join(HERE, '.build-ocr-lines'), *files], capture_output=True, check=True).stdout
    return {os.path.basename(p['file']): sorted([l for l in p['lines'] if l['conf'] > 0.3], key=lambda l: (l['y'], l['x'])) for p in json.loads(res)}

def similar(a, b):
    if '\x00' in a:  # interpolated: every literal chunk must appear in order
        parts = [p for p in a.split('\x00') if p]
        pos = 0
        for p in parts:
            best = max(range(len(b) + 1), key=lambda i: difflib.SequenceMatcher(None, p, b[i:i + len(p)]).ratio(), default=0)
            if difflib.SequenceMatcher(None, p, b[best:best + len(p)]).ratio() < 0.8 or best < pos:
                return 0
            pos = best + len(p)
        return 0.9 if abs(len(b) - pos) <= 12 else 0
    return difflib.SequenceMatcher(None, a, b).ratio()

def find(target, lines):
    """Smallest run of consecutive OCR lines (shared left edge) matching target."""
    best = None
    for i, first in enumerate(lines):
        run, text = [first], norm(first['text'])
        for j in range(i, len(lines)):
            if j > i:
                l = lines[j]
                prev = run[-1]
                if l['y'] <= prev['y'] + prev['h'] * 0.5 or abs(l['x'] - first['x']) > 25:
                    continue  # same row or a different column
                if l['y'] - (prev['y'] + prev['h']) > prev['h'] * 0.9:
                    break
                run.append(l); text += norm(l['text'])
            if len(text) > len(target.replace('\x00', '')) * 1.3 + 30:
                break
            s = similar(target, text)
            if s >= 0.86 and (best is None or s > best[0]):
                best = (s, list(run))
    return best[1] if best else None

def measure(run):
    widest = max(l['w'] for l in run)
    return {'lines': len(run), 'last': round(run[-1]['w'] / widest, 2), 'text': [l['text'] for l in run], 'x': run[0]['x'], 'widest': widest, 'w': [l['w'] for l in run], 'h': [l['h'] for l in run]}

# Card ranks, lone digits and symbols are drawn, not written: OCR reads them now and then.
DRAWN = re.compile(r'(?:10|[0-9AKQJXO]|[^\w])+', re.I)

def rows(lines):
    """OCR lines grouped into rows: (middle height, line height, [(left, right, text), ...])."""
    out = []
    for l in sorted(lines, key=lambda l: l['y'] + l['h'] / 2):
        if DRAWN.fullmatch(l['text']) or len(norm(l['text'])) < 2:
            continue
        mid, part = l['y'] + l['h'] / 2, (l['x'], l['x'] + l['w'], l['text'])
        if out and abs(mid - out[-1][0]) < min(l['h'], out[-1][1]) * 0.5:
            out[-1][2].append(part)
        else:
            out.append((mid, l['h'], [part]))
    return out

def aligned(r, o):
    """Every text of the row with fewer texts shares an edge or its middle with one opposite."""
    few, many = sorted((r[2], o[2]), key=len)
    def near(a, b):
        return min(abs(a[0] - b[0]), abs(a[1] - b[1]), abs(a[0] + a[1] - b[0] - b[1]) / 2) <= r[1] * 0.6
    return all(any(near(a, b) for b in many) for a in few)

def layout(ko, en):
    """Rows of one language with no partner at the same height, and partners out of line."""
    a, b = rows(ko), rows(en)
    def partner(r, others):
        near = min(others, key=lambda o: abs(o[0] - r[0]), default=None)
        return near if near and abs(near[0] - r[0]) < max(r[1], near[1]) * 0.5 else None
    lost = [('ko', r) for r in a if not partner(r, b)] + [('en', r) for r in b if not partner(r, a)]
    moved = [(r, o) for r in a if (o := partner(r, b)) and not aligned(r, o)]
    return sorted(lost, key=lambda x: x[1][0]), moved

def words(row):
    return '  '.join(text for _, _, text in sorted(row[2]))

def main():
    ko_dir, en_dir = sys.argv[1], sys.argv[2]
    names = sorted(n for n in set(os.listdir(ko_dir)) & set(os.listdir(en_dir)) if n.endswith('.png'))
    ko, en = ocr([f'{ko_dir}/{n}' for n in names]), ocr([f'{en_dir}/{n}' for n in names])
    same = 0
    for n in names:
        lost, moved = layout(ko[n], en[n])
        same += not lost and not moved
        if lost:
            print(f"* {n[:-4]}: {len(lost)} rows at other heights, first {lost[0][0]} \"{words(lost[0][1])[:60]}\" at {int(lost[0][1][0])}")
        for r, o in moved[:3]:
            print(f"* {n[:-4]}: no shared edge \"{words(r)[:40]}\" / \"{words(o)[:40]}\" at {int(r[0])}")
    print(f"{same} of {len(names)} screens keep every text row in place")
    found = []
    for p in pairs():
        nk, ne = norm(p['ko']), norm(p['en'])
        for n in names:
            rk = find(nk, ko[n]); 
            if not rk: continue
            re_ = find(ne, en[n])
            if not re_: continue
            mk, me = measure(rk), measure(re_)
            issues = []
            if mk['lines'] != me['lines']: issues.append(f"lines ko {mk['lines']} / en {me['lines']}")
            for lang, m in (('ko', mk), ('en', me)):
                if m['lines'] > 1 and m['last'] < 0.5: issues.append(f"{lang} last {int(m['last'] * 100)}%")
            if mk['lines'] == me['lines'] > 1 and abs(mk['last'] - me['last']) > 0.25: issues.append(f"end width ko {int(mk['last'] * 100)}% / en {int(me['last'] * 100)}%")
            found.append({**p, 'screen': n[:-4], 'ko_m': mk, 'en_m': me, 'issues': issues})
    # one row per source pair (first screen where it appears), keeping issues from any screen
    by = {}
    for r in found:
        k = (r['file'], r['line'], r['ko'])
        if k not in by or (r['issues'] and not by[k]['issues']): by[k] = r
    uniq = list(by.values())
    bad = [r for r in uniq if r['issues']]
    print(f"{len(names)} screens, {len(uniq)} source pairs located, {len(bad)} with violations")
    for r in sorted(bad, key=lambda r: (r['file'], r['line'])):
        print(f"- {r['file']}:{r['line']} [{r['screen']}] {'; '.join(r['issues'])}\n    KO: {' / '.join(r['ko_m']['text'])}\n    EN: {' / '.join(r['en_m']['text'])}")
    if '--json' in sys.argv:
        json.dump(uniq, open(sys.argv[sys.argv.index('--json') + 1], 'w'), ensure_ascii=False, indent=1)

if __name__ == '__main__':
    main()
