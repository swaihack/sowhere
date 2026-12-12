import csv
import importlib
from pathlib import Path
from tempfile import TemporaryDirectory
import unittest

sheet = importlib.import_module("03_review_sheet")


def alert(msg_id, body):
    return {**dict.fromkeys(sheet.FIELDS, ""), "msg_id": msg_id, "body": body}


class ReviewTest(unittest.TestCase):
    def test_h6_counts_each_message_once_and_reports_overlap(self):
        rows = [alert("1", "등산객 등산객 방문객"), alert("2", "관광객"), alert("3", "일반 안내")]
        total, counts, overlaps = sheet.h6_counts(rows)
        self.assertEqual(total, 2)
        self.assertEqual(counts, {"등산객": 1, "방문객": 1, "관광객": 1})
        self.assertEqual(overlaps, 1)

    def test_review_preserves_messages_and_empty_human_fields(self):
        with TemporaryDirectory() as directory:
            path = Path(directory) / "review.csv"
            original = alert("30", '두 줄, "인용"\n다음 줄')
            sheet.write_review(path, [original])
            with path.open(encoding="utf-8-sig", newline="") as f:
                self.assertEqual(list(csv.DictReader(f)), [{**original, **dict.fromkeys(sheet.REVIEW_FIELDS, "")}])
            with self.assertRaises(FileExistsError):
                sheet.write_review(path, [])

    def test_rejects_duplicate_ids_and_formula_like_input(self):
        with TemporaryDirectory() as directory:
            path = Path(directory) / "input.csv"
            for rows, expected in [([alert("1", "안내"), alert("1", "알림")], "duplicate ID"),
                                   ([alert("1", " =1+1")], "formula-like cell")]:
                with self.subTest(expected=expected):
                    with path.open("w", encoding="utf-8", newline="") as f:
                        writer = csv.DictWriter(f, fieldnames=sheet.FIELDS)
                        writer.writeheader()
                        writer.writerows(rows)
                    with self.assertRaisesRegex(ValueError, expected):
                        sheet.read_alerts(path)


if __name__ == "__main__":
    unittest.main()
