#!/usr/bin/env bash
# Teaches CALarm's fine-tuned Gemma 3 1B to match a person's own rules (after finetune.sh, whose
# output it starts from), scores it on both evals and exports the .litertlm for Android.
#
#   WORK=/Volumes/ExternalSSD/models ./finetune_rules.sh
set -euo pipefail
cd "$(dirname "$0")"
WORK="${WORK:-/Volumes/ExternalSSD/models}"
PY="${PY:-.venv/bin/python}"
CONV="$WORK/conv-venv/bin/python"
export HF_HOME="${HF_HOME:-$WORK/hf-home}"
NAME=calarm-gemma3-1b-rules

python3 gen_rules_train.py --base "$WORK/sft" --out "$WORK/sft-rules"
$PY -m mlx_lm lora --model "$WORK/calarm-gemma3-1b-ft" --train --data "$WORK/sft-rules" --fine-tune-type lora --mask-prompt \
  --num-layers 16 --batch-size 4 --iters "${ITERS:-1500}" --learning-rate 1e-4 --steps-per-eval 250 --val-batches 25 \
  --save-every 500 --max-seq-length 1024 --grad-checkpoint --seed 0 --adapter-path "$WORK/adapters-rules"
$PY -m mlx_lm fuse --model "$WORK/calarm-gemma3-1b-ft" --adapter-path "$WORK/adapters-rules" --save-path "$WORK/$NAME"
for f in tokenizer.model special_tokens_map.json added_tokens.json; do cp -n "$WORK/gemma-3-1b-it/$f" "$WORK/$NAME/" || true; done

"$CONV" -m litert_torch.generative.export_hf "$WORK/$NAME" \
  --output_dir "$WORK/litert-rules" --quantization_recipe=dynamic_wi4b32_afp32 --cache_length=4096
"$CONV" run_gemma.py --backend litertlm --model "$WORK/litert-rules/model.litertlm" --out "results/$NAME-int4.jsonl"
"$CONV" rules_eval.py gemma "$WORK/litert-rules/model.litertlm" --name gemma-v2
python3 compare.py --split holdout --b "$NAME-int4"
python3 rules_eval.py score
shasum -a 256 "$WORK/litert-rules/model.litertlm"
