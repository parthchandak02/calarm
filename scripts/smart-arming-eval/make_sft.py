#!/usr/bin/env python3
"""Turns teacher-labelled training events into mlx-lm chat data for a LoRA fine-tune.

    python3 make_sft.py --labels /Volumes/ExternalSSD/models/train-labels-gemma3-4b.jsonl \\
        --out /Volumes/ExternalSSD/models/sft

Each example is exactly what the Android app sends (system = the shared instructions, user =
the prompt from "Event:" on) and the answer the student should give, normalised to ARM|reason
or SKIP|reason. Unparseable teacher answers are dropped. 10% goes to valid.jsonl, chosen by a
seeded shuffle.
"""

import argparse
import json
import os
import random

import smart_arming as sa


def main():
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("--events", default=os.path.join(sa.RESULTS, "train", "train-events.jsonl"))
    parser.add_argument("--labels", required=True)
    parser.add_argument("--out", required=True)
    parser.add_argument("--valid", type=float, default=0.1)
    parser.add_argument("--seed", type=int, default=0)
    args = parser.parse_args()

    events = {e["id"]: e for e in sa.load_events(args.events)}
    examples, dropped = [], 0
    with open(args.labels, encoding="utf-8") as f:
        for line in f:
            row = json.loads(line)
            if row.get("arm") is None:
                dropped += 1
                continue
            event = events[row["id"]]
            answer = f"{'ARM' if row['arm'] else 'SKIP'}|{row['reason']}"
            examples.append({"messages": [
                {"role": "system", "content": sa.ANDROID_INSTRUCTIONS},
                {"role": "user", "content": sa.android_user_message(event)},
                {"role": "assistant", "content": answer},
            ]})
    random.Random(args.seed).shuffle(examples)
    cut = int(len(examples) * args.valid)
    os.makedirs(args.out, exist_ok=True)
    sa.write_jsonl(os.path.join(args.out, "valid.jsonl"), examples[:cut])
    sa.write_jsonl(os.path.join(args.out, "train.jsonl"), examples[cut:])
    armed = sum(e["messages"][2]["content"].startswith("ARM") for e in examples)
    print(f"{len(examples) - cut} train, {cut} valid, {dropped} unparseable dropped; "
          f"{armed / max(1, len(examples)):.0%} ARM")


if __name__ == "__main__":
    main()
