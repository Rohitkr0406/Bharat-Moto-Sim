"""Small synthetic captures protect the ride gate against false passes."""
import contextlib
import io
import unittest

from tools.phone_perf import summarize, timestamp


def record(t, event):
    return f"12-30 12:00:{t:02}.100 100 123 I godot : PERF {event}"


class RideTests(unittest.TestCase):
    tick = "tick fps=45 worst_ms=30 physics_ms=3 process_ms=22 draw_calls=420 tris=310000"

    def result_for(self, extra):
        first = record(2, self.tick)
        lines = [first, first, record(3, extra), record(4, self.tick)]
        with contextlib.redirect_stdout(io.StringIO()):
            return summarize("\n".join(lines), timestamp("12:00:00.100"), 4)

    def test_deduplicates_snapshots(self):
        self.assertEqual(self.result_for("chunk cell=(2, 1) attach_us=4200"), 0)

    def test_hitch_between_ticks(self):
        self.assertEqual(self.result_for("hitch t_ms=171 wall_ms=63.92"), 1)

    def test_interruptions(self):
        for marker in ["event tree_paused", "event app_background", "BENCH START"]:
            self.assertEqual(self.result_for(marker), 2)
