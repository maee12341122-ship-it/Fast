#!/usr/bin/env python3
"""Deeply validate generated LUGHZ stage data without requiring Flutter."""
from __future__ import annotations

import collections
import importlib.util
import re
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
SPEC = importlib.util.spec_from_file_location('lughz_catalogue_generator', ROOT / 'tool/generate_catalogue_1000.py')
if SPEC is None or SPEC.loader is None:
    raise SystemExit('Cannot import catalogue generator')
GEN = importlib.util.module_from_spec(SPEC)
SPEC.loader.exec_module(GEN)


def maze_reachable(stage: dict) -> bool:
    rows, cols = stage['mazeRows'], stage['mazeCols']
    start, end = stage['mazeStart'], stage['mazeEnd']
    blocked = set(stage['mazeBlocked'])
    if start in blocked or end in blocked or not (0 <= start < rows * cols) or not (0 <= end < rows * cols):
        return False
    pending = [start]
    seen = {start}
    while pending:
        current = pending.pop(0)
        if current == end:
            return True
        row, col = divmod(current, cols)
        neighbours = (
            ([current - cols] if row > 0 else [])
            + ([current + cols] if row + 1 < rows else [])
            + ([current - 1] if col > 0 else [])
            + ([current + 1] if col + 1 < cols else [])
        )
        for nxt in neighbours:
            if nxt not in blocked and nxt not in seen:
                seen.add(nxt)
                pending.append(nxt)
    return False


def expected_next_term(clue: str) -> int | None:
    body = clue.split(':', 1)[-1]
    numbers = [int(value) for value in re.findall(r'(?<![\w])\d+', body)]
    if len(numbers) < 5:
        return None
    sequence = numbers[:5]
    first = [sequence[i + 1] - sequence[i] for i in range(4)]
    if len(set(first)) == 1:
        return sequence[-1] + first[-1]
    second = [first[i + 1] - first[i] for i in range(3)]
    if len(set(second)) == 1:
        return sequence[-1] + first[-1] + second[-1]
    if all(sequence[i] != 0 and sequence[i + 1] % sequence[i] == 0 for i in range(4)):
        ratios = [sequence[i + 1] // sequence[i] for i in range(4)]
        if len(set(ratios)) == 1:
            return sequence[-1] * ratios[-1]
    return None


def validate_math_semantics(stage: dict) -> str | None:
    clue = stage['clue']
    typ = stage['type']
    answer = stage['answer']
    if typ in {'numberPattern', 'sequenceChallenge'}:
        expected = expected_next_term(clue)
        if expected is None:
            return 'could not infer a supported number-sequence rule from clue'
        return None if str(expected) == answer else f'sequence answer should be {expected}, found {answer}'
    if typ == 'pictureLogic':
        match = re.search(r'⭐\s*=\s*(\d+)\s*و\s*🔺\s*=\s*(\d+)\s*و\s*🔵\s*=\s*(\d+)', clue)
        if not match:
            return 'symbol equation is missing values'
        a, b, c = map(int, match.groups())
        expected = a + b * c
        return None if str(expected) == answer else f'symbol equation should equal {expected}, found {answer}'
    if typ == 'mathChallenge':
        match = re.search(r'في مختبر، هناك (\d+) صناديق، في كل صندوق (\d+) أدوات', clue)
        if match:
            a, b = map(int, match.groups()); expected = a * b
        else:
            match = re.search(r'ثمن أداة (\d+) وحدة، وخُفّض سعرها بنسبة (\d+)%', clue)
            if match:
                a, pct = map(int, match.groups()); expected = a - (a * pct // 100)
            else:
                match = re.search(r'بدأت رحلة عند (\d{2}):(\d{2}) واستغرقت (?:(\d+) ساعة|(\d+) ساعات|(ساعتين)) و(\d+) دقيقة', clue)
                if match:
                    hh, mm = map(int, match.groups()[:2])
                    dh = int(match.group(3) or match.group(4) or 2)
                    dm = int(match.group(6))
                    total = (hh * 60 + mm + dh * 60 + dm) % (24 * 60)
                    expected = f'{total // 60:02d}:{total % 60:02d}'
                else:
                    match = re.search(r'مساحة مربع كبير طول ضلعه (\d+) سم، ومربع صغير طول ضلعه (\d+) سم', clue)
                    if match:
                        a, b = map(int, match.groups()); expected = a * a - b * b
                    else:
                        match = re.search(r'اشترت مجموعة (\d+) علب، في كل علبة (\d+) قطع، ثم أضيفت (\d+) قطع منفردة', clue)
                        if not match:
                            return 'unrecognized arithmetic word-problem form'
                        a, b, c = map(int, match.groups()); expected = a * b + c
        return None if str(expected) == answer else f'arithmetic answer should be {expected}, found {answer}'
    return None


def main() -> None:
    existing = GEN.read_existing_catalogue()
    legacy_rows = GEN.read_existing_rows()
    stages = GEN.build_new_stages(existing, legacy_rows)
    errors: list[str] = []

    def check(condition: bool, stage: dict, message: str) -> None:
        if not condition:
            errors.append(f"{stage.get('id', '?')}: {message}")

    if len(stages) != 867:
        errors.append(f'expected 867 generated records, found {len(stages)}')
    if len({s['id'] for s in stages}) != len(stages):
        errors.append('generated stage IDs are not unique')
    if {s['id'] for s in stages}.intersection(legacy_rows):
        errors.append('generated stage IDs collide with legacy IDs')
    for field in ('title', 'clue'):
        normalized = [re.sub(r'\s+', ' ', stage[field].strip()) for stage in stages]
        if len(set(normalized)) != len(normalized):
            errors.append(f'generated {field} values are not unique')

    for stage in stages:
        check(bool(stage.get('title', '').strip()), stage, 'missing title')
        check(bool(stage.get('answer', '').strip()), stage, 'missing accepted answer')
        check(bool(stage.get('clue', '').strip()), stage, 'missing clue')
        check(bool(stage.get('hint', '').strip()), stage, 'missing first hint')
        check(bool(stage.get('second', '').strip()), stage, 'missing second hint')
        check(stage.get('second') != stage.get('hint'), stage, 'second hint repeats first hint')
        check(1 <= stage['difficulty'] <= 5, stage, 'difficulty outside 1..5')
        expected_difficulty = (4 + ((stage['number'] // 10) % 2)) if stage['world'] == 16 else min(5, 1 + (stage['number'] - 1) // 10)
        check(stage['difficulty'] == expected_difficulty, stage, f'difficulty progression should be {expected_difficulty}')
        if stage['world'] == 16:
            check(stage['difficulty'] in (4, 5), stage, 'championship difficulty must be 4 or 5')

        typ = stage['type']
        if typ in {'pictureWord', 'letterGrid', 'proverb', 'crossword', 'treasure', 'password'}:
            have = collections.Counter(stage['letters'])
            need = collections.Counter(stage['answer'])
            check(all(have[ch] >= count for ch, count in need.items()), stage, 'letter bank cannot form answer')
        elif typ in {'numberPattern', 'mathChallenge', 'sequenceChallenge', 'visualPattern', 'quickChoice', 'logicRiddle', 'oddOneOut', 'pictureLogic', 'commonLink'}:
            options = stage.get('options', [])
            check(len(options) == 4 and len(set(options)) == 4, stage, 'choice puzzle must have four distinct options')
            check(0 <= stage.get('correct', -1) < len(options), stage, 'correct option index invalid')
            check(options[stage['correct']] == stage['answer'], stage, 'correct option does not match answer')
            if typ == 'commonLink':
                check(len(stage.get('groupItems', [])) == 4, stage, 'common-link requires four group items')
        elif typ == 'connectPairs':
            pairs = stage.get('pairs', [])
            check(4 <= len(pairs) <= 6, stage, 'connect-pairs needs 4–6 relations')
            check(len({p['left'] for p in pairs}) == len(pairs), stage, 'duplicate left relation')
            check(len({p['right'] for p in pairs}) == len(pairs), stage, 'duplicate right relation')
            expected = '|'.join(f"{p['left']}={p['right']}" for p in pairs)
            check(stage['answer'] == expected, stage, 'pair answer does not match relation map')
        elif typ == 'multiSelect':
            items = stage.get('groupItems', [])
            indexes = stage.get('correctIndexes', [])
            check(len(items) >= 4 and len(set(items)) == len(items), stage, 'multi-select item list invalid')
            check(2 <= len(indexes) < len(items), stage, 'multi-select answer cardinality invalid')
            check(len(indexes) == len(set(indexes)), stage, 'duplicate selected index')
            check(all(0 <= i < len(items) for i in indexes), stage, 'selected index out of bounds')
            expected = '|'.join(items[i] for i in sorted(indexes))
            check(stage['answer'] == expected, stage, 'multi-select answer does not match indexes')
        elif typ == 'sequenceOrder':
            items = stage.get('groupItems', [])
            check(len(items) >= 4 and len(set(items)) == len(items), stage, 'sequence items invalid')
            check(stage['answer'] == '|'.join(items), stage, 'sequence answer does not match order')
        elif typ == 'memoryMatch':
            cards = stage.get('memoryCards', [])
            counts = collections.Counter(cards)
            check(len(cards) >= 8 and len(cards) % 2 == 0, stage, 'memory deck size invalid')
            check(all(count == 2 for count in counts.values()), stage, 'memory cards do not form exact pairs')
        elif typ == 'mazePath':
            check(maze_reachable(stage), stage, 'maze exit is unreachable')
            try:
                route = [int(part) for part in stage['answer'].split(',')]
                rows, cols = stage['mazeRows'], stage['mazeCols']
                walls = set(stage['mazeBlocked'])
                check(bool(route) and route[0] == stage['mazeStart'] and route[-1] == stage['mazeEnd'], stage, 'maze answer must start at entrance and end at exit')
                check(all(0 <= cell < rows * cols and cell not in walls for cell in route), stage, 'maze answer crosses a wall or leaves the grid')
                check(all(abs(route[i] // cols - route[i-1] // cols) + abs(route[i] % cols - route[i-1] % cols) == 1 for i in range(1, len(route))), stage, 'maze answer contains a non-adjacent move')
            except (TypeError, ValueError, ZeroDivisionError):
                errors.append(f"{stage['id']}: malformed maze solution route")
        else:
            errors.append(f"{stage['id']}: unknown puzzle type {typ}")
        semantic_error = validate_math_semantics(stage)
        if semantic_error:
            check(False, stage, semantic_error)

    for world in range(1, 21):
        legacy_types = collections.Counter(
            next((key for key, value in GEN.DB_TYPE.items() if value == row['type']), row['type'])
            for row in legacy_rows.values() if row['world'] == world
        )
        world_stages = [s for s in stages if s['world'] == world]
        if len(existing.get(world, set()) | {s['number'] for s in world_stages}) != 50:
            errors.append(f'world {world}: does not contain 50 distinct numbered slots')
        counts = legacy_types + collections.Counter(s['type'] for s in world_stages)
        if any(counts[typ] < 2 for typ in GEN.TYPE_ORDER):
            errors.append(f'world {world}: not every puzzle mode occurs at least twice')

    if errors:
        print(f'CATALOGUE DATA VALIDATION: FAIL ({len(errors)} issues)')
        for error in errors[:100]:
            print('FAIL |', error)
        raise SystemExit(1)

    print('CATALOGUE DATA VALIDATION: PASS')
    print('Generated records:', len(stages))
    print(f'Worlds: 20; stages per world: 50; active puzzle modes per world: {len(GEN.TYPE_ORDER)} (minimum 2 each)')
    print('Type-specific checks: distinct choices, sequence semantics, word letters, pair maps, selection indexes, order lists, memory pairs, maze solution routes')
    print('Uniqueness checks: generated IDs, titles and clues; difficulty bands per stage')
    print('Difficulty: 1–5; world 16: 4–5')


if __name__ == '__main__':
    main()
