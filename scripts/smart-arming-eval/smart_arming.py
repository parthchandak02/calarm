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

# The rules every model gets, word for word on both platforms. Only the answer-shape sentence
# differs: iOS answers through @Generable, Android in one ARM|reason or SKIP|reason line.
CRITERIA = (
    "You decide whether a calendar event deserves a loud alarm so the person does not miss it.\n"
    "Arm:\n"
    "- live meetings with other people: 1:1s, reviews, interviews, client calls, standups, team meetings\n"
    "- appointments with a person or business: doctor, dentist, therapy, vet, haircut, school pickup, car service\n"
    "- travel departures\n"
    "- ceremonies and events the person attends: weddings, recitals, booked classes\n"
    "- hard deadlines\n"
    "- taking medicine: pills, medication, insulin, injections\n"
    "Skip:\n"
    "- all-day or very long blocks: vacation, out of office, holidays\n"
    "- personal reminders and to-dos: water plants, birthdays, errands\n"
    "- commute or travel-time blocks\n"
    "- focus or heads-down time\n"
    "- holds and tentative placeholders\n"
    "- events shown as free\n"
    "- optional or recorded broadcasts, and webinars with hundreds of invitees\n"
    "Personal appointments get an alarm too. An event that repeats is not a reason to skip. "
    "When the person's past choices include a similar event, follow them."
)

# A kind|ARM answer did better on the tune split but echoed the instructions and missed more
# on the holdout, so the verdict comes first; the parser still reads either.
ANSWER_FORMAT = "Answer with ARM or SKIP, a | and a reason of under 8 words, e.g. SKIP|personal reminder."

IOS_INSTRUCTIONS = CRITERIA + " Give the reason in under 8 words."

ANDROID_INSTRUCTIONS = CRITERIA + " " + ANSWER_FORMAT

IOS_QUESTION = "Should this event get an alarm?"
ANDROID_QUESTION = "Should this event get an alarm? " + ANSWER_FORMAT


# Android's rule check: which of the person's own rules is about the event? Only "NONE" goes on to
# the normal prompt. The rule comes before its verdict because a 1B model follows a rule it has
# just written out. iOS puts the rules at the end of its instructions instead.
CHECK_INSTRUCTIONS = (
    "The person wrote rules for which calendar events ring an alarm. Find the rule that is about this event, "
    "if there is one. A rule can name a kind of event, a person, a calendar, a day, a time or a size.\n"
    "Answer with the rule, a | and ARM if it says to ring or SKIP if it says not to. "
    "If no rule is about this event, answer no rule|NONE."
)


def with_rules(instructions, rules):
    """iOS `SmartArming.instructions(rules:)`."""
    if not rules:
        return instructions
    return instructions + "\nThe person's own rules come before everything above:\n" + "\n".join(f"- {r}" for r in rules)


def check_prompt(event):
    """Without the past choices: a rule beats a habit."""
    lines = ["Rules:"] + [f"- {r}" for r in event["rules"]] + [""] + event_lines({**event, "examples": None})
    return "\n".join(lines + ["Which rule is about this event?"])


def parse_check(text, rules):
    """`SmartArming.parseCheck` on Android: (rule, ARM, SKIP or NONE), None when unreadable."""
    for line in _kotlin_lines(text or ""):
        head, _, tail = line.rpartition("|")
        verdict = re.sub(r"^[\W\d_]+|[\W\d_]+$", "", tail).upper()
        if verdict in ("ARM", "SKIP", "NONE"):
            rule = None if verdict == "NONE" else match_rule(head, rules)
            return (rule, verdict) if rule else (None, "NONE")
    return None


def match_rule(echoed, rules):
    """`SmartArming.matchRule` on Android: the rule the model wrote out, or the closest one if it changed a word."""
    letters = lambda t: "".join(c for c in t if c.isalnum()).lower()
    words = lambda t: set(re.findall(r"[^\W_]+", t.lower()))
    for rule in rules:
        if letters(rule) == letters(echoed):
            return rule
    said = words(echoed)
    score = lambda rule: len(said & words(rule)) / max(1, len(said | words(rule)))
    best = max(rules, key=score, default=None)
    return best if best and score(best) > 0.6 else None


def load_events(path=EVENTS):
    with open(path, encoding="utf-8") as f:
        return [json.loads(line) for line in f if line.strip()]


SPLITS = ("all", "tune", "holdout")


def in_split(event, split):
    """Odd numeric ids are the tune set, even ones the holdout: prompts are tuned on one, judged on the other."""
    if split == "all":
        return True
    odd = int(re.sub(r"\D", "", event["id"])) % 2 == 1
    return odd if split == "tune" else not odd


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
    """`SmartArming.parse` on Android: (arm, reason) from the first line with an ARM or SKIP
    field between bars, as in kind|ARM or ARM|reason; the other fields are the reason."""
    for raw_line in _kotlin_lines(text):
        line = raw_line.strip().strip("`*\"' ").strip()
        if "|" not in line:
            continue
        fields = line.split("|")
        for index, field in enumerate(fields):
            verdict = field.strip().strip("*`\"'. ").upper()
            if verdict not in ("ARM", "SKIP"):
                continue
            rest = " ".join(f.strip() for i, f in enumerate(fields) if i != index and f.strip())
            return verdict == "ARM", clean_reason(rest)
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
