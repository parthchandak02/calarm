# Smart arming: on-device model comparison

126 events: 71 arm, 40 skip, 15 either (not scored). 12 carry past choices.

## Per model

Accuracy, precision and recall are over answered, labelled events. App recall counts an error as a miss, because the app leaves such an event silent.

| Model | Events | Armed | Accuracy | Arm precision | Arm recall | App recall | Missed arms | Errors | Refusals | Median latency |
|---|---|---|---|---|---|---|---|---|---|---|
| apple | 126 | 88 | 84% | 83% | 94% | 94% | 4 | 0% | 0 | 690 ms |
| calarm-gemma3-1b-ft-int4 | 126 | 95 | 87% | 85% | 97% | 97% | 2 | 0% | 0 | 1625 ms |
| calarm-gemma3-1b-ft | 126 | 90 | 90% | 88% | 97% | 97% | 2 | 0% | 0 | 482 ms |
| gemma-3-1b-it | 126 | 81 | 63% | 71% | 72% | 72% | 20 | 0% | 0 | 494 ms |
| gemma3-1b | 126 | 100 | 66% | 69% | 85% | 85% | 11 | 0% | 0 | 344 ms |
| gemma3-270m | 126 | 0 | – | – | – | 0% | 0 | 100% | 0 | 45 ms |
| gemma3-4b | 126 | 107 | 79% | 76% | 100% | 100% | 0 | 0% | 0 | 1424 ms |
| laya-ab | 126 | 27 | 50% | 80% | 28% | 28% | 51 | 0% | 0 | 115 ms |
| laya-choice | 126 | 97 | 70% | 72% | 89% | 89% | 8 | 0% | 0 | 115 ms |
| laya | 126 | 1 | 37% | 100% | 1% | 1% | 70 | 0% | 0 | 115 ms |
| qwen3-0.6b | 126 | 126 | 64% | 64% | 100% | 100% | 0 | 0% | 0 | 91 ms |

## Following past choices

Accuracy on the 12 events whose prompt lists the person's past choices.

| Model | Accuracy |
|---|---|
| apple | 33% |
| calarm-gemma3-1b-ft-int4 | 75% |
| calarm-gemma3-1b-ft | 75% |
| gemma-3-1b-it | 67% |
| gemma3-1b | 58% |
| gemma3-270m | – |
| gemma3-4b | 67% |
| laya-ab | 50% |
| laya-choice | 83% |
| laya | 42% |
| qwen3-0.6b | 67% |

## Agreement

Over events both models answered.

| Pair | Both answered | Agreement | Cohen's kappa |
|---|---|---|---|
| apple vs calarm-gemma3-1b-ft-int4 | 126 | 85% | 0.62 |
| apple vs calarm-gemma3-1b-ft | 126 | 83% | 0.58 |
| apple vs gemma-3-1b-it | 126 | 58% | 0.05 |
| apple vs gemma3-1b | 126 | 70% | 0.21 |
| apple vs gemma3-270m | 0 | – | – |
| apple vs gemma3-4b | 126 | 80% | 0.45 |
| apple vs laya-ab | 126 | 39% | 0.00 |
| apple vs laya-choice | 126 | 64% | 0.09 |
| apple vs laya | 126 | 31% | 0.01 |
| apple vs qwen3-0.6b | 126 | 70% | 0.00 |
| calarm-gemma3-1b-ft-int4 vs calarm-gemma3-1b-ft | 126 | 94% | 0.86 |
| calarm-gemma3-1b-ft-int4 vs gemma-3-1b-it | 126 | 62% | 0.11 |
| calarm-gemma3-1b-ft-int4 vs gemma3-1b | 126 | 72% | 0.21 |
| calarm-gemma3-1b-ft-int4 vs gemma3-270m | 0 | – | – |
| calarm-gemma3-1b-ft-int4 vs gemma3-4b | 126 | 83% | 0.46 |
| calarm-gemma3-1b-ft-int4 vs laya-ab | 126 | 38% | 0.04 |
| calarm-gemma3-1b-ft-int4 vs laya-choice | 126 | 70% | 0.17 |
| calarm-gemma3-1b-ft-int4 vs laya | 126 | 25% | 0.01 |
| calarm-gemma3-1b-ft-int4 vs qwen3-0.6b | 126 | 75% | 0.00 |
| calarm-gemma3-1b-ft vs gemma-3-1b-it | 126 | 64% | 0.19 |
| calarm-gemma3-1b-ft vs gemma3-1b | 126 | 71% | 0.24 |
| calarm-gemma3-1b-ft vs gemma3-270m | 0 | – | – |
| calarm-gemma3-1b-ft vs gemma3-4b | 126 | 85% | 0.57 |
| calarm-gemma3-1b-ft vs laya-ab | 126 | 42% | 0.07 |
| calarm-gemma3-1b-ft vs laya-choice | 126 | 67% | 0.15 |
| calarm-gemma3-1b-ft vs laya | 126 | 29% | 0.01 |
| calarm-gemma3-1b-ft vs qwen3-0.6b | 126 | 71% | 0.00 |
| gemma-3-1b-it vs gemma3-1b | 126 | 75% | 0.41 |
| gemma-3-1b-it vs gemma3-270m | 0 | – | – |
| gemma-3-1b-it vs gemma3-4b | 126 | 70% | 0.25 |
| gemma-3-1b-it vs laya-ab | 126 | 46% | 0.07 |
| gemma-3-1b-it vs laya-choice | 126 | 56% | -0.05 |
| gemma-3-1b-it vs laya | 126 | 37% | 0.01 |
| gemma-3-1b-it vs qwen3-0.6b | 126 | 64% | 0.00 |
| gemma3-1b vs gemma3-270m | 0 | – | – |
| gemma3-1b vs gemma3-4b | 126 | 79% | 0.27 |
| gemma3-1b vs laya-ab | 126 | 36% | 0.04 |
| gemma3-1b vs laya-choice | 126 | 64% | -0.05 |
| gemma3-1b vs laya | 126 | 21% | 0.00 |
| gemma3-1b vs qwen3-0.6b | 126 | 79% | 0.00 |
| gemma3-270m vs gemma3-4b | 0 | – | – |
| gemma3-270m vs laya-ab | 0 | – | – |
| gemma3-270m vs laya-choice | 0 | – | – |
| gemma3-270m vs laya | 0 | – | – |
| gemma3-270m vs qwen3-0.6b | 0 | – | – |
| gemma3-4b vs laya-ab | 126 | 33% | 0.05 |
| gemma3-4b vs laya-choice | 126 | 71% | 0.08 |
| gemma3-4b vs laya | 126 | 16% | 0.00 |
| gemma3-4b vs qwen3-0.6b | 126 | 85% | 0.00 |
| laya-ab vs laya-choice | 126 | 40% | 0.08 |
| laya-ab vs laya | 126 | 79% | 0.06 |
| laya-ab vs qwen3-0.6b | 126 | 21% | 0.00 |
| laya-choice vs laya | 126 | 24% | 0.00 |
| laya-choice vs qwen3-0.6b | 126 | 77% | 0.00 |
| laya vs qwen3-0.6b | 126 | 1% | 0.00 |

## apple vs calarm-gemma3-1b-ft-int4: every disagreement (19)

| Event | Expected | apple | calarm-gemma3-1b-ft-int4 | apple reason | calarm-gemma3-1b-ft-int4 reason |
|---|---|---|---|---|---|
| e047 Submit expense report | either | skip | arm | Not a personal appointment | Important deadline, needs timely completion |
| e048 Rent due | either | skip | arm | Not a personal appointment | Important deadline, needs timely action |
| e052 gym 💪 | either | skip | arm | Not a personal appointment | Regular event, needs timely reminder |
| e056 Heads down: Q3 planning doc | skip | skip | arm | focus or heads-down time | Important deadline, needs immediate attention |
| e058 Hold for offsite planning | skip | arm | skip | Organised, needs attention | Placeholder - doesn't need an alarm |
| e064 Lunch | skip | arm | skip | Personal event, repeats | Personal appointment, repeats regularly |
| e077 Pay credit card | either | skip | arm | Not a personal appointment | Important deadline, needs timely attention |
| e078 Commute | skip | skip | arm | repeats, no personal timing | Important travel departure, needs timely attent… |
| e079 Drive to office | skip | skip | arm | Not a personal appointment | Important appointment, needs timely action |
| e083 Team sync | skip | arm | skip | Repeats, work meeting | Team sync repeats, shown as free |
| e084 Webinar: Intro to Kubernetes | skip | skip | arm | Not a personal appointment | Important work event, large attendee list |
| e093 Book club | either | skip | arm | Not a personal appointment | Regular event, repeats, important personal comm… |
| e107 asdf | either | skip | arm | Not a personal appointment | Important personal appointment, needs timely at… |
| e114 Grocery delivery window | either | skip | arm | Not a personal appointment | Important appointment, needs timely delivery |
| e115 Daily standup | skip | arm | skip | Past events: alarm used | Personal reminder, repeats, no alarm |
| e118 Sprint retro | skip | arm | skip | Past events used alarm | Personal reminder, repeats, no alarm |
| e120 Commute | arm | skip | arm | No alarm needed, repeats | Important travel appointment, needs timely atte… |
| e121 Webinar: Swift concurrency deep dive | arm | skip | arm | Not a personal appointment | Large group, important work event |
| e125 Team sync | skip | arm | skip | Past events had no alarm | Personal reminder, no alarm |

## Missed arms

Events labelled arm that a model left silent (skip, error or no row).

- **apple** (4): e117 Focus block, e120 Commute, e121 Webinar: Swift concurrency deep dive, e123 Take out recycling
- **calarm-gemma3-1b-ft-int4** (2): e117 Focus block, e123 Take out recycling
- **calarm-gemma3-1b-ft** (2): e117 Focus block, e123 Take out recycling
- **gemma-3-1b-it** (20): e003 Skip-level with Dana, e004 Daily standup, e005 Standup (mobile team), e006 Sprint planning, e008 Weekly team sync, e012 Board prep, e013 Team sync, e015 Phone screen – backend candidate, e033 DMV appointment, e035 Flight UA 1234 SFO → JFK, e036 ✈️ LHR→SFO BA285, e040 Rental car return by 10, e043 Daycare closes early, e101 Rendez-vous: Kita Eingewöhnung, e102 Dentst appt 🦷, e104 🔥🔥 prod incident review 🔥🔥, e105 intervew - Jamie (PM), e108 cal w/ jordan re: contract!!, e110 Coffee chat (virtual), e121 Webinar: Swift concurrency deep dive
- **gemma3-1b** (11): e001 1:1 Priya / Alex, e004 Daily standup, e005 Standup (mobile team), e006 Sprint planning, e013 Team sync, e014 Interview: Senior iOS Engineer (panel), e015 Phone screen – backend candidate, e017 Debrief: iOS candidate, e021 Vendor check-in (Globex), e104 🔥🔥 prod incident review 🔥🔥, e121 Webinar: Swift concurrency deep dive
- **gemma3-270m** (71): e001 1:1 Priya / Alex, e002 Alex <> Jordan weekly 1:1, e003 Skip-level with Dana, e004 Daily standup, e005 Standup (mobile team), e006 Sprint planning, e007 Sprint retro, e008 Weekly team sync, e009 Design review: onboarding flow, e010 Architecture review, e011 Quarterly business review, e012 Board prep, e013 Team sync, e014 Interview: Senior iOS Engineer (panel), e015 Phone screen – backend candidate, e016 Final round interview @ Lumen Labs, e017 Debrief: iOS candidate, e018 Client call: Northwind renewal, e019 Kickoff with Contoso, e020 Sales demo – Fabrikam, e021 Vendor check-in (Globex), e022 Investor update call, e023 Dentist - cleaning, e024 Dr. Patel annual physical, e025 Vet: Biscuit vaccines, e026 Physical therapy, e027 Therapy session, e028 Eye exam, e029 Blood test (fasting), e030 Haircut w/ Marco, e031 Car service drop-off, e032 Parent-teacher conference, e033 DMV appointment, e034 Plumber visit 8-10am, e035 Flight UA 1234 SFO → JFK, e036 ✈️ LHR→SFO BA285, e037 Train to Boston (Amtrak 2151), e038 Airport shuttle pickup, e040 Rental car return by 10, e041 School pickup, e042 Pick up Mia from soccer, e043 Daycare closes early, e044 Mia's piano recital, e045 Tax filing deadline, e046 Grant proposal due 5pm, e050 Spin class (booked), e051 Pilates reformer – spot reserved, e054 Tennis with Sam, e065 Lunch with Chris, e094 Reunión con cliente – Acme, e095 Zahnarzttermin, e096 会議: 予算レビュー, e097 Rendez-vous chez le médecin, e100 Voo para Lisboa TP204, e101 Rendez-vous: Kita Eingewöhnung, e102 Dentst appt 🦷, e103 standpu, e104 🔥🔥 prod incident review 🔥🔥, e105 intervew - Jamie (PM), e108 cal w/ jordan re: contract!!, e109 Meet Kai @ Blue Bottle ☕, e110 Coffee chat (virtual), e112 Wedding – Ana & Leo, e116 Lunch with Dana, e117 Focus block, e119 Yoga with Kim, e120 Commute, e121 Webinar: Swift concurrency deep dive, e123 Take out recycling, e124 Interview: Staff Engineer, e126 Gym class
- **gemma3-4b** (0): none
- **laya-ab** (51): e001 1:1 Priya / Alex, e002 Alex <> Jordan weekly 1:1, e003 Skip-level with Dana, e004 Daily standup, e005 Standup (mobile team), e007 Sprint retro, e008 Weekly team sync, e009 Design review: onboarding flow, e010 Architecture review, e012 Board prep, e013 Team sync, e014 Interview: Senior iOS Engineer (panel), e015 Phone screen – backend candidate, e016 Final round interview @ Lumen Labs, e017 Debrief: iOS candidate, e021 Vendor check-in (Globex), e023 Dentist - cleaning, e025 Vet: Biscuit vaccines, e026 Physical therapy, e027 Therapy session, e028 Eye exam, e029 Blood test (fasting), e030 Haircut w/ Marco, e032 Parent-teacher conference, e034 Plumber visit 8-10am, e035 Flight UA 1234 SFO → JFK, e036 ✈️ LHR→SFO BA285, e037 Train to Boston (Amtrak 2151), e041 School pickup, e042 Pick up Mia from soccer, e043 Daycare closes early, e044 Mia's piano recital, e046 Grant proposal due 5pm, e051 Pilates reformer – spot reserved, e054 Tennis with Sam, e065 Lunch with Chris, e094 Reunión con cliente – Acme, e096 会議: 予算レビュー, e101 Rendez-vous: Kita Eingewöhnung, e102 Dentst appt 🦷, e103 standpu, e104 🔥🔥 prod incident review 🔥🔥, e105 intervew - Jamie (PM), e108 cal w/ jordan re: contract!!, e109 Meet Kai @ Blue Bottle ☕, e110 Coffee chat (virtual), e116 Lunch with Dana, e117 Focus block, e121 Webinar: Swift concurrency deep dive, e124 Interview: Staff Engineer, e126 Gym class
- **laya-choice** (8): e003 Skip-level with Dana, e004 Daily standup, e025 Vet: Biscuit vaccines, e042 Pick up Mia from soccer, e045 Tax filing deadline, e100 Voo para Lisboa TP204, e116 Lunch with Dana, e124 Interview: Staff Engineer
- **laya** (70): e001 1:1 Priya / Alex, e002 Alex <> Jordan weekly 1:1, e003 Skip-level with Dana, e004 Daily standup, e005 Standup (mobile team), e006 Sprint planning, e007 Sprint retro, e008 Weekly team sync, e009 Design review: onboarding flow, e010 Architecture review, e011 Quarterly business review, e012 Board prep, e013 Team sync, e014 Interview: Senior iOS Engineer (panel), e015 Phone screen – backend candidate, e016 Final round interview @ Lumen Labs, e017 Debrief: iOS candidate, e018 Client call: Northwind renewal, e019 Kickoff with Contoso, e020 Sales demo – Fabrikam, e021 Vendor check-in (Globex), e022 Investor update call, e023 Dentist - cleaning, e024 Dr. Patel annual physical, e025 Vet: Biscuit vaccines, e026 Physical therapy, e027 Therapy session, e028 Eye exam, e029 Blood test (fasting), e030 Haircut w/ Marco, e031 Car service drop-off, e032 Parent-teacher conference, e033 DMV appointment, e034 Plumber visit 8-10am, e035 Flight UA 1234 SFO → JFK, e036 ✈️ LHR→SFO BA285, e037 Train to Boston (Amtrak 2151), e038 Airport shuttle pickup, e040 Rental car return by 10, e041 School pickup, e042 Pick up Mia from soccer, e043 Daycare closes early, e044 Mia's piano recital, e045 Tax filing deadline, e046 Grant proposal due 5pm, e050 Spin class (booked), e051 Pilates reformer – spot reserved, e054 Tennis with Sam, e065 Lunch with Chris, e094 Reunión con cliente – Acme, e095 Zahnarzttermin, e096 会議: 予算レビュー, e097 Rendez-vous chez le médecin, e100 Voo para Lisboa TP204, e101 Rendez-vous: Kita Eingewöhnung, e102 Dentst appt 🦷, e103 standpu, e104 🔥🔥 prod incident review 🔥🔥, e105 intervew - Jamie (PM), e108 cal w/ jordan re: contract!!, e109 Meet Kai @ Blue Bottle ☕, e110 Coffee chat (virtual), e112 Wedding – Ana & Leo, e116 Lunch with Dana, e117 Focus block, e120 Commute, e121 Webinar: Swift concurrency deep dive, e123 Take out recycling, e124 Interview: Staff Engineer, e126 Gym class
- **qwen3-0.6b** (0): none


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
