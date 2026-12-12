# -*- coding: utf-8 -*-
"""Unit tests for the per-glass status parsing shared by the trainer windows.

Runs standalone (`python tests/test_glass_parse.py`) or under pytest.
"""

import os
import sys

sys.path.insert(0, os.path.join(os.path.dirname(os.path.dirname(os.path.abspath(__file__))), "UI"))

from ipc import parse_glasses, glass_list_text  # noqa: E402


def make_status():
    return {
        "glass_count": "3",
        "glass_1": "1|\u73ab\u73ab|12|15|15|1|1|/Game/Drink/DA_Drink_0010.DA_Drink_0010",
        "glass_2": "2|?|30|30|0|1|0|/Game/Drink/DA_Drink_0040.DA_Drink_0040",
        "glass_3": "3|\u661f\u4e91|99|99|99|0|0|/Game/Drink/DA_Drink_0020.DA_Drink_0020",
        "glasses": "[\u73ab\u73ab]12/15 [?]30/30 [\u661f\u4e91]99/99",
    }


def test_parses_every_glass_entry():
    glasses = parse_glasses(make_status())
    assert len(glasses) == 3
    assert glasses[0]["label"] == "\u73ab\u73ab"
    assert glasses[0]["alcohol"] == 12
    assert glasses[0]["final"] == 15
    assert glasses[0]["result"] == 15
    assert glasses[0]["known"] is True
    assert glasses[1]["label"] == "?"
    assert glasses[1]["known"] is False
    assert glasses[2]["opened"] is False


def test_glass_list_text_lists_all_glasses():
    text = glass_list_text(parse_glasses(make_status()))
    assert text.count("\n") == 2
    assert "\u672a\u63ed\u793a" in text


def test_missing_or_stale_status_yields_no_glasses():
    assert parse_glasses({}) == []
    assert parse_glasses({"glass_count": "0"}) == []
    assert parse_glasses({"glass_count": "1000000"}) == []


def test_malformed_line_is_skipped():
    data = {"glass_count": "2", "glass_1": "1|\u77ed|\u884c"}
    assert parse_glasses(data) == []


def test_non_numeric_fields_are_none():
    data = {"glass_count": "1", "glass_1": "1|x|abc|def|ghi|0|0|p"}
    glasses = parse_glasses(data)
    assert glasses[0]["alcohol"] is None
    assert glasses[0]["index"] == 1


if __name__ == "__main__":
    failures = 0
    for name, fn in sorted(globals().items()):
        if name.startswith("test_") and callable(fn):
            try:
                fn()
                print("ok", name)
            except AssertionError as exc:
                failures += 1
                print("FAIL", name, exc)
    if failures:
        sys.exit(1)
    print("ALL GLASS PARSE TESTS PASSED")
