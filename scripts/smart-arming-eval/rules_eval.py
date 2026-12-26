#!/usr/bin/env python3
"""Do the models follow a person's own rules? Runs rules.jsonl (events that carry `rules`).

    python3 rules_eval.py requests apple           # results/rules/apple.requests.jsonl
    .build/run_requests results/rules/apple.requests.jsonl results/rules/apple.answers.jsonl
    python3 rules_eval.py requests gemma
    <venv with litert-lm>/bin/python rules_eval.py gemma /path/model.litertlm
    python3 rules_eval.py score                    # add --split holdout to judge a tuned prompt

Variants:
  user    the rules in the prompt, between the past choices and the question
  system  the rules at the end of the instructions: what the iPhone app sends
  check   ask first which rule is about the event; only NONE goes on to the normal prompt, so an
          event no rule is about gets the answer it always got. A SKIP picked from several rules
          is asked again with that rule alone; if it does not hold, the others are asked without it:
          what the Android app does
  plain   no rules at all: how much of the score the model gets without them
"""

import argparse
import json
import os
import time

import gen_rules_train
import smart_arming as sa

RULES = os.path.join(sa.HERE, "rules.jsonl")
OUT = os.path.join(sa.RESULTS, "rules")
VARIANTS = {"apple": ("plain", "user", "system"), "gemma": ("plain", "system", "check")}
# Topics gen_rules_train.py leaves out: does the fine-tune match rules, or only the topics it saw?
UNSEEN = gen_rules_train.HELD_OUT
KINDS = ("never", "always", "several", "beats", "unrelated")

def request(event, variant, platform):
    """(instructions, prompt) for one event."""
    ios = platform == "apple"
    instructions = sa.IOS_INSTRUCTIONS if ios else sa.ANDROID_INSTRUCTIONS
    lines = sa.event_lines(event)
    if variant == "check":
        return sa.CHECK_INSTRUCTIONS, sa.check_prompt(event)
    if variant == "user":
        lines += ["Their own rules, which come before everything else:"] + [f"- {rule}" for rule in event["rules"]]
    elif variant == "system":
        instructions = sa.with_rules(instructions, event["rules"])
    return instructions, "\n".join(lines + [sa.IOS_QUESTION if ios else sa.ANDROID_QUESTION])


def write_requests(platform):
    rows = []
    for event in sa.load_events(RULES):
        for variant in VARIANTS[platform]:
            instructions, prompt = request(event, variant, platform)
            rows.append({"id": f"{event['id']}/{variant}", "instructions": instructions, "prompt": prompt})
    sa.write_jsonl(os.path.join(OUT, f"{platform}.requests.jsonl"), rows)


def verdict(request_id, raw, events):
    event_id, variant = request_id.split("/")
    if variant == "check":
        parsed = sa.parse_check(raw, events[event_id]["rules"])
        return parsed and parsed[1]
    parsed = sa.parse(raw)
    return None if parsed is None else "ARM" if parsed[0] else "SKIP"


def check_rules(event, ask, raw, rounds=3):
    """`SmartArming.checkRules` on Android, given the answer to its first question: (verdict, every answer)."""
    left, asked = event["rules"], [raw]
    for _ in range(rounds):
        if not left:
            break
        if raw is None:
            raw = ask({**event, "rules": left})
            asked.append(raw)
        picked = sa.parse_check(raw, left)
        if picked is None or picked[1] != "SKIP" or len(left) == 1:
            return picked and picked[1], asked
        asked.append(ask({**event, "rules": [picked[0]]}))
        alone = sa.parse_check(asked[-1], [picked[0]])
        if alone is None or alone[1] == "SKIP":
            return alone and "SKIP", asked
        left, raw = [rule for rule in left if rule != picked[0]], None
    return "NONE", asked


def run_gemma(model, name):
    import run_gemma as rg

    respond = rg.litertlm_chat(model)
    events = {e["id"]: e for e in sa.load_events(RULES)}
    rows = []
    for r in map(json.loads, open(os.path.join(OUT, "gemma.requests.jsonl"), encoding="utf-8")):
        start = time.monotonic()
        raw = respond([{"role": "system", "content": r["instructions"]}, {"role": "user", "content": r["prompt"]}], 20)
        row = {"id": r["id"], "verdict": verdict(r["id"], raw, events), "raw": raw}
        event = events[r["id"].split("/")[0]]
        if r["id"].endswith("/check"):
            ask = lambda event: respond([{"role": "system", "content": sa.CHECK_INSTRUCTIONS},
                                         {"role": "user", "content": sa.check_prompt(event)}], 20)
            row["verdict"], row["asked"] = check_rules(event, ask, raw)
        rows.append({**row, "latency_ms": int((time.monotonic() - start) * 1000)})
        print(r["id"], rows[-1]["verdict"], raw.strip()[:70], flush=True)
    sa.write_jsonl(os.path.join(OUT, f"{name}.answers.jsonl"), rows)


def decision(answers, event_id, variant):
    verdict = answers.get(f"{event_id}/{variant}")
    if variant == "check" and verdict == "NONE":
        verdict = answers.get(f"{event_id}/plain")
    return verdict


def score(split, show):
    events = [e for e in sa.load_events(RULES) if sa.in_split(e, split)]
    print(f"{len(events)} events, split {split}\n")
    print("| Model | Variant | " + " | ".join(KINDS) + " | Unseen topics | All | Must ring, silenced | No answer |")
    print("|---|---|" + "---|" * (len(KINDS) + 4))
    for path in sorted(p for p in os.listdir(OUT) if p.endswith(".answers.jsonl")):
        answers = {r["id"]: r.get("verdict") for r in map(json.loads, open(os.path.join(OUT, path), encoding="utf-8"))}
        name = path.removesuffix(".answers.jsonl")
        for variant in dict.fromkeys(v for vs in VARIANTS.values() for v in vs):
            if f"{events[0]['id']}/{variant}" not in answers:
                continue
            got = [(e, decision(answers, e["id"], variant)) for e in events]
            right = lambda pairs: sum(v == e["expected"].upper() for e, v in pairs)
            cells = [f"{right(k)}/{len(k)}" for k in ([p for p in got if p[0]["kind"] == kind] for kind in KINDS)]
            unseen = [p for p in got if p[0]["kind"] in ("never", "always") and any(w in p[0]["rules"][0].lower() for w in UNSEEN)]
            cells.append(f"{right(unseen)}/{len(unseen)}")
            silenced = sum(e["expected"] == "arm" and v == "SKIP" for e, v in got)
            print(f"| {name} | {variant} | " + " | ".join(cells)
                  + f" | {100 * right(got) / len(got):.0f}% | {silenced} | {sum(v is None for _, v in got)} |")
            if show == variant:
                for e, v in got:
                    if v != e["expected"].upper():
                        print(f"    {e['id']} {e['kind']}: {e['title']} / {e['rules']} -> {v}")



if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("command", choices=("requests", "gemma", "score"))
    parser.add_argument("target", nargs="?", help="requests: apple or gemma; gemma: the .litertlm file")
    parser.add_argument("--name", default="gemma")
    parser.add_argument("--split", choices=sa.SPLITS, default="all")
    parser.add_argument("--show", choices=("plain", "user", "system", "check"), help="list this variant's mistakes")
    args = parser.parse_args()
    if args.command == "requests":
        write_requests(args.target)
    elif args.command == "gemma":
        run_gemma(args.target, args.name)
    else:
        score(args.split, args.show)
