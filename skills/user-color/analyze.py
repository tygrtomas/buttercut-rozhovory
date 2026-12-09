#!/usr/bin/env python3
"""Measure exposure and white balance per clip, after the conversion LUT.

For each video: 3 frames (10 / 50 / 90 % of the duration) -> lut3d ->
signalstats. Prints a Czech table and writes JSON with per-frame stats and
advice for Lumetri (exposure in stops, Temperature, Tint). The advice is a
starting point for the colorist, not a final grade.

  python3 analyze.py libraries/<lib>/color/slog3_neutral.cube /abs/C4805.MP4 ... --json report.json
  python3 analyze.py --rec709 /abs/clip.mp4 --json report.json   # footage already Rec.709
"""
import argparse
import json
import math
import os
import shutil
import subprocess
import sys

def _buttercut_root():
    # Skills may be symlinked in from the rozhovory/ overlay: walk up to ButterCut.
    d = os.path.dirname(os.path.realpath(__file__))
    while not os.path.exists(os.path.join(d, 'lib', 'buttercut', 'library.rb')) and d != '/':
        d = os.path.dirname(d)
    return d


ROOT = _buttercut_root()
KEYS = ('YAVG', 'YLOW', 'YHIGH', 'YMIN', 'YMAX', 'UAVG', 'VAVG', 'SATAVG')
TARGET_LUMA = 0.42  # average display luma for a well-exposed interview frame


def tool(name):
    local = os.path.join(ROOT, 'dependencies', name)
    return local if os.access(local, os.X_OK) else (shutil.which(name) or sys.exit(f'{name} not found'))


def duration(video):
    out = subprocess.run([tool('ffprobe'), '-v', 'error', '-show_entries', 'format=duration',
                          '-of', 'csv=p=0', video], capture_output=True, text=True, check=True)
    return float(out.stdout.strip())


def _lut_filter(lut):
    return "lut3d=file='%s'," % lut.replace('\\', '/').replace("'", r"'\''") if lut else ''


def frame_stats(video, t, lut):
    vf = f'{_lut_filter(lut)}scale=640:-2,format=yuv444p,signalstats,metadata=print:file=-'
    out = subprocess.run([tool('ffmpeg'), '-v', 'error', '-ss', f'{t:.3f}', '-i', video,
                          '-frames:v', '1', '-vf', vf, '-f', 'null', '-'],
                         capture_output=True, text=True, check=True)
    stats = {}
    for line in out.stdout.splitlines():
        if line.startswith('lavfi.signalstats.'):
            k, _, v = line[len('lavfi.signalstats.'):].partition('=')
            if k in KEYS:
                stats[k] = float(v)
    return stats


def advise(s):
    """8-bit limited-range signalstats -> Lumetri-style hints."""
    y = max(0.02, (s['YAVG'] - 16) / 219)
    stops = 1.5 * math.log2(TARGET_LUMA / y)
    stops = 0.0 if abs(stops) < 0.2 else round(max(-3.0, min(3.0, stops)), 1)
    u, v = (s['UAVG'] - 128) / 112, (s['VAVG'] - 128) / 112
    warmth, magenta = v - u, (u + v) / 2
    temp = 0 if abs(warmth) < 0.02 else int(round(max(-60, min(60, -warmth * 150))))
    tint = 0 if abs(magenta) < 0.02 else int(round(max(-60, min(60, -magenta * 150))))
    warnings = []
    if s.get('YHIGH', 0) >= 228:
        warnings.append('velká plocha přepalu ve světlech (YHIGH ≥ 228) — stáhnout Highlights/Whites')
    elif s.get('YMAX', 0) >= 235:
        warnings.append('lokální přepal (okna, světla) — obvykle OK')
    if s.get('YLOW', 255) <= 18:
        warnings.append('slité stíny (YLOW ≤ 18) — zvednout Shadows/Blacks')
    if stops >= 1.0:
        warnings.append('výrazně podexponováno')
    if stops <= -1.0:
        warnings.append('výrazně přeexponováno')
    return {'exposure_stops': stops, 'temperature_hint': temp, 'tint_hint': tint,
            'luma': round(y, 3), 'warnings': warnings}


def analyze(video, lut):
    d = duration(video)
    frames = []
    for pct in (0.1, 0.5, 0.9):
        t = d * pct
        frames.append({'t': round(t, 2), **frame_stats(video, t, lut)})
    avg = {k: round(sum(f[k] for f in frames if k in f) / len(frames), 2) for k in KEYS if k in frames[0]}
    return {'path': video, 'duration': round(d, 2), 'lut': lut, 'frames': frames,
            'avg': avg, 'advice': advise(avg)}


def main():
    p = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    p.add_argument('inputs', nargs='+', help='[lut.cube] video [video ...]')
    p.add_argument('--rec709', action='store_true', help='footage is already Rec.709; no LUT argument')
    p.add_argument('--json', help='write the full report here')
    a = p.parse_args()
    lut, videos = (None, a.inputs) if a.rec709 else (a.inputs[0], a.inputs[1:])
    if not a.rec709 and (not lut.endswith('.cube') or not videos):
        p.error('first argument must be the conversion .cube, followed by videos (or use --rec709)')
    report = {}
    print(f'{"klip":28} {"expozice":>9} {"teplota":>8} {"tint":>6}  poznámky')
    for v in videos:
        r = analyze(os.path.abspath(v), lut and os.path.abspath(lut))
        report[os.path.basename(v)] = r
        ad = r['advice']
        print(f'{os.path.basename(v):28} {ad["exposure_stops"]:>+8.1f}EV {ad["temperature_hint"]:>+8d} '
              f'{ad["tint_hint"]:>+6d}  {"; ".join(ad["warnings"]) or "OK"}')
    if a.json:
        os.makedirs(os.path.dirname(os.path.abspath(a.json)), exist_ok=True)
        with open(a.json, 'w') as f:
            json.dump(report, f, ensure_ascii=False, indent=2)


if __name__ == '__main__':
    main()
