#!/usr/bin/env bash
# Fine-tunes Gemma 3 1B IT on the shared smart-arming rules, so Android answers like the
# iPhone's Apple model, then scores it and converts it for the Android app. What it does,
# in order, on an Apple-silicon Mac (8 GB is enough; about 3 hours, mostly the labelling):
#
#   1. gen_train.py: 3,000 synthetic events, none sharing a title with events.jsonl
#   2. Gemma 3 4B (Ollama, greedy) labels them with the Android instructions and prompt
#   3. make_sft.py: chat examples, 10% held out for validation
#   4. mlx-lm LoRA: 600 iterations, batch 4, 16 layers, lr 1e-4, prompt masked; fuse
#   5. run_gemma.py --backend mlx: the eval set, scored by compare.py like every other model
#   6. litert-torch export_hf: int4 (blockwise) .litertlm for LiteRT-LM on Android
#
# Apple Foundation Models answers are only ever used to score, never to label.
# Base weights: unsloth/gemma-3-1b-it, an ungated copy of google/gemma-3-1b-it (same file
# size and tokenizer); the Gemma Terms of Use apply to it and to the fine-tune.
#
#   WORK=/Volumes/ExternalSSD/models ./finetune.sh
set -euo pipefail
cd "$(dirname "$0")"
WORK="${WORK:-/Volumes/ExternalSSD/models}"
PY=.venv/bin/python
export HF_HOME="${HF_HOME:-$WORK/hf-home}"
mkdir -p "$WORK"

python3 gen_train.py
command -v ollama >/dev/null || brew install ollama
pgrep -f "ollama serve" >/dev/null || { OLLAMA_MODELS="$WORK/ollama-models" ollama serve >"$WORK/ollama.log" 2>&1 & sleep 3; }
ollama pull gemma3:4b
python3 run_gemma.py --model gemma3:4b --events results/train/train-events.jsonl --out "$WORK/train-labels-gemma3-4b.jsonl"
ollama stop gemma3:4b
python3 make_sft.py --labels "$WORK/train-labels-gemma3-4b.jsonl" --out "$WORK/sft"

$PY -m pip install -q mlx-lm huggingface_hub
.venv/bin/hf download unsloth/gemma-3-1b-it --local-dir "$WORK/gemma-3-1b-it"
$PY -m mlx_lm lora --model "$WORK/gemma-3-1b-it" --train --data "$WORK/sft" --fine-tune-type lora --mask-prompt \
  --num-layers 16 --batch-size 4 --iters 600 --learning-rate 1e-4 --steps-per-eval 100 --val-batches 25 \
  --max-seq-length 1024 --grad-checkpoint --seed 0 --adapter-path "$WORK/adapters-1b"
$PY -m mlx_lm fuse --model "$WORK/gemma-3-1b-it" --adapter-path "$WORK/adapters-1b" --save-path "$WORK/calarm-gemma3-1b-ft"
for f in tokenizer.model special_tokens_map.json added_tokens.json; do cp -n "$WORK/gemma-3-1b-it/$f" "$WORK/calarm-gemma3-1b-ft/"; done

$PY run_gemma.py --backend mlx --model "$WORK/calarm-gemma3-1b-ft"
python3 compare.py --split holdout --b calarm-gemma3-1b-ft

[ -x "$WORK/conv-venv/bin/python" ] || { python3 -m venv "$WORK/conv-venv"; "$WORK/conv-venv/bin/pip" install -q litert-torch; }
"$WORK/conv-venv/bin/python" -m litert_torch.generative.export_hf "$WORK/calarm-gemma3-1b-ft" \
  --output_dir "$WORK/litert-ft" --quantization_recipe=dynamic_wi4b32_afp32 --cache_length=4096
