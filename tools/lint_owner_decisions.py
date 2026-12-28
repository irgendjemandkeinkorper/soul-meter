#!/usr/bin/env python3
"""Lint the open items of docs/owner-decisions.md against docs/templates/owner-proposal.md.

Every decision that waits on the owner has the same short shape, so it can be answered in one
line without opening anything else. This script checks the shape, not the content.

Checked, for each `### <number>. <question>` item in sections 1 to 4:

  blocks          a `**Blocks:** ... · **Your time:** ...` line
  options         options A, B, C in order (A, B only when the Blocks line ends in Yes/no)
  length          60 words or fewer per option
  recommended     exactly one `(recommended)` option, or none and a `**No recommendation:**` line
  answer          an `**Answer:** `<number>: ...`` line with the item's own number
  shorthand       no #123, rule code (R3, SR7, FR-904), file name or PROVISIONAL in the question
                  or an option; the bracketed reference line is the place for those
  duplicate       no number is used by two open items

A table row that starts with an item number is an item nobody has converted yet. It fails the
lint unless --allow-unconverted is given, which reports the count and passes.

Section 5 (answered) is never read. A list with no open item at all passes; a file without
sections 1 to 4 is an error, so a renamed heading cannot turn the check off.

    python3 tools/lint_owner_decisions.py [--allow-unconverted] [path]
    python3 tools/lint_owner_decisions.py --self-test

Exit code 0 when clean, 1 when an item breaks a rule, 2 when the file cannot be linted.
"""

from __future__ import annotations

import argparse
import re
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
DEFAULT_PATH = ROOT / "docs" / "owner-decisions.md"
FIXTURES = ROOT / "test" / "fixtures" / "owner_decisions"
MAX_WORDS = 60

SECTION = re.compile(r"^## (\d+)\.")
ITEM = re.compile(r"^### (\d+)\.\s+(.*\S)\s*$")
LEGACY_ROW = re.compile(r"^\|\s*(\d+)\s*\|")
OPTION = re.compile(r"^- \*\*([A-Z])( \(recommended\))?:\*\*\s*(.*)$")
FIELD = re.compile(r"^(\*\*|\[|\||#|- )")
BLOCKS = re.compile(r"^\*\*Blocks:\*\* \S.* · \*\*Your time:\*\* \S")
ANSWER = re.compile(r"^\*\*Answer:\*\* `(\d+): \S")
SHORTHAND = [
    (re.compile(r"#\d+"), "an issue or pull request number"),
    (re.compile(r"\b(?:R|SR|D|H|N|P|T|FR|RFC)-?\d+(?:\.\d+)?[a-z]?\b"), "a rule code"),
    (re.compile(r"\bPROVISIONAL\b"), "the word PROVISIONAL"),
    (re.compile(r"\b[\w/-]+\.(?:md|gd|tres|tscn|json|dialogue|py|sh)\b"), "a file name"),
]


class Item:
    def __init__(self, number: int, question: str, line: int) -> None:
        self.number = number
        self.question = question
        self.line = line
        self.body: list[str] = []


def parse(text: str) -> tuple[list[Item], list[tuple[int, int]], set[int]]:
    """Returns the converted items, the (number, line) of unconverted rows, and the sections."""
    items: list[Item] = []
    legacy: list[tuple[int, int]] = []
    sections: set[int] = set()
    section = 0
    current: Item | None = None
    for line_no, line in enumerate(text.splitlines(), 1):
        heading = SECTION.match(line)
        if line.startswith("## "):
            section = int(heading.group(1)) if heading else 0
            sections.add(section)
            current = None
            continue
        if section not in (1, 2, 3, 4):
            continue
        found = ITEM.match(line)
        if found:
            current = Item(int(found.group(1)), found.group(2), line_no)
            items.append(current)
        elif line.startswith("### "):
            # A malformed heading must not hide inside the item above it.
            current = Item(0, line[4:], line_no)
            items.append(current)
        elif LEGACY_ROW.match(line):
            legacy.append((int(LEGACY_ROW.match(line).group(1)), line_no))
        elif current is not None:
            current.body.append(line.rstrip())
    return items, legacy, sections


def options_of(item: Item) -> list[tuple[str, bool, str]]:
    """Each option as (letter, recommended, text), with wrapped lines joined."""
    options: list[tuple[str, bool, str]] = []
    in_option = False
    for line in item.body:
        found = OPTION.match(line)
        if found:
            options.append((found.group(1), bool(found.group(2)), found.group(3)))
            in_option = True
        elif not line.strip() or FIELD.match(line):
            in_option = False
        elif in_option:
            letter, recommended, text = options[-1]
            options[-1] = (letter, recommended, f"{text} {line.strip()}")
    return options


def shorthand_in(text: str) -> list[str]:
    return [f"{what} ({found.group(0)})" for rule, what in SHORTHAND if (found := rule.search(text))]


def check(item: Item) -> list[tuple[str, str]]:
    if item.number == 0:
        return [("heading", f"'### {item.question}' is not '### <number>. <question>'")]
    problems: list[tuple[str, str]] = []
    blocks = next((line for line in item.body if line.startswith("**Blocks:**")), "")
    if not BLOCKS.match(blocks):
        problems.append(("blocks", "needs '**Blocks:** <what> · **Your time:** <N> min'"))
    yes_no = blocks.lower().endswith("· yes/no")
    options = options_of(item)
    letters = "".join(letter for letter, _, _ in options)
    wanted = "AB" if yes_no else "ABC"
    if letters != wanted:
        problems.append(("options", f"needs options {', '.join(wanted)}; found {', '.join(letters) or 'none'}"))
    for letter, _, text in options:
        words = len(text.split())
        if words == 0:
            problems.append(("options", f"option {letter} is empty"))
        if words > MAX_WORDS:
            problems.append(("length", f"option {letter} has {words} words; the limit is {MAX_WORDS}"))
        for what in shorthand_in(text):
            problems.append(("shorthand", f"option {letter} has {what}"))
    for what in shorthand_in(item.question):
        problems.append(("shorthand", f"the question has {what}"))
    marked = sum(recommended for _, recommended, _ in options)
    declined = any(line.startswith("**No recommendation:**") for line in item.body)
    if marked != (0 if declined else 1):
        problems.append((
            "recommended",
            f"{marked} options are marked recommended"
            + (" beside a 'No recommendation' line" if declined else "; mark one, or add '**No recommendation:** <why>'"),
        ))
    answer = next((found for line in item.body if (found := ANSWER.match(line))), None)
    if answer is None or int(answer.group(1)) != item.number:
        problems.append(("answer", f"needs '**Answer:** `{item.number}: B`'"))
    return problems


def lint(text: str, allow_unconverted: bool = False) -> tuple[list[str], str]:
    """Returns the problems found and a one-line summary."""
    items, legacy, sections = parse(text)
    missing = {1, 2, 3, 4} - sections
    if missing:
        raise ValueError("no section " + ", ".join(str(number) for number in sorted(missing)))
    problems: list[str] = []
    seen: dict[int, int] = {}
    for item in items:
        for rule, message in check(item):
            problems.append(f"line {item.line}: item {item.number}: {rule}: {message}")
    numbered = [(item.number, item.line) for item in items if item.number] + legacy
    for number, line in sorted(numbered, key=lambda pair: pair[1]):
        if number in seen:
            problems.append(f"line {line}: item {number}: duplicate: also at line {seen[number]}")
        seen.setdefault(number, line)
    if not allow_unconverted:
        for number, line in legacy:
            problems.append(f"line {line}: item {number}: unconverted: still a table row")
    return problems, f"{len(items)} items checked, {len(legacy)} unconverted rows"


def self_test() -> int:
    """The passing fixture is clean, and the failing one breaks each rule exactly as listed."""
    good, _ = lint((FIXTURES / "passing.md").read_text(encoding="utf-8"))
    bad, _ = lint((FIXTURES / "failing.md").read_text(encoding="utf-8"))
    found = sorted({tuple(problem.split(": ")[1:3]) for problem in bad})
    wanted = sorted([
        ("item 0", "heading"), ("item 1", "blocks"), ("item 2", "options"), ("item 3", "length"),
        ("item 4", "recommended"), ("item 5", "answer"), ("item 6", "shorthand"),
        ("item 7", "duplicate"), ("item 8", "unconverted"), ("item 9", "options"),
    ])
    for problem in good:
        print(f"self-test: the passing fixture failed: {problem}")
    if found != wanted:
        print(f"self-test: the failing fixture broke {found}, expected {wanted}")
    try:
        lint("## 1. Only one section\n")
        print("self-test: a file without sections 1 to 4 was accepted")
        return 1
    except ValueError:
        pass
    if good or found != wanted:
        return 1
    print("self-test: ok")
    return 0


def main() -> int:
    parser = argparse.ArgumentParser(description="Lint the open items of the owner list.")
    parser.add_argument("path", nargs="?", type=Path, default=DEFAULT_PATH)
    parser.add_argument("--allow-unconverted", action="store_true")
    parser.add_argument("--self-test", action="store_true")
    args = parser.parse_args()
    if args.self_test:
        return self_test()
    try:
        problems, summary = lint(args.path.read_text(encoding="utf-8"), args.allow_unconverted)
    except (OSError, ValueError) as error:
        print(f"{args.path}: cannot lint: {error}", file=sys.stderr)
        return 2
    for problem in problems:
        print(f"{args.path}: {problem}")
    print(f"owner list: {summary}, {len(problems)} problems")
    return 1 if problems else 0


if __name__ == "__main__":
    sys.exit(main())
