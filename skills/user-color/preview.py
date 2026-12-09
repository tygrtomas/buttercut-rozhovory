#!/usr/bin/env python3
"""Before/after stills for picking a look: one frame per clip, the original
(log) and each LUT, laid out on a local HTML page (nahled.html).

  python3 preview.py --luts a.cube b.cube --out libraries/<lib>/color/nahledy /abs/C4805.MP4 ...
  python3 preview.py --luts a.cube --at 8.5 --out ... /abs/C4805.MP4
"""
import argparse
import html
import os
import subprocess

from analyze import duration, tool, _lut_filter


def still(video, t, lut, out_path):
    vf = f'{_lut_filter(lut)}scale=960:-2'
    subprocess.run([tool('ffmpeg'), '-v', 'error', '-y', '-ss', f'{t:.3f}', '-i', video,
                    '-frames:v', '1', '-vf', vf, '-q:v', '3', out_path], check=True)


def build(videos, luts, out_dir, at=None):
    os.makedirs(out_dir, exist_ok=True)
    sections = []
    for video in videos:
        base = os.path.splitext(os.path.basename(video))[0]
        t = at if at is not None else duration(video) * 0.5
        cells = []
        for label, lut in [('originál (log)', None)] + [(os.path.basename(l), l) for l in luts]:
            name = f'{base}__{os.path.splitext(label)[0].replace(" ", "_").replace("(", "").replace(")", "")}.jpg'
            still(video, t, lut and os.path.abspath(lut), os.path.join(out_dir, name))
            cells.append(f'<figure><img src="{html.escape(name)}"><figcaption>{html.escape(label)}</figcaption></figure>')
        sections.append(f'<h2>{html.escape(os.path.basename(video))} · {t:.1f} s</h2><div class="grid">{"".join(cells)}</div>')
    page = os.path.join(out_dir, 'nahled.html')
    with open(page, 'w') as f:
        f.write('<!DOCTYPE html><html lang="cs"><meta charset="utf-8"><title>Náhled barev</title>'
                '<style>body{font:15px -apple-system,sans-serif;background:#111;color:#eee;margin:24px}'
                '.grid{display:grid;grid-template-columns:repeat(auto-fill,minmax(420px,1fr));gap:12px}'
                'img{width:100%;display:block}figure{margin:0}figcaption{padding:6px 0;color:#aaa}</style>'
                f'<h1>Náhled barev</h1>{"".join(sections)}</html>')
    return page


def main():
    p = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    p.add_argument('videos', nargs='+')
    p.add_argument('--luts', nargs='+', required=True)
    p.add_argument('--out', required=True)
    p.add_argument('--at', type=float, help='seconds into each clip (default: middle)')
    a = p.parse_args()
    print(build([os.path.abspath(v) for v in a.videos], a.luts, a.out, a.at))


if __name__ == '__main__':
    main()
