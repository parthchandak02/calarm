## Fine-tuned Gemma 3 1B for Android

Goal: Android answers like the iPhone's Apple model. Gemma 3 1B IT was fine-tuned on the shared
rules, never on Apple's answers or on any eval event. Steps and settings are in `finetune.sh`.

- **Training data:** `gen_train.py` made 3,000 synthetic events (seeded; 1,271 distinct titles;
  every title differs from all eval titles after dropping case, spaces and punctuation; 195 look-alikes
  dropped). 15% carry past choices, some are non-English or have typos.
- **Teacher:** Gemma 3 4B (`gemma3:4b`, Ollama, greedy), the largest Gemma that fits this 8 GB Mac,
  with the exact Android instructions and prompt. On the holdout it scored 82% and agreed with Apple
  83% (kappa 0.49). It labelled all 3,000 events (none unreadable; 84% ARM):
  `train/train-labels-gemma3-4b.jsonl`.
- **Student:** Gemma 3 1B IT, base weights `unsloth/gemma-3-1b-it` (ungated copy of
  `google/gemma-3-1b-it`, same file size and tokenizer; Gemma Terms of Use apply). LoRA with mlx-lm:
  16 layers, rank 8 (4.0M of 1.0B parameters), batch 4, 600 iterations, lr 1e-4, prompt masked,
  2,700 train / 300 validation. Validation loss 9.02 → 1.03 (100) → 0.72 (300) → 0.55 (600), still
  falling, no overfitting. 38 minutes on an M2. Adapter fused into `calarm-gemma3-1b-ft`.
- **Android file:** litert-torch `export_hf`, int4 blockwise (`dynamic_wi4b32_afp32`), cache 4096,
  prefill 128/1024: `model.litertlm`, 576,241,664 bytes,
  SHA-256 `afaa1e5de3060a09b35282dc7e2e350f14fba74edd00f17b736d970d84067138`. Scored here through
  LiteRT-LM's own runtime (`run_gemma.py --backend litertlm`, CPU, top-k 1) as
  `calarm-gemma3-1b-ft-int4`. Not published.

Holdout (even ids, 63 events):

| Model | Armed | Accuracy | Arm recall | Failures | Agrees with Apple | Kappa |
|---|---|---|---|---|---|---|
| Apple Foundation Models | 46 | 88% | 97% | 0% | – | – |
| Stock Gemma 3 1B (Ollama Q4, the earlier baseline) | 52 | 70% | 89% | 0% | 71% | 0.18 |
| Stock Gemma 3 1B (MLX bf16) | 41 | 64% | 73% | 0% | 63% | 0.15 |
| Teacher Gemma 3 4B | 53 | 82% | 100% | 0% | 83% | 0.49 |
| **Fine-tuned 1B (MLX bf16)** | 48 | **91%** | **100%** | 0% | 81% | 0.50 |
| **Fine-tuned 1B, int4 .litertlm** | 50 | **89%** | **100%** | 0% | **84%** | **0.56** |

On all 126 events the int4 file scores 87% with 97% arm recall and agrees with Apple 85%
(kappa 0.62). It is slower on this Mac's CPU (median 1.6 s per event through LiteRT-LM, against
0.5 s in MLX); the app allows 20 s.

## Second fine-tune: the user's own rules (2026-12-25)

Goal: the first fine-tune ignored a person's own rules (57% on `rules.jsonl`). `finetune_rules.sh`
starts from it and adds the question "which rule is about this event?".

- **Training data:** `gen_rules_train.py`: synthetic events with rules, mixed with the first round's
  events. No event or topic list from `rules.jsonl`; some topics are left out on purpose ("Unseen").
- **Settings:** as the first round, batch 4, 1,500 iterations. Validation loss 2.04 (1), 0.62 (250),
  0.39 (500), 0.37 (750), 0.35 (1000), 0.40 (1250), 0.37 (1500). The iteration 1000 checkpoint was
  exported too and is worse: 79% on rules with 11 events wrongly silenced.
- **Android file:** published as `model-gemma3-1b-calarm-v2`, 576,241,664 bytes,
  SHA-256 `e9ab76ce0bd4fb5ce3cd61fec18c871118285474e2ee964e4b720e26aa50c3e5`.
- **Rules, 82 cases:** 90% as trained, 95% with the app's closest-rule match and second look at a
  silencing rule (93% on the holdout; 5 then 3 events wrongly silenced). Those were written after
  seeing the mistakes on all 82, so read the 95% as a little generous.
- **Ordinary events, 63 on the holdout:** 84%, recall 100%, against 89% and 100% before. Three more
  events ring that should not: a tentative team lunch, lunch and a sprint retro.
