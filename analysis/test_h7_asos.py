import unittest

from h7_asos import compare, kst_time, load_weather, markdown


def weather(station, tm, wind):
    return {"stnId": station, "tm": tm, "ws": wind}


def review(msg_id, time, region, action="EVACUATE", correction="false"):
    return {"msg_id": msg_id, "issued_at": time, "received_region": region,
            "reviewer_action": action, "reviewer_is_correction": correction}


class AsosTest(unittest.TestCase):
    def test_threshold_hour_denominators_multi_region_and_missing_data(self):
        start, end = map(kst_time, ("2025-03-22 00:00", "2025-03-22 03:00"))
        winds = load_weather([weather("136", "2025-03-22 00:00", "6.9"),
                              weather("136", "2025-03-22 01:00", "7"),
                              weather("136", "2025-03-22 02:00", "-99"),
                              weather("278", "2025-03-22 01:00", "8")])
        records = [review("1", "2025-03-21T15:30:00Z", "경상북도 안동시"),
                   review("2", "2025-03-22 01:10", "경상북도 안동시, 경상북도 의성군", correction="true"),
                   review("3", "2025-03-22 02:03", "경상북도 안동시"),
                   review("4", "2025-03-22 02:20", "경상북도 영양군"),
                   review("5", "2025-03-22 03:00", "경상북도 안동시", action="")]
        result = compare(records, winds, start, end)
        hours, alerts, corrections, intervals, no_station, no_weather = result
        self.assertEqual(hours["136", False], 1)
        self.assertEqual(hours["136", True], 1)
        self.assertEqual(alerts["136", False], 1)
        self.assertEqual(corrections["136", True], 1)
        self.assertEqual(alerts["278", True], 1)
        self.assertEqual(intervals["136", True], [40])
        self.assertEqual((no_station, no_weather), (1, 1))
        self.assertIn("1.000", markdown(result, start, end))

    def test_unreviewed_alert_is_not_counted_as_non_evacuation(self):
        start, end = map(kst_time, ("2025-03-22 00:00", "2025-03-22 01:00"))
        winds = load_weather([weather("136", "2025-03-22 00:00", "0")])
        with self.assertRaisesRegex(ValueError, "unreviewed alert 1"):
            compare([review("1", "2025-03-22 00:00", "안동시", action="")], winds, start, end)

    def test_invalid_or_duplicate_wind_is_rejected(self):
        entry = weather("136", "2025-03-22 00:00", "7")
        with self.assertRaisesRegex(ValueError, "duplicated or non-hourly"):
            load_weather([entry, entry])
        for wind in ("NaN", "-1", "Infinity"):
            with self.subTest(wind=wind), self.assertRaisesRegex(ValueError, "invalid wind reading"):
                load_weather([weather("136", "2025-03-22 00:00", wind)])


if __name__ == "__main__":
    unittest.main()
