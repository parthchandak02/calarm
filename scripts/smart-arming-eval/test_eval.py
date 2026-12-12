#!/usr/bin/env python3
"""Checks the Python ports against the apps' own unit tests. python3 test_eval.py"""

import unittest

import compare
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
        self.assertTrue(prompt.endswith("Answer ARM|reason or SKIP|reason."))
        self.assertEqual(prompt, sa.ANDROID_INSTRUCTIONS + "\n\n" + sa.android_user_message(self.event))

    def test_events_are_well_formed(self):
        for event in sa.load_events():
            self.assertIn(event["expected"], ("arm", "skip", "either"), event["id"])
            self.assertLess(len(event["title"]), sa.TITLE_LIMIT, event["id"])
            sa.ios_prompt(event)


class KappaTests(unittest.TestCase):
    def test_kappa(self):
        self.assertEqual(compare.cohen_kappa([(True, True), (False, False)]), 1.0)
        self.assertAlmostEqual(compare.cohen_kappa([(True, False), (False, True)]), -1.0)
        self.assertIsNone(compare.cohen_kappa([]))


if __name__ == "__main__":
    unittest.main()
