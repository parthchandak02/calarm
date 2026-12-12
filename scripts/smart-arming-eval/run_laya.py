#!/usr/bin/env python3
"""Runs every event through Laya, an open "System 1" decision model (Apache-2.0).

Model card: https://huggingface.co/convaiinnovations/laya  (pip install laya)

Laya does not generate text: it reads a state and answers typed questions. The state is the
app's prompt without its final question, so Laya sees exactly what the language models see.
One predict call asks three versions of the question, each written to its own results file
so compare.py scores them as separate models:

    laya         "noul" yes/no probability, armed at >= 0.5
    laya-choice  two-option "choice" with keys arm / skip
    laya-ab      the same choice with neutral keys A / B, which the model card suggests when
                 noul answers look stuck on its own true/false labels

The instructions text is not given to Laya: it has no instructions slot, and the question
definitions carry the rule instead. Expect the first call to download about 0.8 GB.
"""

import argparse
import os
import statistics
import sys
import time

import smart_arming as sa

QUESTION = "Does this event deserve a loud alarm so the person does not miss it?"
ARM_TEXT = "a meeting or appointment that costs something to miss"
SKIP_TEXT = "a reminder, hold, focus block or info entry"

QUESTIONS = {
    "alarm": {
        "type": "noul",
        "instructions": QUESTION,
    },
    "alarm_choice": {
        "type": "choice",
        "instructions": "Should this calendar event get a loud alarm?",
        "criteria": {"arm": ARM_TEXT, "skip": SKIP_TEXT},
    },
    "alarm_ab": {
        "type": "choice",
        "instructions": QUESTION,
        "criteria": {
            "A": f"yes, it is {ARM_TEXT}",
            "B": f"no, it is {SKIP_TEXT}",
        },
    },
}

THRESHOLD = 0.5


def verdicts(answers):
    """(noul, choice, ab) as (arm, detail) pairs, None where the answer is missing."""
    def get(name, key):
        answer = answers.get(name) or {}
        return answer.get(key), answer

    noul, noul_answer = get("alarm", "noul")
    choice, choice_answer = get("alarm_choice", "choice")
    ab, ab_answer = get("alarm_ab", "choice")
    return (
        (None if noul is None else float(noul) >= THRESHOLD, noul, noul_answer),
        (None if choice not in ("arm", "skip") else choice == "arm", choice, choice_answer),
        (None if ab not in ("A", "B") else ab == "A", ab, ab_answer),
    )


def extras(answer):
    return {k: answer[k] for k in ("abstain", "prediction_set", "route") if k in answer}


def main():
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("--repo", default="convaiinnovations/laya")
    parser.add_argument("--subfolder", help="e.g. multilingual or typed-decisions")
    parser.add_argument("--events", default=sa.EVENTS)
    parser.add_argument("--results", default=sa.RESULTS)
    args = parser.parse_args()

    try:
        import laya
    except ImportError:
        sys.exit("laya is not installed: python3 -m pip install laya")

    started = time.monotonic()
    agent = laya.load(args.repo, subfolder=args.subfolder) if args.subfolder else laya.load(args.repo)
    print(f"Loaded {args.repo} in {time.monotonic() - started:.1f} s")

    events = sa.load_events(args.events)
    # One call before timing, so loading kernels does not land on the first event.
    agent.predict(sa.state_text(events[0]), QUESTIONS)

    names = ("laya", "laya-choice", "laya-ab")
    rows = {name: [] for name in names}
    latencies = []
    for index, event in enumerate(events, 1):
        start = time.monotonic()
        error, answers = None, {}
        try:
            result = agent.predict(sa.state_text(event), QUESTIONS)
            answers = result.get("answers", {})
        except Exception as e:  # a failed call is an error row, as on the phone
            error = f"{type(e).__name__}: {e}"
        latency = int((time.monotonic() - start) * 1000)
        latencies.append(latency)
        for name, (arm, value, answer) in zip(names, verdicts(answers)):
            rows[name].append({
                "id": event["id"],
                "arm": arm,
                "reason": None if value is None else str(value),
                "probability": value if name == "laya" else None,
                "latency_ms": latency,
                "error": error or (None if arm is not None else f"no answer: {answer!r}"),
                "refusal": False,
                **extras(answer),
            })
        noul = rows["laya"][-1]["probability"]
        shown = "ERR " if noul is None else f"{float(noul):.2f}"
        print(f"{index:3d}/{len(events)} p={shown} choice={rows['laya-choice'][-1]['reason']} "
              f"ab={rows['laya-ab'][-1]['reason']} {latency:5d} ms  {event['title']}", flush=True)

    for name in names:
        sa.write_jsonl(os.path.join(args.results, f"{name}.jsonl"), rows[name])
    print(f"Wrote results/laya.jsonl, laya-choice.jsonl and laya-ab.jsonl, median {statistics.median(latencies)} ms per event (three questions)")


if __name__ == "__main__":
    main()
