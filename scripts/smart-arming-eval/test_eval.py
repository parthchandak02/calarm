#!/usr/bin/env python3
"""Checks the Python ports against the apps' own unit tests. python3 test_eval.py"""

import ast
import os
import re
import unittest

import compare
import rules_eval
import smart_arming as sa


class ParseTests(unittest.TestCase):
    # The cases from android/.../core/SmartArmingTest.kt.
    def test_android_cases(self):
        self.assertEqual(sa.parse("ARM|weekly 1:1"), (True, "weekly 1:1"))
        self.assertEqual(sa.parse("  skip | lunch alone. "), (False, "lunch alone"))
        self.assertEqual(sa.parse("Sure! Here is my answer:\n**ARM**|interview"), (True, "interview"))
        self.assertEqual(sa.parse("`ARM|`"), (True, sa.FALLBACK_REASON))
        self.assertIsNone(sa.parse("I think you should arm it"))
        self.assertIsNone(sa.parse("MAYBE|not sure"))
        self.assertIsNone(sa.parse(""))
        self.assertEqual(sa.parse("team meeting|ARM"), (True, "team meeting"))
        self.assertEqual(sa.parse("personal reminder | **SKIP**."), (False, "personal reminder"))

    def test_long_reason_is_clipped(self):
        arm, reason = sa.parse("SKIP|" + "x" * 60)
        self.assertFalse(arm)
        self.assertEqual(len(reason), sa.REASON_LIMIT)
        self.assertTrue(reason.endswith("…"))


class PromptTests(unittest.TestCase):
    event = {
        "title": "1:1", "calendarTitle": "Work", "weekday": "Tuesday", "time": "09:05",
        "durationMinutes": 30, "attendeeCount": 2, "isOrganizer": False, "response": "accepted",
        "isRecurring": True, "showsAsFree": True, "isBusyOnly": True,
        "examples": [{"title": "Standup", "armed": False}],
    }

    def test_ios_prompt_order_and_wording(self):
        self.assertEqual(sa.ios_prompt(self.event), "\n".join([
            'Event: "1:1"',
            "Calendar: Work",
            "When: Tuesday 09:05, 30 min",
            "Only shared as busy; the real title is hidden.",
            "People invited: 2",
            "Someone else organised it.",
            "Their answer: accepted",
            "It repeats.",
            "Shown as free time.",
            "Their past choices:",
            '- no alarm: "Standup"',
            "Should this event get an alarm?",
        ]))

    def test_android_prompt_leads_with_instructions(self):
        prompt = sa.android_prompt(self.event)
        self.assertTrue(prompt.startswith(sa.ANDROID_INSTRUCTIONS + "\n\nEvent:"))
        self.assertTrue(prompt.endswith("\n" + sa.ANDROID_QUESTION))
        self.assertEqual(prompt, sa.ANDROID_INSTRUCTIONS + "\n\n" + sa.android_user_message(self.event))

    def test_events_are_well_formed(self):
        for event in sa.load_events():
            self.assertIn(event["expected"], ("arm", "skip", "either"), event["id"])
            self.assertLess(len(event["title"]), sa.TITLE_LIMIT, event["id"])
            sa.ios_prompt(event)


ROOT = os.path.normpath(os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", ".."))


def read(relative):
    with open(os.path.join(ROOT, relative), encoding="utf-8") as f:
        return f.read()


class SameRulesTests(unittest.TestCase):
    """Both apps and the eval must give every model the same rules, word for word."""

    def test_swift_criteria(self):
        block = re.search(r'static let criteria = """\n(.*?)\n\s*"""', read("Calarm/Models/SmartArming.swift"), re.S)
        lines = block.group(1).split("\n")
        indent = min(len(l) - len(l.lstrip(" ")) for l in lines if l.strip())
        self.assertEqual("\n".join(l[indent:] for l in lines), sa.CRITERIA)

    def test_swift_instructions(self):
        self.assertIn('static let instructions = criteria + " Give the reason in under 8 words."',
                      read("Calarm/Models/SmartArming.swift"))
        self.assertEqual(sa.IOS_INSTRUCTIONS, sa.CRITERIA + " Give the reason in under 8 words.")

    def kotlin_const(self, name):
        source = read("android/app/src/main/java/com/calarmapp/calarm/core/SmartArming.kt")
        expr = re.search(rf"const val {name} = (.*?)\n\n", source, re.S).group(1)
        return "".join(ast.literal_eval(part) for part in re.findall(r'"(?:[^"\\]|\\.)*"', expr))

    def test_kotlin_criteria_and_format(self):
        self.assertEqual(self.kotlin_const("CRITERIA"), sa.CRITERIA)
        self.assertEqual(self.kotlin_const("ANSWER_FORMAT"), sa.ANSWER_FORMAT)

    def test_kotlin_rule_check(self):
        self.assertEqual(self.kotlin_const("CHECK_INSTRUCTIONS"), sa.CHECK_INSTRUCTIONS)
        rules = ["Don't ring for Kai's demos"]
        self.assertEqual(sa.parse_check("don’t ring for Kai’s demos | **SKIP**.", rules), (rules[0], "SKIP"))
        self.assertEqual(sa.parse_check("Never ring for meetings|SKIP", rules), (None, "NONE"))
        gym = ["Always ring for flights", "Never ring for gym or yoga"]
        self.assertEqual(sa.parse_check("No ring for gym or yoga|SKIP", gym), (gym[1], "SKIP"))
        self.assertEqual(sa.parse_check("Never ring for flights|SKIP", gym), (None, "NONE"))
        self.assertIsNone(sa.parse_check("I think so", rules))

    def test_check_rules_tries_the_others(self):
        rules = ["No standups", "Never ring for spin"]
        answers = {2: "No standups|SKIP", "No standups": "no rule|NONE", "Never ring for spin": "Never ring for spin|SKIP"}
        ask = lambda event: answers[event["rules"][0]]
        self.assertEqual(rules_eval.check_rules({"rules": rules}, ask, answers[2])[0], "SKIP")
        self.assertEqual(rules_eval.check_rules({"rules": rules[:1]}, ask, "no rule|NONE")[0], "NONE")

    def test_swift_rules(self):
        self.assertIn('return instructions + "\\nThe person\'s own rules come before everything above:\\n" + rules.map { "- \\($0)" }',
                      read("Calarm/Models/SmartArming.swift"))
        self.assertEqual(sa.with_rules("x", ["a"]), "x\nThe person's own rules come before everything above:\n- a")

    def test_apple_runner_uses_ios_instructions(self):
        line = next(l for l in read("scripts/smart-arming-eval/run_apple.swift").splitlines()
                    if l.startswith("let instructions = "))
        self.assertEqual(ast.literal_eval(line[len("let instructions = "):]), sa.IOS_INSTRUCTIONS)


class KappaTests(unittest.TestCase):
    def test_kappa(self):
        self.assertEqual(compare.cohen_kappa([(True, True), (False, False)]), 1.0)
        self.assertAlmostEqual(compare.cohen_kappa([(True, False), (False, True)]), -1.0)
        self.assertIsNone(compare.cohen_kappa([]))


if __name__ == "__main__":
    unittest.main()
