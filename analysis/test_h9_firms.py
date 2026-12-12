import csv
from io import StringIO
import unittest

from h9_firms import COLUMNS, DEFAULT_INPUT, aggregate, write_summary


HEADER = "acq_date,acq_time,satellite,instrument\n"
OUTPUT = DEFAULT_INPUT.parent.parent / "out" / "h9_firms_detections.csv"


def summarized(text: str) -> list[dict[str, str]]:
    out = StringIO()
    write_summary(out, aggregate(StringIO(text)))
    return list(csv.DictReader(StringIO(out.getvalue())))


class FirmsTest(unittest.TestCase):
    def test_groups_by_sensor_and_minute_and_sorts(self):
        rows = summarized(HEADER +
                          "2025-03-22,0423,N,VIIRS\n"
                          "2025-03-22,0422,N,VIIRS\n"
                          "2025-03-22,422,N,VIIRS\n"
                          "2025-03-22,0422,N,MODIS\n"
                          "2025-03-22,0422,X,VIIRS\n")
        self.assertEqual(list(rows[0]), list(COLUMNS))
        self.assertEqual([(r["satellite"], r["instrument"], r["detection_count"]) for r in rows],
                         [("N", "MODIS", "1"), ("N", "VIIRS", "2"), ("X", "VIIRS", "1"), ("N", "VIIRS", "1")])
        self.assertEqual(rows[0]["acquired_at_utc"], "2025-03-22T04:22+00:00")
        self.assertEqual(rows[0]["acquired_at_kst"], "2025-03-22T13:22+09:00")
        self.assertEqual(rows[-1]["acquired_at_kst"], "2025-03-22T13:23+09:00")

    def test_korean_midnight_rollover_and_midnight_utc(self):
        rows = summarized(HEADER + "2025-03-22,1500,N,VIIRS\n2025-03-23,0,N,VIIRS\n")
        self.assertEqual([r["acquired_at_kst"] for r in rows],
                         ["2025-03-23T00:00+09:00", "2025-03-23T09:00+09:00"])

    def test_rejects_bad_timestamps_and_malformed_rows(self):
        for row in ("2025-02-30,0422,N,VIIRS", "2025-03-22,2400,N,VIIRS", "2025-03-22,0460,N,VIIRS",
                    "2025-03-22,4:22,N,VIIRS", "2025-03-22,00000,N,VIIRS", "20250322,0422,N,VIIRS",
                    "2025-03-22,0422,,VIIRS", "2025-03-22,0422,N", "2025-03-22,0422,N,VIIRS,extra"):
            with self.subTest(row=row):
                with self.assertRaisesRegex(ValueError, "line 2:"):
                    summarized(HEADER + row + "\n")

    def test_rejects_missing_duplicate_headers_and_no_observations(self):
        with self.assertRaisesRegex(ValueError, "missing columns"):
            summarized("acq_date,acq_time\n")
        with self.assertRaisesRegex(ValueError, "duplicate CSV columns"):
            summarized(HEADER.rstrip() + ",acq_date\n")
        with self.assertRaisesRegex(ValueError, "no FIRMS detection rows"):
            summarized(HEADER)

    def test_checked_in_result_can_be_regenerated_from_firms(self):
        with DEFAULT_INPUT.open(encoding="utf-8-sig", newline="") as source:
            counts = aggregate(source)
        self.assertEqual(sum(counts.values()), 1607)
        self.assertEqual(len(counts), 14)
        out = StringIO()
        write_summary(out, counts)
        self.assertEqual(out.getvalue(), OUTPUT.read_text(encoding="utf8"))


if __name__ == "__main__":
    unittest.main()
