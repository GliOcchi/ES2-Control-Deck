"""Extract numeric attribute evidence only; never publish raw UE4SS logs."""
import argparse
import json
import re
from pathlib import Path


def extract(text):
    snapshots = []
    current = []
    for line in text.splitlines():
        match = re.search(r'ATTRIBUTE_AUDIT (\d+) \| ([^|]+) \| valid=(true|false) \| base=([^|]+) \| min=([^|]+) \| max=([^|]+) \| roll=([^|]+) \| modifiers=(\d+) \| (.*)', line)
        if not match:
            continue
        index, name, valid, base, lo, hi, roll, modifiers, reason = match.groups()
        if int(index) == 1 and current:
            snapshots.append(current)
            current = []
        current.append(dict(index=int(index), id=name.strip(), valid=valid == 'true',
                            base=float(base), min=float(lo), max=float(hi),
                            roll=float(roll), modifiers=int(modifiers), reason=reason.strip()))
    if current:
        snapshots.append(current)
    if not snapshots:
        raise ValueError('No complete audit rows found')
    for snapshot in snapshots:
        if [x['index'] for x in snapshot] != list(range(1, len(snapshot) + 1)):
            raise ValueError('Incomplete or interleaved snapshot; retain raw local log for review')
    return {'schema': 1, 'source': 'Live read-only ATTRIBUTE_AUDIT, Unified editor r2',
            'limits': 'No item identity or persistence result is recorded by these rows.',
            'snapshots': snapshots}


if __name__ == '__main__':
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('log', type=Path)
    parser.add_argument('output', type=Path)
    args = parser.parse_args()
    evidence = extract(args.log.read_text(encoding='utf-8-sig'))
    args.output.write_text(json.dumps(evidence, indent=2) + '\n', encoding='utf-8')
    print(json.dumps({'snapshots': len(evidence['snapshots']),
                      'attributes': sum(map(len, evidence['snapshots']))}))
