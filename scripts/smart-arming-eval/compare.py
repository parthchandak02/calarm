#!/usr/bin/env python3
"""Scores every results/*.jsonl against events.jsonl and against each other.

    python3 compare.py                     # Apple vs gemma3-1b is the headline pair
    python3 compare.py --a apple --b qwen3-0.6b

Writes results/report.md and prints it. Standard library only.

Recall on "arm" matters most: an event the model should have armed and did not is a meeting
the user may miss. An error, refusal or timeout changes nothing in the app, so it leaves the
event silent: the "app recall" column counts it as a miss.
"""

import argparse
import glob
import json
import os
import statistics
from itertools import combinations

import smart_arming as sa


def load_results(directory):
    models = {}
    for path in sorted(glob.glob(os.path.join(directory, "*.jsonl"))):
        name = os.path.splitext(os.path.basename(path))[0]
        with open(path, encoding="utf-8") as f:
            models[name] = {row["id"]: row for row in map(json.loads, filter(str.strip, f))}
    return models


def pct(n, d):
    return "–" if d == 0 else f"{100 * n / d:.0f}%"


def ratio(n, d):
    return None if d == 0 else n / d


def metrics(events, rows):
    answered = labelled = correct = tp = fp = fn = errors = refusals = armed = 0
    app_tp = app_fn = 0
    latencies = []
    for event in events:
        row = rows.get(event["id"])
        if row is None:
            continue
        latencies.append(row.get("latency_ms", 0))
        arm = row.get("arm")
        if arm is None:
            errors += 1
            refusals += bool(row.get("refusal"))
        else:
            answered += 1
            armed += arm is True
        expected = event["expected"]
        if expected == "either":
            continue
        if expected == "arm":
            if arm is True:
                app_tp += 1
            else:
                app_fn += 1
        if arm is None:
            continue
        labelled += 1
        want = expected == "arm"
        correct += arm == want
        tp += arm and want
        fp += arm and not want
        fn += (not arm) and want
    total = answered + errors
    return {
        "total": total,
        "accuracy": ratio(correct, labelled),
        "precision": ratio(tp, tp + fp),
        "recall": ratio(tp, tp + fn),
        "app_recall": ratio(app_tp, app_tp + app_fn),
        "errors": ratio(errors, total),
        "refusals": refusals,
        "latency": statistics.median(latencies) if latencies else None,
        "labelled": labelled,
        "missed": fn,
        "armed": armed,
    }


def cohen_kappa(pairs):
    n = len(pairs)
    if n == 0:
        return None
    observed = sum(a == b for a, b in pairs) / n
    pa = sum(a for a, _ in pairs) / n
    pb = sum(b for _, b in pairs) / n
    expected = pa * pb + (1 - pa) * (1 - pb)
    if expected == 1:
        return 1.0 if observed == 1 else 0.0
    return (observed - expected) / (1 - expected)


def both_answered(events, a, b):
    out = []
    for event in events:
        ra, rb = a.get(event["id"]), b.get(event["id"])
        if ra and rb and ra.get("arm") is not None and rb.get("arm") is not None:
            out.append((event, ra["arm"], rb["arm"]))
    return out


def fmt(value, kind="pct"):
    if value is None:
        return "–"
    if kind == "pct":
        return f"{100 * value:.0f}%"
    if kind == "kappa":
        return f"{value:.2f}"
    return f"{value:.0f}"


def report(events, models, a_name, b_name, split="all"):
    title = "# Smart arming: on-device model comparison"
    if split != "all":
        title += f" ({split} split: {'odd' if split == 'tune' else 'even'} ids)"
    lines = [title, ""]
    counts = {k: sum(e["expected"] == k for e in events) for k in ("arm", "skip", "either")}
    lines.append(f"{len(events)} events: {counts['arm']} arm, {counts['skip']} skip, "
                 f"{counts['either']} either (not scored). "
                 f"{sum('examples' in e for e in events)} carry past choices.")
    lines.append("")
    if not models:
        lines.append("No results yet: run the model scripts first (see README.md).")
        return "\n".join(lines)

    lines += [
        "## Per model",
        "",
        "Accuracy, precision and recall are over answered, labelled events. App recall counts an "
        "error as a miss, because the app leaves such an event silent.",
        "",
        "| Model | Events | Armed | Accuracy | Arm precision | Arm recall | App recall | Missed arms | Errors | Refusals | Median latency |",
        "|---|---|---|---|---|---|---|---|---|---|---|",
    ]
    for name, rows in models.items():
        m = metrics(events, rows)
        lines.append(
            f"| {name} | {m['total']} | {m['armed']} | {fmt(m['accuracy'])} | {fmt(m['precision'])} | "
            f"{fmt(m['recall'])} | {fmt(m['app_recall'])} | {m['missed']} | {fmt(m['errors'])} | "
            f"{m['refusals']} | {fmt(m['latency'], 'ms')} ms |"
        )

    with_examples = [e for e in events if "examples" in e and e["expected"] != "either"]
    if with_examples:
        lines += ["", "## Following past choices", "",
                  f"Accuracy on the {len(with_examples)} events whose prompt lists the person's past choices.", "",
                  "| Model | Accuracy |", "|---|---|"]
        for name, rows in models.items():
            m = metrics(with_examples, rows)
            lines.append(f"| {name} | {fmt(m['accuracy'])} |")

    lines += ["", "## Agreement", "", "Over events both models answered.", "",
              "| Pair | Both answered | Agreement | Cohen's kappa |", "|---|---|---|---|"]
    for x, y in combinations(models, 2):
        pairs = both_answered(events, models[x], models[y])
        agree = sum(p == q for _, p, q in pairs)
        kappa = cohen_kappa([(p, q) for _, p, q in pairs])
        lines.append(f"| {x} vs {y} | {len(pairs)} | {pct(agree, len(pairs))} | {fmt(kappa, 'kappa')} |")

    if a_name in models and b_name in models:
        pairs = both_answered(events, models[a_name], models[b_name])
        differ = [(e, p, q) for e, p, q in pairs if p != q]
        lines += ["", f"## {a_name} vs {b_name}: every disagreement ({len(differ)})", ""]
        if differ:
            lines += [f"| Event | Expected | {a_name} | {b_name} | {a_name} reason | {b_name} reason |",
                      "|---|---|---|---|---|---|"]
            for e, p, q in differ:
                ra = models[a_name][e["id"]].get("reason") or ""
                rb = models[b_name][e["id"]].get("reason") or ""
                title = e["title"].replace("|", "\\|")
                lines.append(f"| {e['id']} {title} | {e['expected']} | {'arm' if p else 'skip'} | "
                             f"{'arm' if q else 'skip'} | {ra.replace('|', '/')} | {rb.replace('|', '/')} |")
    else:
        missing = [n for n in (a_name, b_name) if n not in models]
        lines += ["", f"No headline comparison: missing results/{', results/'.join(missing)}.jsonl."]

    lines += ["", "## Missed arms", "", "Events labelled arm that a model left silent (skip, error or no row).", ""]
    for name, rows in models.items():
        missed = [e for e in events if e["expected"] == "arm"
                  and (rows.get(e["id"]) or {}).get("arm") is not True]
        titles = ", ".join(f"{e['id']} {e['title']}" for e in missed) or "none"
        lines.append(f"- **{name}** ({len(missed)}): {titles}")

    if "apple" in models:
        mismatched = [e["id"] for e in events
                      if e["id"] in models["apple"]
                      and models["apple"][e["id"]].get("prompt") not in (None, sa.ios_prompt(e))]
        if mismatched:
            lines += ["", f"**Warning:** run_apple.swift built a different prompt from smart_arming.py "
                          f"for {', '.join(mismatched)}. Fix the port before trusting the comparison."]
    return "\n".join(lines) + "\n"


def main():
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("--a", default="apple")
    parser.add_argument("--b", default="gemma3-1b")
    parser.add_argument("--events", default=sa.EVENTS)
    parser.add_argument("--results", default=sa.RESULTS)
    parser.add_argument("--split", choices=sa.SPLITS, default="all",
                        help="tune: odd ids, the events prompts were tuned on; holdout: even ids, never tuned on")
    args = parser.parse_args()
    events = [e for e in sa.load_events(args.events) if sa.in_split(e, args.split)]
    models = load_results(args.results)
    text = report(events, models, args.a, args.b, args.split)
    os.makedirs(args.results, exist_ok=True)
    notes = os.path.join(args.results, "finetune.md")
    if args.split == "all" and os.path.exists(notes):
        with open(notes, encoding="utf-8") as f:
            text += "\n\n" + f.read()
    name = "report.md" if args.split == "all" else f"report-{args.split}.md"
    with open(os.path.join(args.results, name), "w", encoding="utf-8") as f:
        f.write(text)
    print(text)


if __name__ == "__main__":
    main()
