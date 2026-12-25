#!/usr/bin/env python3
"""Do the models follow a person's own rules? Runs rules.jsonl (events that carry `rules`).

    python3 rules_eval.py requests apple           # results/rules/apple.requests.jsonl
    .build/run_requests results/rules/apple.requests.jsonl results/rules/apple.answers.jsonl
    python3 rules_eval.py requests gemma
    <venv with litert-lm>/bin/python rules_eval.py gemma /path/model.litertlm
    python3 rules_eval.py score                    # add --split holdout to judge a tuned prompt

Variants:
  user    the rules in the prompt, between the past choices and the question
  system  the rules at the end of the instructions
  check   ask first which rule is about the event (ARM, SKIP or NONE); only NONE goes on to the
          normal prompt, so an event no rule is about gets the answer it always got
  plain   no rules at all: how much of the score the model gets without them
"""

import argparse
import json
import os
import time

import smart_arming as sa

RULES = os.path.join(sa.HERE, "rules.jsonl")
OUT = os.path.join(sa.RESULTS, "rules")
VARIANTS = ("plain", "user", "system", "check")
KINDS = ("never", "always", "several", "beats", "unrelated")

CHECK = (
    "A person wrote rules for which calendar events ring an alarm. You check one event against them.\n"
    "- ARM: a rule about this event says to ring\n"
    "- SKIP: a rule about this event says not to ring\n"
    "- NONE: no rule is about this event\n"
    "A rule is about an event when the event is the thing, person, calendar, day or kind of event it names, "
    "even in other words. Do not guess: if no rule clearly fits, answer NONE."
)
CHECK_FORMAT = "Answer with ARM, SKIP or NONE, a | and the rule in under 8 words, e.g. NONE|no rule fits."


def rule_lines(event):
    return [f"- {rule}" for rule in event["rules"]]


def request(event, variant, platform):
    """(instructions, prompt, answer shape) for one event."""
    ios = platform == "apple"
    instructions = sa.IOS_INSTRUCTIONS if ios else sa.ANDROID_INSTRUCTIONS
    question = sa.IOS_QUESTION if ios else sa.ANDROID_QUESTION
    lines = sa.event_lines(event)
    if variant == "user":
        lines += ["Their own rules, which come before everything else:"] + rule_lines(event)
    elif variant == "system":
        instructions += "\nThe person's own rules come before everything above:\n" + "\n".join(rule_lines(event))
    elif variant == "check":
        # Without the past choices: a rule beats a habit, and a small model mixes the two up.
        lines = sa.event_lines({**event, "examples": None})
        ask = "Which applies to this event: ARM, SKIP or NONE?"
        return (CHECK if ios else CHECK + "\n" + CHECK_FORMAT,
                "\n".join(["Rules:"] + rule_lines(event) + [""] + lines + [ask if ios else f"{ask} {CHECK_FORMAT}"]),
                "rule")
    return instructions, "\n".join(lines + [question]), "arm"


def write_requests(platform):
    rows = []
    for event in sa.load_events(RULES):
        for variant in VARIANTS:
            instructions, prompt, shape = request(event, variant, platform)
            rows.append({"id": f"{event['id']}/{variant}", "instructions": instructions, "prompt": prompt, "shape": shape})
    sa.write_jsonl(os.path.join(OUT, f"{platform}.requests.jsonl"), rows)


def parse_verdict(text):
    for line in (text or "").splitlines():
        head = line.strip().strip("`*\"' ").split("|")[0].strip("*`\"'. ").upper()
        if head in ("ARM", "SKIP", "NONE"):
            return head
    return None


def run_gemma(model, name):
    import run_gemma as rg

    respond = rg.litertlm_chat(model)
    rows = []
    for r in map(json.loads, open(os.path.join(OUT, "gemma.requests.jsonl"), encoding="utf-8")):
        start = time.monotonic()
        raw = respond([{"role": "system", "content": r["instructions"]}, {"role": "user", "content": r["prompt"]}], 20)
        rows.append({"id": r["id"], "verdict": parse_verdict(raw), "raw": raw,
                     "latency_ms": int((time.monotonic() - start) * 1000)})
        print(r["id"], rows[-1]["verdict"], raw.strip()[:70], flush=True)
    sa.write_jsonl(os.path.join(OUT, f"{name}.answers.jsonl"), rows)


def decision(answers, event_id, variant):
    verdict = answers.get(f"{event_id}/{variant}")
    if variant == "check" and verdict in ("NONE", None):
        verdict = answers.get(f"{event_id}/plain")
    return verdict


def score(split, show):
    events = [e for e in sa.load_events(RULES) if sa.in_split(e, split)]
    print(f"{len(events)} events, split {split}\n")
    print("| Model | Variant | " + " | ".join(KINDS) + " | All | Must ring, silenced | No answer |")
    print("|---|---|" + "---|" * (len(KINDS) + 3))
    for path in sorted(p for p in os.listdir(OUT) if p.endswith(".answers.jsonl")):
        answers = {r["id"]: r.get("verdict") for r in map(json.loads, open(os.path.join(OUT, path), encoding="utf-8"))}
        name = path.removesuffix(".answers.jsonl")
        for variant in VARIANTS:
            got = [(e, decision(answers, e["id"], variant)) for e in events]
            right = lambda pairs: sum(v == e["expected"].upper() for e, v in pairs)
            cells = [f"{right(k)}/{len(k)}" for k in ([p for p in got if p[0]["kind"] == kind] for kind in KINDS)]
            silenced = sum(e["expected"] == "arm" and v == "SKIP" for e, v in got)
            print(f"| {name} | {variant} | " + " | ".join(cells)
                  + f" | {100 * right(got) / len(got):.0f}% | {silenced} | {sum(v is None for _, v in got)} |")
            if show == variant:
                for e, v in got:
                    if v != e["expected"].upper():
                        print(f"    {e['id']} {e['kind']}: {e['title']} / {e['rules']} -> {v}"
                              f" (check said {answers.get(e['id'] + '/check')})")


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("command", choices=("requests", "gemma", "score"))
    parser.add_argument("target", nargs="?", help="requests: apple or gemma; gemma: the .litertlm file")
    parser.add_argument("--name", default="gemma")
    parser.add_argument("--split", choices=sa.SPLITS, default="all")
    parser.add_argument("--show", choices=VARIANTS, help="list this variant's mistakes")
    args = parser.parse_args()
    if args.command == "requests":
        write_requests(args.target)
    elif args.command == "gemma":
        run_gemma(args.target, args.name)
    else:
        score(args.split, args.show)
