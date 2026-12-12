import csv
import importlib
from io import StringIO
import json
from pathlib import Path
import subprocess
import sys
from tempfile import TemporaryDirectory
import unittest

from h9_firms import aggregate, write_summary

metrics = importlib.import_module("04_metrics")

BODY = "길안면 백자리 주민은 길안초등학교로 대피. 나머지 주민은 안전한 곳으로 이동."
BROAD = "경상북도 안동시"


def target(sigungu="안동시", eupmyeon="길안면", ri="백자리", numbered=False):
    return {"sigungu": sigungu, "eupmyeon": eupmyeon, "ri": ri, "riNumbered": numbered}


def detail(action="EVACUATE", targets=(), destination=None, vague=False):
    return {"targets": list(targets), "targetGroups": ["주민"], "action": action, "mode": "명령",
            "destinationName": destination, "destinationVague": vague, "evidence": "주민은"}


def message(msg_id, actions="INFO", instructions=None, *, correction=None, region=BROAD,
            issued="2025-03-23 00:15:00+09:00"):
    return {**dict.fromkeys(metrics.REVIEW_FIELDS, ""), "msg_id": msg_id, "issued_at": issued,
            "received_region": region, "body": BODY, "reviewer_action": actions,
            "reviewer_is_correction": correction if correction is not None else ("false" if instructions else ""),
            "reviewer_instructions_json": json.dumps(instructions, ensure_ascii=False) if instructions is not None else ""}


def review_csv(*records):
    content = StringIO(newline="")
    writer = csv.DictWriter(content, fieldnames=metrics.REVIEW_FIELDS)
    writer.writeheader()
    writer.writerows(records)
    content.seek(0)
    return content


def synthetic_firms():
    raw = StringIO("acq_date,acq_time,satellite,instrument\n"
                   "2025-03-22,1521,C,VIIRS\n"
                   "2025-03-22,1500,B,VIIRS\n"
                   "2025-03-22,1500,A,VIIRS\n"
                   "2025-03-22,1500,A,VIIRS\n"
                   "2025-03-22,1520,A,VIIRS\n")
    result = StringIO(newline="")
    write_summary(result, aggregate(raw))
    result.seek(0)
    return result


class ReviewTest(unittest.TestCase):
    def test_all_blank_and_partially_labeled_reviews_are_incomplete(self):
        for records, reason in [
            ((message("1", ""), message("2", " ")), "2 missing reviewer_action"),
            ((message("1"), message("2", "")), "1 missing reviewer_action"),
            ((message("1", "GATHER", correction="false"),), "missing correction flag or detailed instructions"),
            ((message("1", "LIFT", correction="true"),), "missing correction flag or detailed instructions"),
            ((message("1", "EVACUATE", [detail()], correction=""),), "missing correction flag or detailed instructions"),
        ]:
            with self.subTest(reason=reason), self.assertRaisesRegex(ValueError, reason):
                metrics.read_reviews(review_csv(*records))

    def test_invalid_actions_correction_and_timestamps_are_rejected(self):
        for actions in ("evacuate", "INFO|INFO", "INFO|", "INFO/GATHER"):
            with self.subTest(actions=actions), self.assertRaisesRegex(ValueError, "allowed actions"):
                metrics.read_reviews(review_csv(message("1", actions)))
        with self.assertRaisesRegex(ValueError, "must be true or false"):
            metrics.read_reviews(review_csv(message("1", correction="yes")))
        with self.assertRaisesRegex(ValueError, "must include a UTC offset"):
            metrics.read_reviews(review_csv(message("1", issued="2025-03-23 00:00")))
        with self.assertRaisesRegex(ValueError, "duplicate msg_id"):
            metrics.read_reviews(review_csv(message(" 1"), message("1")))

    def test_detail_schema_and_original_evidence_are_enforced(self):
        valid = detail(targets=[target()])
        raw = json.dumps([valid], ensure_ascii=False)
        for payload, reason in [
            ("{", "not valid JSON"),
            ("[]", "nonempty array"),
            (json.dumps(valid), "nonempty array"),
            (raw.replace('"mode":', '"mode": "권고", "mode":'), "duplicate object key"),
            (raw.replace('false', 'NaN'), "non-JSON constant"),
            (json.dumps([{**valid, "extra": 1}]), "documented instruction fields"),
            (json.dumps([{**valid, "action": "INFO"}]), "actions must agree"),
            (json.dumps([{**valid, "mode": "기타"}]), "unknown action or mode"),
            (json.dumps([{**valid, "evidence": "없는 표현"}]), "evidence must be copied"),
            (json.dumps([{**valid, "evidence": " "}]), "evidence must be a nonblank"),
            (json.dumps([{**valid, "destinationName": "미기재 학교"}]), "copied from the message body"),
            (json.dumps([{**valid, "destinationName": "길안초등학교", "destinationVague": True}]), "null if vague"),
            (json.dumps([{**valid, "destinationVague": 1}]), "must be a boolean"),
            (json.dumps([{**valid, "targetGroups": [None]}]), "array of nonblank strings"),
            (json.dumps([{**valid, "targets": {}}]), "targets must be an array"),
            (json.dumps([{**valid, "targets": [{"sigungu": "안동시"}]}]), "documented target fields"),
            (json.dumps([{**valid, "targets": [target(ri=None, numbered=True)]}]), "requires a ri"),
            (json.dumps([{**valid, "targets": [target(ri="백자1리", numbered=True)]}]), "omit administrative village numbering"),
        ]:
            with self.subTest(reason=reason, payload=payload), self.assertRaisesRegex(ValueError, reason):
                record = message("1", "EVACUATE", [valid])
                record["reviewer_instructions_json"] = payload
                metrics.read_reviews(review_csv(record))

    def test_correction_only_review_is_valid_but_not_an_evacuation(self):
        reviews = metrics.read_reviews(review_csv(message("1", "LIFT", [detail("LIFT")], correction="true")))
        self.assertEqual(metrics.measure(reviews).evacuation_total, 0)
        self.assertEqual(metrics.ratio(0, 0), "0/0 (산출 불가)")

    def test_h1_and_h2_use_message_counts_and_only_evacuation_instructions(self):
        other = "경상북도 청송군"
        reviews = metrics.read_reviews(review_csv(
            message("1", "EVACUATE|GATHER", [detail(targets=[target(numbered=True)], destination="길안초등학교"),
                                            detail("GATHER", targets=[target("청송군", "진보면", None)], vague=True)],
                    region=f"{other} 전체, {BROAD}, {BROAD}"),
            message("2", "EVACUATE", [detail(targets=[target()])], region=f"{BROAD} 길안면, {other}"),
            message("3", "GATHER", [detail("GATHER", targets=[target(BROAD, None, "백자리")])]),
            message("4", "EVACUATE|STAY_INDOOR", [detail(targets=[target(eupmyeon="수상동", ri=None)]),
                                                detail("STAY_INDOOR", [target()], "길안초등학교")]),
            message("5", "EVACUATE", [detail(vague=True)], region=f"{BROAD} 길안면, 대구광역시 전체, 경상북도 포항시 남구"),
            message("6", "INFO"),
        ))
        self.assertEqual(metrics.measure(reviews), metrics.Metrics(
            evacuation_total=5, h1_total=4, h1_narrow=2,
            h1_by_region={BROAD: (2, 3), other: (1, 2)}, h2_unspecified=4, h2_mixed=1,
        ))


class FirmsJoinTest(unittest.TestCase):
    def test_h9_combines_tied_sensors_and_uses_half_open_intervals_without_rounding(self):
        reviews = metrics.read_reviews(review_csv(*[
            message(str(index), "GATHER", [detail("GATHER")], issued=issued)
            for index, issued in enumerate([
                "2025-03-22 23:59:59+09:00",  # before the window
                "2025-03-23 00:00+09:00",     # exact first boundary
                "2025-03-22T15:19:59Z",       # one second before interior boundary
                "2025-03-23 00:20+09:00",     # exact interior boundary
                "2025-03-23 00:21+09:00",     # exact last boundary (excluded)
                "2025-03-23 00:21:01+09:00",  # after the window
            ])
        ], message("info", issued="2025-03-23 00:20+09:00")))
        join = metrics.join_h9(reviews, metrics.read_firms(synthetic_firms()))
        self.assertEqual(join.interval_counts, (2, 1))
        self.assertEqual((join.before_first, join.at_or_after_last), (1, 2))
        self.assertEqual(sum(join.interval_counts) + join.before_first + join.at_or_after_last, 6)
        output = StringIO(newline="")
        metrics.write_h9(output, join)
        output.seek(0)
        rows = list(csv.DictReader(output))
        self.assertEqual(rows[0], {
            "acquired_at_utc": "2025-03-22T15:00+00:00", "acquired_at_kst": "2025-03-23T00:00+09:00",
            "detection_count": "3", "sensor_count": "2", "interval_end_utc": "2025-03-22T15:20+00:00",
            "interval_end_kst": "2025-03-23T00:20+09:00", "interval_minutes": "20", "evacuation_messages": "2",
        })
        self.assertEqual((rows[1]["interval_minutes"], rows[1]["evacuation_messages"]), ("1", "1"))
        self.assertEqual((rows[2]["detection_count"], rows[2]["interval_end_kst"], rows[2]["evacuation_messages"]),
                         ("1", "", ""))
        report = metrics.markdown(len(reviews), metrics.measure(reviews), join)
        for expected in ("구간 내: **3건**", "첫 관측 분 전 제외: **1건**", "이후 제외: **2건**", "고유 위성 통과"):
            self.assertIn(expected, report)

    def test_invalid_firms_groups_fail(self):
        header = ",".join(metrics.FIRMS_FIELDS) + "\n"
        obs = "2025-03-22T15:00+00:00,2025-03-23T00:00+09:00,A,VIIRS,1\n"
        for payload, reason in [
            (obs, "two distinct"),
            (obs + obs, "duplicate minute/satellite/instrument"),
            (obs.replace("T00:00+09", "T01:00+09"), "same instant"),
            (obs.replace("15:00+", "15:00:01+").replace("T00:00+", "T00:00:01+"), "aligned to a minute"),
            (obs.replace(",1\n", ",0\n"), "positive integer"),
            (obs.replace(",1\n", "\n"), "wrong number of CSV columns"),
        ]:
            with self.subTest(reason=reason), self.assertRaisesRegex(ValueError, reason):
                metrics.read_firms(StringIO(header + payload))


class CommandTest(unittest.TestCase):
    def setUp(self):
        directory = TemporaryDirectory()
        self.addCleanup(directory.cleanup)
        root = Path(directory.name)
        self.review, self.firms, self.report, self.join = (root / name for name in
                                                           ("review.csv", "firms.csv", "report.md", "join.csv"))
        self.firms.write_text(synthetic_firms().getvalue(), encoding="utf-8")

    def run_metrics(self, report=None):
        return subprocess.run([sys.executable, "-B", str(metrics.ROOT / "04_metrics.py"),
                               "--review", str(self.review), "--firms", str(self.firms),
                               "--output", str(report or self.report), "--h9-output", str(self.join)],
                              capture_output=True, text=True, check=False)

    def test_blank_input_leaves_review_untouched_and_no_output(self):
        original = review_csv(message("1", "")).getvalue()
        self.review.write_text(original, encoding="utf-8-sig", newline="")
        before = self.review.read_bytes()
        result = self.run_metrics()
        self.assertEqual(result.returncode, 1)
        self.assertIn("human review incomplete", result.stderr)
        self.assertFalse(self.report.exists() or self.join.exists())
        self.assertEqual(self.review.read_bytes(), before)

    def test_validated_inputs_generate_readable_outputs_without_overwriting(self):
        self.review.write_text(review_csv(message("1", "EVACUATE", [detail(targets=[target()])])).getvalue(),
                               encoding="utf-8-sig", newline="")
        before = self.review.read_bytes()
        self.assertEqual(self.run_metrics(self.review).returncode, 1)
        self.assertEqual(self.review.read_bytes(), before)
        self.assertFalse(self.join.exists())
        result = self.run_metrics()
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertEqual(self.review.read_bytes(), before)
        report = self.report.read_text(encoding="utf-8")
        for phrase in ("1/1 (100.0%)", "H4 보류", "filtered.csv", "H7 보류", "ASOS"):
            self.assertIn(phrase, report)
        first_report, first_join = self.report.read_bytes(), self.join.read_bytes()
        result = self.run_metrics()
        self.assertEqual(result.returncode, 1)
        self.assertIn("output already exists", result.stderr)
        self.assertEqual((self.report.read_bytes(), self.join.read_bytes()), (first_report, first_join))


if __name__ == "__main__":
    unittest.main()
