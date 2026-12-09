# Run: python3 -m unittest discover -s skills/user-color -p 'test_*.py'
import os
import sys
import tempfile
import unittest

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import make_lut  # noqa: E402
import analyze  # noqa: E402

SIZE = 33


def ire(cv10):
    """S-Log3 10-bit code value -> LUT input (legal range mapped to 0..1)."""
    return (cv10 - 64) / 876


class SLog3Curve(unittest.TestCase):
    def test_middle_grey_decodes_to_018(self):
        self.assertAlmostEqual(make_lut.slog3_to_linear(ire(420)), 0.18, places=3)

    def test_black_decodes_to_zero(self):
        self.assertAlmostEqual(make_lut.slog3_to_linear(ire(95)), 0.0, places=3)

    def test_curve_is_monotonic(self):
        vals = [make_lut.slog3_to_linear(i / 100) for i in range(101)]
        self.assertTrue(all(b > a for a, b in zip(vals, vals[1:])))


class Conversion(unittest.TestCase):
    def test_middle_grey_lands_mid_display(self):
        r, g, b = make_lut.transform((ire(420),) * 3, look='neutral', convert=True)
        for v in (r, g, b):
            self.assertGreater(v, 0.40)
            self.assertLess(v, 0.48)

    def test_neutral_grey_stays_neutral(self):
        r, g, b = make_lut.transform((ire(420),) * 3, look='neutral', convert=True)
        self.assertAlmostEqual(r, g, places=3)
        self.assertAlmostEqual(g, b, places=3)

    def test_bright_input_is_bright(self):
        out = make_lut.transform((0.9, 0.9, 0.9), look='neutral', convert=True)
        self.assertTrue(all(v > 0.9 for v in out))

    def test_outputs_clamped(self):
        for rgb in [(0, 0, 0), (1, 1, 1), (1, 0, 0), (0, 0, 1)]:
            for look in make_lut.LOOKS:
                out = make_lut.transform(rgb, look=look, convert=True)
                self.assertTrue(all(0.0 <= v <= 1.0 for v in out), (rgb, look, out))

    def test_look_only_neutral_is_identity(self):
        for rgb in [(0.1, 0.5, 0.9), (0.42, 0.42, 0.42)]:
            out = make_lut.transform(rgb, look='neutral', convert=False)
            for a, b in zip(rgb, out):
                self.assertAlmostEqual(a, b, places=6)

    def test_warmer_temp_raises_red_over_blue(self):
        r, _, b = make_lut.transform((0.5, 0.5, 0.5), look='neutral', convert=False, temp=10)
        self.assertGreater(r, b)

    def test_exposure_plus_one_brightens(self):
        base = make_lut.transform((ire(420),) * 3, look='neutral', convert=True)
        up = make_lut.transform((ire(420),) * 3, look='neutral', convert=True, exposure=1)
        self.assertGreater(up[1], base[1])


class CubeFile(unittest.TestCase):
    def test_cube_header_and_size(self):
        with tempfile.TemporaryDirectory() as d:
            path = os.path.join(d, 'x.cube')
            make_lut.write_cube(path, size=SIZE, look='clean', convert=True, title='test')
            with open(path) as f:
                lines = f.read().splitlines()
        self.assertIn('LUT_3D_SIZE 33', lines)
        data = [l for l in lines if l and (l[0].isdigit() or l[0] == '-')]
        self.assertEqual(len(data), SIZE ** 3)
        self.assertEqual(len(data[0].split()), 3)


class AnalyzeAdvice(unittest.TestCase):
    def test_dark_neutral_frame_suggests_more_exposure(self):
        a = analyze.advise({'YAVG': 60, 'YLOW': 25, 'YHIGH': 110, 'YMAX': 140, 'UAVG': 128, 'VAVG': 128})
        self.assertGreater(a['exposure_stops'], 0)
        self.assertEqual(a['temperature_hint'], 0)

    def test_warm_cast_suggests_cooler_temperature(self):
        a = analyze.advise({'YAVG': 110, 'YLOW': 30, 'YHIGH': 190, 'YMAX': 230, 'UAVG': 118, 'VAVG': 140})
        self.assertLess(a['temperature_hint'], 0)

    def test_clipped_highlights_flagged(self):
        a = analyze.advise({'YAVG': 150, 'YLOW': 40, 'YHIGH': 234, 'YMAX': 235, 'UAVG': 128, 'VAVG': 128})
        self.assertIn('přepal', ' '.join(a['warnings']))


if __name__ == '__main__':
    unittest.main()
