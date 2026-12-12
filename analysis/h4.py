"""H4: compare reviewed instructions using only a verified msg_id,sender CSV."""
from __future__ import annotations

import argparse
import csv
from dataclasses import dataclass
from datetime import datetime, timedelta
from importlib import import_module
from io import StringIO
import json
from pathlib import Path
from typing import TextIO

metrics = import_module('04_metrics')
PAIR_FIELDS = (
    'sender', 'first_msg_id', 'first_instruction_index', 'second_msg_id',
    'second_instruction_index', 'interval_minutes', 'first_destination',
    'second_destination', 'destination_changed', 'is_correction',
)


@dataclass(frozen=True)
class Instruction:
    sender: str
    issued_at: datetime
    msg_id: str
    index: int
    targets: tuple[tuple[str, str, str], ...]
    destination: str | None
    correction: bool


def read_senders(source: TextIO) -> dict[str, str]:
    reader = csv.reader(source, strict=True)
    if next(reader, None) != ['msg_id', 'sender']:
        raise ValueError('expected sender CSV header msg_id,sender')
    senders = {}
    for row in reader:
        if len(row) != 2:
            raise ValueError(f'senders line {reader.line_num}: expected two columns')
        key = metrics.text(row[0], 'msg_id').strip()
        if key in senders:
            raise ValueError(f'senders line {reader.line_num}: duplicate msg_id')
        senders[key] = metrics.region_name(metrics.text(row[1], 'sender'))
    if not senders:
        raise ValueError('no verified senders')
    return senders


def read_instructions(source: TextIO, senders: dict[str, str]) -> list[Instruction]:
    # The metrics projection drops targets and non-evacuation corrections.
    # Validate the entire snapshot before reading those fields from the same rows.
    snapshot = StringIO(source.read(), newline='')
    reviews = metrics.read_reviews(snapshot)
    snapshot.seek(0)
    result = []
    for review, (line, row) in zip(reviews, metrics.rows(snapshot, metrics.REVIEW_FIELDS)):
        raw = row['reviewer_instructions_json'].strip()
        if not raw:
            continue
        key = row['msg_id'].strip()
        if key not in senders:
            raise ValueError(f'review line {line}: missing verified sender for {key}')
        for index, item in enumerate(json.loads(raw)):
            targets = tuple((metrics.region_name(t['sigungu']), metrics.region_name(t['eupmyeon']),
                             metrics.region_name(t['ri'] or ''))
                            for t in item['targets'] if t['eupmyeon'])
            result.append(Instruction(senders[key], review.issued_at, key, index, targets,
                                      item['destinationName'], row['reviewer_is_correction'].strip() == 'true'))
    return result


def overlaps(a: Instruction, b: Instruction) -> bool:
    return any(city == other_city and town == other_town and (not ri or not other_ri or ri == other_ri)
               for city, town, ri in a.targets for other_city, other_town, other_ri in b.targets)


def measure(instructions: list[Instruction]) -> tuple[int, list[dict]]:
    ordered = sorted(instructions, key=lambda x: (x.sender, x.issued_at, x.msg_id, x.index))
    total = 0
    pairs = []
    for i, first in enumerate(ordered):
        for j in range(i + 1, len(ordered)):
            second = ordered[j]
            gap = second.issued_at - first.issued_at
            if first.sender != second.sender or gap > timedelta(days=1):
                break
            if first.msg_id == second.msg_id or not overlaps(first, second):
                continue
            total += 1
            changed = (first.destination is not None and second.destination is not None and
                       metrics.region_name(first.destination) != metrics.region_name(second.destination))
            if changed or second.correction:
                pairs.append(dict(sender=first.sender, first_msg_id=first.msg_id,
                                  first_instruction_index=first.index, second_msg_id=second.msg_id,
                                  second_instruction_index=second.index, interval_minutes=gap / timedelta(minutes=1),
                                  first_destination=first.destination, second_destination=second.destination,
                                  destination_changed=str(changed).lower(), is_correction=str(second.correction).lower()))
    return total, pairs


def markdown(total: int, pairs: list[dict]) -> str:
    gaps = ', '.join(str(p['interval_minutes']) for p in pairs) or '해당 없음'
    return (
        '# H4 · 목적지 변경 또는 정정\n\n'
        f'비교 대상 {total}쌍 중 목적지 변경 또는 정정 **{len(pairs)}쌍**.\n\n'
        f'간격(분, CSV 순서): {gaps}\n\n'
        '검증된 발신 기관이 같고 24시간 이내인 서로 다른 문자의 상세 검수 지시를 비교했다. '
        '시·군·구와 읍·면이 명시되어 일치하고 양쪽에 리가 있으면 리까지 같아야 한다. 대상이 여러 번 겹쳐도 지시 쌍당 한 번 센다.\n\n'
        '두 목적지가 모두 특정되고 표기가 다르거나 뒤 문자가 정정이면 포함한다. 동시 발송은 msg_id 순이며 실제 선후를 뜻하지 않는다. '
        '지시 번호는 0부터 시작한다. 정정이 앞 문자를 직접 지칭한다는 뜻은 아니다.\n'
    )


def main() -> None:
    parser = argparse.ArgumentParser(description=__doc__)
    for flag in ('--review', '--senders', '--output', '--pairs'):
        parser.add_argument(flag, type=Path, required=True)
    args = parser.parse_args()
    try:
        if len({p.resolve() for p in vars(args).values()}) != 4:
            raise ValueError('input and output paths must all be distinct')
        for path in (args.output, args.pairs):
            if path.exists() or path.is_symlink():
                raise FileExistsError(f'output already exists: {path}')
            if not path.parent.is_dir():
                raise ValueError(f'missing output directory: {path.parent}')
        with args.senders.open(encoding='utf-8-sig', newline='') as source:
            senders = read_senders(source)
        with args.review.open(encoding='utf-8-sig', newline='') as source:
            total, pairs = measure(read_instructions(source, senders))
        with args.output.open('x', encoding='utf-8') as report, args.pairs.open('x', encoding='utf-8', newline='') as out:
            writer = csv.DictWriter(out, fieldnames=PAIR_FIELDS, lineterminator='\n')
            writer.writeheader()
            writer.writerows(pairs)
            report.write(markdown(total, pairs))
    except (OSError, csv.Error, ValueError) as error:
        parser.exit(1, f'H4: {error}\n')


if __name__ == '__main__':
    main()
