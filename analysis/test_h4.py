import csv
from io import StringIO
import json
import unittest

import h4


def item(destination='학교', ri='가리', town='가면', city='가군', action='EVACUATE'):
    target = dict(sigungu=city, eupmyeon=town, ri=ri, riNumbered=False)
    return dict(targets=[target], targetGroups=[], action=action, mode='명령',
                destinationName=destination, destinationVague=False, evidence='대피')


def review(key, *items, time='2025-03-01T09:00:00+09:00', correction=False):
    return dict(msg_id=key, issued_at=time, received_region='가군', body='학교 공원 대피',
                reviewer_action='|'.join(dict.fromkeys(i['action'] for i in items)),
                reviewer_is_correction=str(correction).lower(), reviewer_instructions_json=json.dumps(items))


def calculate(*records, mapping='msg_id,sender\na,A\nb,A\nc,A\n'):
    source = StringIO()
    writer = csv.DictWriter(source, fieldnames=h4.metrics.REVIEW_FIELDS)
    writer.writeheader()
    writer.writerows(records)
    source.seek(0)
    return h4.measure(h4.read_instructions(source, h4.read_senders(StringIO(mapping))))


class H4Tests(unittest.TestCase):
    def test_window_and_distinct_instructions(self):
        broad = item('공원', None)
        broad['targets'] *= 2
        total, pairs = calculate(review('b', broad, time='2025-03-02T00:00:00Z', correction=True),
                                 review('a', item(), item('공원')))
        self.assertEqual((total, len(pairs)), (2, 2))
        self.assertEqual([p['first_instruction_index'] for p in pairs], [0, 1])
        self.assertEqual(pairs[0]['interval_minutes'], 1440)
        self.assertEqual(pairs[0]['destination_changed'], 'true')
        self.assertEqual(pairs[1]['destination_changed'], 'false')
        self.assertEqual(calculate(review('a', item()), review('b', broad, time='2025-03-02T00:00:01Z')), (0, []))

    def test_no_overlap_or_different_sender(self):
        for target in (item(ri='나리'), item(town='나면'), item(city='나군'), item(town=None, ri=None)):
            self.assertEqual(calculate(review('a', item()), review('b', target, correction=True)), (0, []))
        self.assertEqual(calculate(review('a', item()), review('b', item('공원')), mapping='msg_id,sender\na,A\nb,B'), (0, []))

    def test_unknown_destination_and_later_correction(self):
        total, pairs = calculate(review('a', item(), correction=True), review('b', item(None)),
                                 review('c', item(None, action='LIFT'), correction=True, time='2025-03-01T00:00:30Z'))
        self.assertEqual(total, 3)
        self.assertEqual([p['interval_minutes'] for p in pairs], [0.5, 0.5])
        self.assertTrue(all(p['is_correction'] == 'true' and p['destination_changed'] == 'false' for p in pairs))
        self.assertIn('해당 없음', h4.markdown(0, []))

    def test_fail_closed(self):
        for mapping in ('msg_id,sender\na,A\na,B', 'msg_id,sender\na, ', 'msg_id,sender\nb,A', 'msg_id,sender,x\na,A,B'):
            with self.assertRaises(ValueError):
                calculate(review('a', item()), mapping=mapping)
        with self.assertRaisesRegex(ValueError, 'human review incomplete'):
            calculate(review('a'))
        with self.assertRaisesRegex(ValueError, 'destinationName'):
            calculate(review('a', item('미기재')))


if __name__ == '__main__':
    unittest.main()
