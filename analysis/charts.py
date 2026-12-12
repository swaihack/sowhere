"""Render C-4 PNGs from measured data. Default: H6; select more with --only."""
from __future__ import annotations

import argparse
import csv
from functools import lru_cache
from importlib import import_module
from pathlib import Path
from statistics import median

from PIL import Image, ImageDraw, ImageFont

import h7_asos as asos
from h9_firms import KST

sheet = import_module('03_review_sheet')
metrics = import_module('04_metrics')
ROOT = Path(__file__).resolve().parent
FONTS = ('/System/Library/Fonts/AppleSDGothicNeo.ttc', 'Malgun.ttf',
         '/usr/share/fonts/truetype/nanum/NanumGothic.ttf',
         '/usr/share/fonts/opentype/noto/NotoSansCJK-Regular.ttc')
INK, MUTED, GREEN, BLUE, TRACK = '#132F38', '#496370', '#00796D', '#275EA7', '#E9EFF1'


class Chart:
    def __init__(self, font, title, subtitle, height, width=1440):
        self.font = font
        self.image = Image.new('RGB', (width, height), 'white')
        self.draw = ImageDraw.Draw(self.image)
        self.text(64, 74, title, 48, bold=True)
        self.text(64, 146, subtitle, 30, MUTED)
        self.draw.line((64, 198, width - 64, 198), TRACK, 3)

    @lru_cache(maxsize=16)
    def face(self, size, bold):
        index = 6 if bold and self.font.name == 'AppleSDGothicNeo.ttc' else 0
        return ImageFont.truetype(str(self.font), size, index=index)

    def text(self, x, y, value, size=28, color=INK, anchor='lm', bold=False):
        self.draw.text((x, y), str(value), color, self.face(size, bold), anchor=anchor)

    def bar(self, x, y, width, fraction, color=GREEN, height=36):
        self.draw.rectangle((x, y-height//2, x+width, y+height//2), TRACK)
        if fraction:
            self.draw.rectangle((x, y-height//2, x+width*fraction, y+height//2), color)

    def note(self, value):
        self.text(64, self.image.height - 55, value, 25, MUTED)
        return self.image


def bars(font, title, subtitle, rows, maximum, note):
    step = 118 if len(rows) <= 3 else 82
    chart = Chart(font, title, subtitle, 320 + step * len(rows))
    for i, (label, amount, display) in enumerate(rows):
        y = 210 + step * i + step // 2
        chart.text(64, y, label, 31, bold=True)
        chart.bar(350, y, 710, amount / maximum if maximum else 0)
        chart.text(1376, y, display, 32, GREEN, 'rm', True)
    return chart.note(note)


def h6(font, alerts):
    total, counts, overlaps = sheet.h6_counts(alerts)
    rows = [(word, counts[word], f'{counts[word]}건') for word in sheet.TERMS]
    return bars(font, 'H6   재난문자에 등장한 방문자 표현',
                f'전체 {len(alerts):,}건 중 {total:,}건에 세 단어 중 하나 이상이 포함됐습니다.',
                rows, max(counts.values(), default=0),
                f'본문에 같은 단어가 반복돼도 한 번만 집계했습니다. 두 단어 이상이 함께 나온 문자는 {overlaps}건입니다.')


def h1(font, result):
    if not result.h1_total:
        raise ValueError('H1 has no city/county denominator')
    rows = [(region, n / total, metrics.ratio(n, total))
            for region, (n, total) in result.h1_by_region.items()]
    rows.sort(key=lambda r: -r[1])
    return bars(font, 'H1   읍·면·리로 대상을 좁힌 대피·집결 문자',
                f'시·군 전체에 발송한 문자 기준   |   전체 {metrics.ratio(result.h1_narrow, result.h1_total)}',
                rows, 1, '여러 시·군에 보낸 문자는 해당 지역마다 한 번씩, 전체에서는 한 번만 집계했습니다.')


def h2(font, result):
    n, total = result.h2_unspecified, result.evacuation_total
    if not total:
        raise ValueError('H2 has no evacuation messages')
    rows = [(label, count, metrics.ratio(count, total)) for label, count in
            [('모두 미지정', n), ('하나 이상 지정', total - n)]]
    return bars(font, 'H2   집결지를 특정하지 않은 대피·집결 문자',
                f'대피·집결 문자 {total}건 중 {n}건은 구체적인 목적지가 없습니다.', rows, total,
                f'지정·미지정 지시가 함께 있는 문자 {result.h2_mixed}건은 하나 이상 지정한 쪽에 포함했습니다.')


PAIR_FIELDS = ('sender', 'first_msg_id', 'first_instruction_index', 'second_msg_id',
               'second_instruction_index', 'interval_minutes', 'first_destination',
               'second_destination', 'destination_changed', 'is_correction')


def read_pairs(source):
    gaps, seen = [], set()
    for line, row in metrics.rows(source, PAIR_FIELDS):
        key = tuple(row[k].strip() for k in PAIR_FIELDS[:5])
        flags = [row[k] for k in PAIR_FIELDS[-2:]]
        gap = float(row['interval_minutes'])
        if (not all(key) or key in seen or not key[2].isdecimal() or not key[4].isdecimal()
                or not 0 <= gap <= 1440 or 'true' not in flags
                or any(f not in ('true', 'false') for f in flags)):
            raise ValueError(f'invalid or duplicate qualifying H4 pair at line {line}')
        seen.add(key)
        gaps.append(gap)
    return gaps


def h4(font, gaps):
    buckets = [('30분 미만', 30), ('30분 ~ 1시간 미만', 60), ('1 ~ 3시간 미만', 180),
               ('3 ~ 6시간 미만', 360), ('6 ~ 24시간', 1441)]
    rows, lower = [], 0
    for label, upper in buckets:
        count = sum(lower <= gap < upper for gap in gaps)
        rows.append((label, count, f'{count}쌍'))
        lower = upper
    summary = f'총 {len(gaps)}쌍' + (f'   |   발송 간격 중앙값 {median(gaps):.1f}분' if gaps else '')
    return bars(font, 'H4   목적지 변경 또는 정정 지시의 발송 간격', summary,
                rows, max(row[1] for row in rows), '같은 발신 기관이 24시간 이내에 보낸 지시 중 대상이 겹치는 쌍을 비교했습니다.')


def h7(font, result, start, end):
    hours, alerts, corrections, intervals, no_station, no_weather = result
    chart = Chart(font, 'H7   풍속 구간별 대피·집결 문자',
                  f'ASOS   |   {start:%Y.%m.%d %H:%M} 이상 ~ {end:%Y.%m.%d %H:%M} 미만 (KST)', 970)
    rows = []
    for station, city in asos.STATIONS.items():
        for high, band in enumerate(asos.BANDS):
            key = station, bool(high)
            n = hours[key]
            values = (alerts[key]/n if n else None, median(intervals[key]) if intervals[key] else None,
                      corrections[key] if n else None)
            rows.append((city, band, n, values))
    for x, label in zip([64, 202, 388, 545, 845, 1145],
                        ['지점', '풍속', '관측 시간', '시간당 문자(건)', '간격 중앙값(분)', '정정 문자(건)']):
        chart.text(x, 247, label, 26, MUTED)
    peaks = [max(v[j] or 0 for _, _, _, v in rows) or 1 for j in range(3)]
    for i, (city, band, n, values) in enumerate(rows):
        y = 320 + i*69 + (i//2)*14
        color = BLUE if i % 2 else GREEN
        chart.text(64, y, city, bold=True)
        chart.text(202, y, band, color=color)
        chart.text(440, y, n, anchor='mm')
        for j, (value, fmt) in enumerate(zip(values, ('.3f', '.1f', 'd'))):
            x = 545 + 300*j
            if value is not None:
                chart.bar(x, y, 122, value / peaks[j], color, 20)
            chart.text(x+233, y, format(value, fmt) if value is not None else '—', anchor='rm')
    return chart.note(f'— 산출 불가   |   관측소 미대응 {no_station}건 · 풍속 누락 {no_weather}건(문자·지점 쌍)   |   풍속과 발송의 인과관계를 뜻하지 않습니다.')


def h9(font, join):
    observations = join.observations
    chart = Chart(font, 'H9   위성 탐지와 관측 사이의 대피·집결 문자',
                  'FIRMS 관측 시각 순서 (KST)   |   관측 간 실제 시간 차이는 일정하지 않습니다.',
                  870, max(1440, 200 + len(observations)*114))
    step = (chart.image.width - 240) / (len(observations)-1)
    for label, baseline, counts, offset, color in [
        ('관측 분별 탐지 수(건)', 445, [m.detection_count for m in observations], 0, GREEN),
        ('다음 관측 직전까지 보낸 문자 수(건)', 745, join.interval_counts, .5, BLUE),
    ]:
        chart.text(64, baseline-205, label, 28, color, bold=True)
        chart.draw.line((120, baseline, chart.image.width-120, baseline), TRACK, 3)
        peak = max(counts) or 1
        for i, count in enumerate(counts):
            x = 120 + (i+offset)*step
            top = baseline - 140*count/peak
            if count:
                chart.draw.rectangle((x-20, top, x+20, baseline), color)
            chart.text(x, top-22, count, 26, color, 'mm', True)
    for i, item in enumerate(observations):
        x = 120 + i*step
        stamp = item.utc.astimezone(KST)
        chart.text(x, 475, stamp.strftime('%m/%d'), 23, MUTED, 'mm')
        chart.text(x, 504, stamp.strftime('%H:%M'), 24, INK, 'mm')
        chart.draw.line((x, 570, x, 750), TRACK, 2)
    return chart.note('관측 범위 안의 문자만 집계했습니다(시작 포함, 끝 제외). 구름·연기·통과 시각에 따라 달라지는 탐지 수는 산불 규모를 뜻하지 않습니다.')


def render(args):
    font = args.font or next((Path(f) for f in FONTS if Path(f).is_file()), None)
    if not font:
        raise ValueError('supply --font with a Korean TTF/TTC/OTF')
    charts = {}
    if 'h6' in args.only:
        charts['h6'] = h6(font, sheet.read_alerts(args.filtered))
    if 'h4' in args.only:
        with args.pairs.open(encoding='utf-8-sig', newline='') as source:
            charts['h4'] = h4(font, read_pairs(source))
    if set(args.only) & {'h1', 'h2', 'h7', 'h9'}:
        with args.review.open(encoding='utf-8-sig', newline='') as source:
            reviews = metrics.read_reviews(source)
        if set(args.only) & {'h1', 'h2'}:
            result = metrics.measure(reviews)
            for name, draw in [('h1', h1), ('h2', h2)]:
                if name in args.only:
                    charts[name] = draw(font, result)
        if 'h7' in args.only:
            start, end = asos.kst_time(args.start), asos.kst_time(args.end)
            weather = asos.load_weather(asos.read_csv(args.asos, {'stnId', 'tm', 'ws'}))
            data = asos.read_csv(args.review, set(metrics.REVIEW_FIELDS))
            charts['h7'] = h7(font, asos.compare(data, weather, start, end), start, end)
        if 'h9' in args.only:
            with args.firms.open(encoding='utf-8-sig', newline='') as source:
                charts['h9'] = h9(font, metrics.join_h9(reviews, metrics.read_firms(source)))
    return charts


def main(argv=None):
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--only', nargs='+', choices=['h1', 'h2', 'h4', 'h6', 'h7', 'h9'], default=['h6'])
    for name, path in [('filtered', 'data/filtered.csv'), ('review', 'data/review.csv'),
                       ('pairs', 'out/h4_pairs.csv'), ('asos', 'data/asos_hourly.csv'),
                       ('firms', 'out/h9_firms_detections.csv'), ('out-dir', 'out')]:
        parser.add_argument('--'+name, type=Path, default=ROOT / path)
    parser.add_argument('--font', type=Path)
    parser.add_argument('--start', default='2025-03-22 00:00')
    parser.add_argument('--end', default='2025-04-01 00:00', help='exclusive KST hour')
    parser.add_argument('--overwrite', action='store_true')
    parser.add_argument('--ai', action='store_true', help='mark charts made from AI extraction')
    args = parser.parse_args(argv)
    try:
        paths = {name: args.out_dir / (name+'.png') for name in args.only}
        inputs = {p.resolve() for p in (args.filtered, args.review, args.pairs, args.asos, args.firms, args.font) if p}
        for path in paths.values():
            if path.is_symlink() or path.resolve() in inputs or (path.exists() and not args.overwrite):
                raise ValueError(f'refusing to overwrite {path}')
        images = render(args)
        args.out_dir.mkdir(exist_ok=True, parents=True)
        for name, image in images.items():
            if args.ai and name != 'h6':
                font = args.font or next(Path(f) for f in FONTS if Path(f).is_file())
                ImageDraw.Draw(image).text((image.width - 64, 30), 'AI 추출 기준 · 사람 검수 전',
                                           MUTED, ImageFont.truetype(str(font), 24), anchor='rm')
            with paths[name].open('wb' if args.overwrite else 'xb') as output:
                image.save(output, 'PNG')
            print(paths[name])
    except (ValueError, OSError, csv.Error) as error:
        parser.exit(1, f'C-4 charts: {error}\n')


if __name__ == '__main__':
    main()
