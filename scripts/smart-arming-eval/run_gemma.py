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
    .venv/bin/python run_gemma.py --backend mlx --model /path/to/fused-model   # an MLX model, e.g. a fine-tune
    <venv with litert-lm>/bin/python run_gemma.py --backend litertlm --model /path/model.litertlm --out ...
                                            # the very file the Android app loads, on LiteRT-LM's CPU backend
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


def mlx_chat(path):
    """A respond(messages, timeout) over an MLX model folder: greedy, at most 64 new tokens."""
    from mlx_lm import generate, load
    from mlx_lm.sample_utils import make_sampler

    model, tokenizer = load(path)
    greedy = make_sampler(temp=0.0)

    def respond(messages, timeout):
        prompt = tokenizer.apply_chat_template(messages, add_generation_prompt=True, tokenize=False)
        return generate(model, tokenizer, prompt=prompt, max_tokens=64, sampler=greedy)

    return respond


def litertlm_chat(path):
    """A respond(messages, timeout) over a .litertlm file, set up like android/.../GemmaModel.kt:
    the instructions as the system message, a fresh conversation per event, top-k 1."""
    import litert_lm

    engine = litert_lm.Engine(path, backend=litert_lm.Backend.CPU())
    greedy = litert_lm.SamplerConfig(top_k=1, top_p=1.0, temperature=0.0)

    def respond(messages, timeout):
        system = next((m["content"] for m in messages if m["role"] == "system"), None)
        user = next(m["content"] for m in messages if m["role"] == "user")
        conversation = engine.create_conversation(system_message=system, sampler_config=greedy, max_output_tokens=64)
        try:
            reply = conversation.send_message(user)
            return "".join(getattr(c, "text", "") or "" for c in reply.contents) if hasattr(reply, "contents") else str(reply)
        finally:
            close = getattr(conversation, "close", None)
            if close:
                close()

    return respond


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
    parser.add_argument("--backend", choices=("ollama", "mlx", "litertlm"), default="ollama",
                        help="mlx: load --model (a local folder) with mlx-lm, greedy, as the phone would")
    args = parser.parse_args()
    if not args.host.startswith("http"):
        args.host = "http://" + args.host

    if args.backend in ("mlx", "litertlm"):
        name = os.path.basename(os.path.normpath(args.model)).removesuffix(".litertlm")
    else:
        name = args.model.replace(":", "-").replace("/", "-")
    if args.single_prompt:
        name += "-single"
    out = args.out or os.path.join(sa.RESULTS, f"{name}.jsonl")
    events = sa.load_events(args.events)

    if args.backend == "mlx":
        respond = mlx_chat(args.model)
    elif args.backend == "litertlm":
        respond = litertlm_chat(args.model)
    else:
        respond = lambda messages, timeout: chat(args.host, args.model, messages, timeout)
    try:
        respond([{"role": "user", "content": "Say OK."}], 300)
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
            raw = respond(messages, sa.TIMEOUT_SECONDS)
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
