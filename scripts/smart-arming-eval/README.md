# Smart arming eval

Runs the same 126 synthetic calendar events through three on-device models and compares their
answers, so we can see whether Android (Gemma) decides like iPhone (Apple Intelligence), and
how an open "System 1" decision model (Laya) does on the same job.

| Script | Model | Prompt |
|---|---|---|
| `run_apple.swift` | Apple Foundation Models, the model the iPhone app uses | iOS instructions and prompt, `@Generable` answer, greedy |
| `run_gemma.py` | Gemma 3 1B instruct via Ollama (`--model` for others) | Android instructions as system message, Android prompt, Android parser |
| `run_laya.py` | [Laya](https://huggingface.co/convaiinnovations/laya), Apache-2.0, 0.4B | The iOS prompt minus its question as the state, three question variants |
| `compare.py` | – | Scores, agreement, kappa, every Apple ≠ Gemma event → `results/report.md` |

The prompt text is a faithful port of `Calarm/Models/SmartArming.swift` and
`android/.../core/SmartArming.kt` (`smart_arming.py`, and again in Swift inside
`run_apple.swift`). If either app's prompt changes, change these too; `compare.py` warns when
the Swift and Python prompts disagree, and `python3 test_eval.py` checks the parser against
the Android unit tests.

`events.jsonl` is synthetic. Each line is one event with the fields the apps send the model,
plus `expected` (`arm`, `skip`, or `either` for genuinely ambiguous events, which are not
scored) and `why`. Twelve events carry `examples`, the person's past choices, to test whether a
model follows habits. The label is: would a typical busy person want a loud alarm so they do
not miss it.

`medicine.jsonl` is 15 medicine reminders that must ring and 15 ordinary ones that must not. Both
runners take an events file (`run_apple <events> <out>`, `run_gemma.py --events --out`).

## Run it on the Mac mini

Everything runs offline once the models are downloaded. About 2.5 GB of downloads in all
(Gemma 0.8 GB, Laya 0.8 GB, PyTorch and friends about 1 GB): the mini is short on disk, so
see *Clean up* at the end.

```bash
cd ~/projects/calarm/scripts/smart-arming-eval
mkdir -p results
```

### 1. Apple Foundation Models (about 2–4 minutes)

```bash
mkdir -p .build
xcrun swiftc -O -parse-as-library -target arm64-apple-macos26.0 run_apple.swift -o .build/run_apple
.build/run_apple            # writes results/apple.jsonl
```

If it prints that Apple Intelligence is off or not ready:

1. System Settings → Apple Intelligence & Siri → turn on **Apple Intelligence**. It needs the
   Mac's language and Siri's language set to a supported one (English (US) is safest).
2. Wait for the model to download (the same pane shows progress; it can take a while), then
   run `.build/run_apple` again.

The model may refuse to start from a plain SSH session with no one logged in at the Mac. If
it reports unavailable over SSH but the setting is on, run it in an `hc` terminal or from a
logged-in Screen Sharing session.

### 2. Gemma 3 1B (about 1–2 minutes after the download)

```bash
command -v ollama || brew install ollama
ollama serve > /tmp/ollama.log 2>&1 &   # skip if the Ollama app or service is already running
ollama pull gemma3:1b
python3 run_gemma.py        # writes results/gemma3-1b.jsonl
```

Optional comparisons, each to its own file:

```bash
ollama pull gemma3:270m && python3 run_gemma.py --model gemma3:270m
ollama pull qwen3:0.6b  && python3 run_gemma.py --model qwen3:0.6b
python3 run_gemma.py --single-prompt   # the whole Android prompt as one user message
```

### 3. Laya (about 1–3 minutes after the download)

```bash
python3 -m venv .venv
.venv/bin/python -m pip install --upgrade pip laya
USE_TF=0 .venv/bin/python run_laya.py   # writes results/laya.jsonl, laya-choice.jsonl, laya-ab.jsonl
```

`USE_TF=0` is the model card's fix for `laya.load()` hanging. The first run downloads the
checkpoint from Hugging Face. `--subfolder multilingual` tries the multilingual checkpoint,
which may do better on the eight non-English titles.

Laya answers the question three ways, scored as separate models: `laya` is a yes/no
probability armed at 0.5 or more; `laya-choice` picks between `arm` and `skip`
definitions; `laya-ab` asks the same with neutral keys `A`/`B`, which the model card suggests
when yes/no answers look stuck.

### 4. Compare

```bash
python3 compare.py          # prints and writes results/report.md
python3 compare.py --b gemma3-270m   # another headline pair
python3 compare.py --split holdout   # even ids only: results/report-holdout.md
```

Tune prompts on odd ids only (`--split tune`) and judge them on even ids (`--split holdout`),
which no prompt change was ever chosen against. `python3 test_eval.py` fails when the rules in
`Calarm/Models/SmartArming.swift`, `android/.../core/SmartArming.kt`, `run_apple.swift` and
`smart_arming.py` drift apart.

Read **App recall** first: it is the share of must-ring events that actually got an alarm,
counting errors and refusals as misses, since the app leaves such an event silent. Then the
Apple vs Gemma agreement and kappa (above 0.6 is substantial agreement), and the list of
disagreements.

### Clean up

```bash
ollama rm gemma3:1b gemma3:270m qwen3:0.6b
rm -rf .venv .build ~/.cache/huggingface/hub/models--convaiinnovations--laya
```

## Result format

Every runner writes one JSON line per event:
`{"id", "arm": true|false|null, "reason", "latency_ms", "error", "refusal"}`, plus `prompt`
(Apple), `raw` (Ollama models) and `probability` (Laya). `arm` is null when the model failed,
refused, timed out (20 s, as in the apps) or answered in a shape the parser cannot read.
`compare.py` scores every `results/*.jsonl` it finds.

## Fine-tuning Gemma 3 1B for Android

`finetune.sh` runs the whole pipeline: `gen_train.py` (3,000 synthetic events, none like an
eval title), Gemma 3 4B as teacher, `make_sft.py`, an mlx-lm LoRA fine-tune of Gemma 3 1B IT,
the eval through `run_gemma.py --backend mlx`, and the int4 `.litertlm` export with
litert-torch, scored again with `--backend litertlm`. Results and settings are in
`results/finetune.md`, which `compare.py` appends to `results/report.md`. Apple's answers
only score models; they are never training labels.
