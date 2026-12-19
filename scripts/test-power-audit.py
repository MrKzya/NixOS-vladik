import runpy
import unittest
from pathlib import Path

audit = runpy.run_path(str(Path(__file__).with_name("power-audit.py")))
compare = audit["compare"]
LOG = "PM: suspend entry (deep)\nACPI: PM: Waking up from system sleep state S3"


def row(seconds, awake, wh, success):
    return dict(boot="same", elapsed=seconds, awake=awake, cpu_total=seconds, cpu_idle=0,
                success=success, fail=0, external={"AC": 0}, batteries=[
                    dict(name="BAT0", wh=wh, status="Discharging", source="energy_now")])


class Measurements(unittest.TestCase):
    def setUp(self):
        self.start = row(90, 90, 40, 4)
        self.end = row(3695, 95, 39.5, 5)

    def test_cpu_deltas(self):
        before = {(1, 0): ("a", 100), (2, 0): ("a", 0), (3, 0): ("b", 50)}
        after = {(1, 0): ("a", 200), (2, 0): ("a", 50), (3, 1): ("b", 900)}
        self.assertEqual(audit["busiest"](before, after, 2, 100), {"a": 75.0})
        self.start["cpu0_idle_us"] = {"C7": 20, "C1": None, "C3": 70}
        self.end["cpu0_idle_us"] = {"C7": 4000020, "C1": 60, "C3": 1}
        self.assertEqual(compare(self.start, self.end)["cpu0_idle_percent"], {"C7": 80.0})

    def test_s3(self):
        out = compare(self.start, self.end, 60, LOG)
        self.assertTrue(out["single_s3"])
        self.assertFalse(out["short_sleep"])
        self.assertEqual(out["sleep_estimate_w"], .5)

    def test_early_wake(self):
        out = compare(self.start, row(3695, 3600, 39, 5), 60, LOG)
        self.assertTrue(out["short_sleep"] and out["excess_awake"])
        self.assertNotIn("sleep_estimate_w", out)

    def test_missing_evidence(self):
        for end, log in [(self.end, ""), (dict(self.end, success=6), LOG),
                         (dict(self.end, fail=1), LOG), (self.end, "PM: suspend entry (s2idle)")]:
            self.assertFalse(compare(self.start, end, 60, log)["single_s3"])

    def test_interval(self):
        self.start["counters"] = {"intr": 100}
        self.end["counters"] = {"intr": 200}
        self.assertEqual(compare(self.start, self.end)["intr_per_awake_s"], 20)
        early = compare(self.start, self.end, 120, LOG)
        self.assertTrue(early["short_sleep"])
        self.assertNotIn("sleep_estimate_w", early)
        self.end["external"]["AC"] = None
        self.assertNotIn("interval_w", compare(self.start, self.end))

    def test_mains_and_reboot(self):
        self.end["external"]["AC"] = 1
        self.assertNotIn("interval_w", compare(self.start, self.end, 60, LOG))
        with self.assertRaises(ValueError):
            compare(self.start, dict(self.end, boot="other"))


if __name__ == "__main__":
    unittest.main()
