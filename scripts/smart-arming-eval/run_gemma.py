#!/usr/bin/env python3
"""Runs every event through a small open model in Ollama, the way the Android app prompts.

The Android instructions go in as the system message (Ollama folds it into Gemma's first user
turn, which is where the Android app puts it too), the user message is the Android prompt from
"Event:" on, ending with its ARM|reason / SKIP|reason line, and the answer is read with a port
of the Android parser. An answer the parser cannot read counts as an error, as on the phone.

    python3 run_gemma.py                    # gemma3:1b -> results/gemma3-1b.jsonl
    python3 run_gemma.py --model gemma3:270m
    python3 run_gemma.py --model qwen3:0.6b
    python3 run_gemma.py --single-prompt    # one user message, exactly the Android prompt
"""

import argparse
import json
import os
import sys
import time
import urllib.error
import urllib.request

import smart_arming as sa

# Ollama is local: never route it through an HTTP(S)_PROXY from the environment.
LOCAL = urllib.request.build_opener(urllib.request.ProxyHandler({}))


def chat(host, model, messages, timeout):
    body = {
        "model": model,
        "messages": messages,
        "stream": False,
        "options": {"temperature": 0, "seed": 0, "num_predict": 64},
        "keep_alive": "10m",
    }
    if model.startswith("qwen3"):
        body["think"] = False
    request = urllib.request.Request(
        f"{host}/api/chat",
        data=json.dumps(body).encode(),
        headers={"Content-Type": "application/json"},
    )
    with LOCAL.open(request, timeout=timeout) as response:
        return json.load(response)["message"]["content"]


def messages_for(event, single_prompt):
    if single_prompt:
        return [{"role": "user", "content": sa.android_prompt(event)}]
    return [
        {"role": "system", "content": sa.ANDROID_INSTRUCTIONS},
        {"role": "user", "content": sa.android_user_message(event)},
    ]


def main():
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("--model", default="gemma3:1b")
    parser.add_argument("--host", default=os.environ.get("OLLAMA_HOST", "http://localhost:11434"))
    parser.add_argument("--events", default=sa.EVENTS)
    parser.add_argument("--out", help="default: results/<model>.jsonl")
    parser.add_argument("--single-prompt", action="store_true",
                        help="send the whole Android prompt as one user message")
    args = parser.parse_args()
    if not args.host.startswith("http"):
        args.host = "http://" + args.host

    name = args.model.replace(":", "-").replace("/", "-")
    if args.single_prompt:
        name += "-single"
    out = args.out or os.path.join(sa.RESULTS, f"{name}.jsonl")
    events = sa.load_events(args.events)

    try:
        chat(args.host, args.model, [{"role": "user", "content": "Say OK."}], 300)
    except urllib.error.HTTPError as e:
        sys.exit(f"Ollama refused {args.model}: {e.read().decode(errors='replace')}\n"
                 f"Pull it first: ollama pull {args.model}")
    except (urllib.error.URLError, OSError) as e:
        sys.exit(f"Cannot reach Ollama at {args.host} ({e}). Start it with: ollama serve")

    rows = []
    for index, event in enumerate(events, 1):
        messages = messages_for(event, args.single_prompt)
        start = time.monotonic()
        raw, error, verdict = None, None, None
        try:
            raw = chat(args.host, args.model, messages, sa.TIMEOUT_SECONDS)
            verdict = sa.parse(raw)
            if verdict is None:
                error = "unparseable"
        except (TimeoutError, urllib.error.URLError, OSError) as e:
            error = f"request failed: {e}"
        latency = int((time.monotonic() - start) * 1000)
        if verdict is not None and latency > sa.TIMEOUT_SECONDS * 1000:
            verdict, error = None, f"timeout after {sa.TIMEOUT_SECONDS} s"
        rows.append({
            "id": event["id"],
            "arm": verdict[0] if verdict else None,
            "reason": verdict[1] if verdict else None,
            "latency_ms": latency,
            "error": error,
            "refusal": False,
            "raw": raw,
        })
        label = "ERR " if verdict is None else ("ARM " if verdict[0] else "skip")
        print(f"{index:3d}/{len(events)} {label} {latency:5d} ms  {event['title']} — "
              f"{verdict[1] if verdict else error}", flush=True)

    sa.write_jsonl(out, rows)
    print(f"Wrote {out}")


if __name__ == "__main__":
    main()
