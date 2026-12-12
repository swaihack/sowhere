import json
import unittest

from e1 import score, report


def instruction(action="EVACUATE", mode="명령", name="회관"):
    return {"action": action, "mode": mode, "targets": [], "destinationName": name, "destinationVague": False}


def reviewed(action, items=None, correction=""):
    return {"reviewer_action": action, "reviewer_is_correction": correction,
            "reviewer_instructions_json": json.dumps(items) if items is not None else ""}


def predicted(items, correction=False):
    return {"extraction": {"instructions": items, "isCorrection": correction}}


class E1Test(unittest.TestCase):
    def test_holdout_only_partial_review_and_no_response(self):
        gold = {"1": reviewed("EVACUATE", [instruction()], "false"), "2": reviewed("INFO"), "dev": reviewed("")}
        ai = {"1": predicted([instruction(mode="권고")]), "2": {"extraction": None}}
        correct, total, errors = score(gold, ai, ["1", "2"])
        self.assertEqual((correct["action"], total["action"]), (1, 2))
        self.assertEqual((correct["mode"], total["mode"]), (0, 1))
        self.assertEqual((correct["destination"], total["destination"]), (1, 1))
        self.assertEqual(errors["미생성·형식 오류"], 1)
        self.assertIn("50.0%", report(correct, total, errors))

    def test_instruction_order_does_not_change_the_score(self):
        gold_items = [instruction(name="회관 A"), instruction(name="회관 B", mode="권고")]
        gold = {"1": reviewed("EVACUATE", gold_items, "true")}
        correct, total, _ = score(gold, {"1": predicted(gold_items[::-1], True)}, ["1"])
        self.assertEqual(correct, total)

    def test_swapping_attributes_does_not_pass_full_match(self):
        gold_items = [instruction(name="회관 A"), instruction(name="회관 B", mode="권고")]
        swapped = [instruction(name="회관 B"), instruction(name="회관 A", mode="권고")]
        correct, total, _ = score({"1": reviewed("EVACUATE", gold_items, "false")}, {"1": predicted(swapped)}, ["1"])
        self.assertEqual(correct["destination"], total["destination"])
        self.assertEqual(correct["full"], 0)

    def test_rejects_unreviewed_rows_and_missing_ai_ids(self):
        with self.assertRaisesRegex(ValueError, "missing in review CSV or AI JSONL"):
            score({"1": reviewed("INFO")}, {}, ["1"])
        with self.assertRaisesRegex(ValueError, "human review 1"):
            score({"1": reviewed("")}, {"1": {"extraction": None}}, ["1"])


if __name__ == "__main__":
    unittest.main()
