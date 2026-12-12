"""The app's smart-arming prompt and parser, ported for the eval.

Keep in step with Calarm/Models/SmartArming.swift and
android/app/src/main/java/com/calarmapp/calarm/core/SmartArming.kt: the eval is only worth
anything if every model sees exactly the text the apps send. Events carry a weekday and a
24-hour time instead of a date, which is all the prompt's "EEEE HH:mm" ever shows.
"""

import json
import os
import re

HERE = os.path.dirname(os.path.abspath(__file__))
EVENTS = os.path.join(HERE, "events.jsonl")
RESULTS = os.path.join(HERE, "results")

TITLE_LIMIT = 80
REASON_LIMIT = 48
FALLBACK_REASON = "picked by the on-device model"
TIMEOUT_SECONDS = 20

IOS_INSTRUCTIONS = (
    "You decide whether a calendar event deserves a loud alarm so the person does not miss it. "
    "Arm meetings with other people, interviews, appointments, travel, deadlines and anything "
    "that would cost something to miss. Skip personal reminders, holds, focus blocks, events "
    "shown as free and entries that are only for information. When the person's past choices "
    "include a similar event, follow them. Give the reason in under 8 words."
)

ANDROID_INSTRUCTIONS = (
    "You decide whether a calendar event deserves a loud alarm so the person does not miss it. "
    "Arm meetings with other people, interviews, appointments, travel, deadlines and anything "
    "that would cost something to miss. Skip personal reminders, holds, focus blocks, events "
    "shown as free and entries that are only for information. When the person's past choices "
    "include a similar event, follow them. Answer with exactly one line: ARM|reason or SKIP|reason, "
    "with the reason in under 8 words."
)

IOS_QUESTION = "Should this event get an alarm?"
ANDROID_QUESTION = "Should this event get an alarm? Answer ARM|reason or SKIP|reason."


def load_events(path=EVENTS):
    with open(path, encoding="utf-8") as f:
        return [json.loads(line) for line in f if line.strip()]


def clipped(text, limit):
    # Swift counts grapheme clusters and Kotlin UTF-16 units; the eval's titles all stay under
    # the limit, so neither rule ever fires and the difference cannot skew a result.
    return text if len(text) <= limit else text[: limit - 1] + "…"


def event_lines(event):
    """Every prompt line from "Event:" to the past choices, in the apps' order."""
    lines = [
        f"Event: \"{clipped(event['title'], TITLE_LIMIT)}\"",
        f"Calendar: {clipped(event['calendarTitle'], TITLE_LIMIT)}",
        f"When: {event['weekday']} {event['time']}, {event['durationMinutes']} min",
    ]
    if event.get("isBusyOnly"):
        lines.append("Only shared as busy; the real title is hidden.")
    if event.get("attendeeCount") is not None:
        lines.append(f"People invited: {event['attendeeCount']}")
    if event.get("isOrganizer") is not None:
        lines.append("The person organised it." if event["isOrganizer"] else "Someone else organised it.")
    if event.get("response") is not None:
        lines.append(f"Their answer: {event['response']}")
    if event.get("isRecurring") is True:
        lines.append("It repeats.")
    if event.get("showsAsFree") is True:
        lines.append("Shown as free time.")
    examples = event.get("examples") or []
    if examples:
        lines.append("Their past choices:")
        for ex in examples:
            lines.append(f"- {'armed' if ex['armed'] else 'no alarm'}: \"{clipped(ex['title'], TITLE_LIMIT)}\"")
    return lines


def ios_prompt(event):
    """`SmartArming.prompt` on iOS; the instructions go to the session separately."""
    return "\n".join(event_lines(event) + [IOS_QUESTION])


def android_prompt(event):
    """`SmartArming.prompt` on Android: instructions, a blank line, then the event."""
    return "\n".join([ANDROID_INSTRUCTIONS, ""] + event_lines(event) + [ANDROID_QUESTION])


def android_user_message(event):
    """The Android prompt without its leading instructions, for a model that takes a system message."""
    return "\n".join(event_lines(event) + [ANDROID_QUESTION])


def state_text(event):
    """The iOS prompt minus its question: the situation a decision model judges."""
    return "\n".join(event_lines(event))


_LINE_BREAKS = re.compile(r"\r\n|\n|\r")


def _kotlin_lines(text):
    return _LINE_BREAKS.split(text)


def clean_reason(raw):
    """`SmartArming.cleanReason` (Android; iOS trims the same characters)."""
    one_line = " ".join(_kotlin_lines(raw))
    while one_line and (one_line[0].isspace() or one_line[0] in '."'):
        one_line = one_line[1:]
    while one_line and (one_line[-1].isspace() or one_line[-1] in '."'):
        one_line = one_line[:-1]
    return FALLBACK_REASON if not one_line else clipped(one_line, REASON_LIMIT)


def parse(text):
    """`SmartArming.parse` on Android: (arm, reason) from ARM|reason or SKIP|reason, else None."""
    for raw_line in _kotlin_lines(text):
        line = raw_line.strip().strip("`*\"' ").strip()
        bar = line.find("|")
        if bar < 0:
            continue
        verdict = line[:bar].strip().strip("*` ").upper()
        if verdict == "ARM":
            arm = True
        elif verdict == "SKIP":
            arm = False
        else:
            continue
        return arm, clean_reason(line[bar + 1:])
    return None


def write_jsonl(path, rows):
    os.makedirs(os.path.dirname(path), exist_ok=True)
    with open(path, "w", encoding="utf-8") as f:
        for row in rows:
            f.write(json.dumps(row, ensure_ascii=False) + "\n")


if __name__ == "__main__":
    import sys

    events = load_events()
    wanted = sys.argv[1:] or [events[0]["id"]]
    for event in events:
        if event["id"] in wanted:
            print(f"--- {event['id']} (iOS prompt)\n{ios_prompt(event)}\n")
            print(f"--- {event['id']} (Android prompt)\n{android_prompt(event)}\n")
