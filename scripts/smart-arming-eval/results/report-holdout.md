# Smart arming: on-device model comparison (holdout split: even ids)

63 events: 37 arm, 19 skip, 7 either (not scored). 6 carry past choices.

## Per model

Accuracy, precision and recall are over answered, labelled events. App recall counts an error as a miss, because the app leaves such an event silent.

| Model | Events | Armed | Accuracy | Arm precision | Arm recall | App recall | Missed arms | Errors | Refusals | Median latency |
|---|---|---|---|---|---|---|---|---|---|---|
| apple | 63 | 46 | 88% | 86% | 97% | 97% | 1 | 0% | 0 | 695 ms |
| calarm-gemma3-1b-ft-int4 | 63 | 50 | 89% | 86% | 100% | 100% | 0 | 0% | 0 | 1630 ms |
| calarm-gemma3-1b-ft | 63 | 48 | 91% | 88% | 100% | 100% | 0 | 0% | 0 | 482 ms |
| calarm-gemma3-1b-rules-int4 | 63 | 52 | 84% | 80% | 100% | 100% | 0 | 0% | 0 | 1625 ms |
| calarm-gemma3-1b-rules-iter1000-int4 | 63 | 51 | 82% | 80% | 97% | 97% | 1 | 0% | 0 | 1624 ms |
| gemma-3-1b-it | 63 | 41 | 64% | 73% | 73% | 73% | 10 | 0% | 0 | 509 ms |
| gemma3-1b | 63 | 52 | 70% | 72% | 89% | 89% | 4 | 0% | 0 | 346 ms |
| gemma3-270m | 63 | 0 | – | – | – | 0% | 0 | 100% | 0 | 45 ms |
| gemma3-4b | 63 | 53 | 82% | 79% | 100% | 100% | 0 | 0% | 0 | 1421 ms |
| laya-ab | 63 | 14 | 50% | 85% | 30% | 30% | 26 | 0% | 0 | 115 ms |
| laya-choice | 63 | 47 | 70% | 73% | 86% | 86% | 5 | 0% | 0 | 115 ms |
| laya | 63 | 0 | 34% | – | 0% | 0% | 37 | 0% | 0 | 115 ms |
| qwen3-0.6b | 63 | 63 | 66% | 66% | 100% | 100% | 0 | 0% | 0 | 90 ms |

## Following past choices

Accuracy on the 6 events whose prompt lists the person's past choices.

| Model | Accuracy |
|---|---|
| apple | 50% |
| calarm-gemma3-1b-ft-int4 | 83% |
| calarm-gemma3-1b-ft | 83% |
| calarm-gemma3-1b-rules-int4 | 67% |
| calarm-gemma3-1b-rules-iter1000-int4 | 50% |
| gemma-3-1b-it | 67% |
| gemma3-1b | 67% |
| gemma3-270m | – |
| gemma3-4b | 67% |
| laya-ab | 33% |
| laya-choice | 67% |
| laya | 33% |
| qwen3-0.6b | 67% |

## Agreement

Over events both models answered.

| Pair | Both answered | Agreement | Cohen's kappa |
|---|---|---|---|
| apple vs calarm-gemma3-1b-ft-int4 | 63 | 84% | 0.56 |
| apple vs calarm-gemma3-1b-ft | 63 | 81% | 0.50 |
| apple vs calarm-gemma3-1b-rules-int4 | 63 | 87% | 0.64 |
| apple vs calarm-gemma3-1b-rules-iter1000-int4 | 63 | 89% | 0.69 |
| apple vs gemma-3-1b-it | 63 | 63% | 0.15 |
| apple vs gemma3-1b | 63 | 71% | 0.18 |
| apple vs gemma3-270m | 0 | – | – |
| apple vs gemma3-4b | 63 | 83% | 0.49 |
| apple vs laya-ab | 63 | 40% | 0.04 |
| apple vs laya-choice | 63 | 67% | 0.14 |
| apple vs laya | 63 | 27% | -0.00 |
| apple vs qwen3-0.6b | 63 | 73% | 0.00 |
| calarm-gemma3-1b-ft-int4 vs calarm-gemma3-1b-ft | 63 | 94% | 0.82 |
| calarm-gemma3-1b-ft-int4 vs calarm-gemma3-1b-rules-int4 | 63 | 94% | 0.79 |
| calarm-gemma3-1b-ft-int4 vs calarm-gemma3-1b-rules-iter1000-int4 | 63 | 89% | 0.65 |
| calarm-gemma3-1b-ft-int4 vs gemma-3-1b-it | 63 | 67% | 0.19 |
| calarm-gemma3-1b-ft-int4 vs gemma3-1b | 63 | 75% | 0.18 |
| calarm-gemma3-1b-ft-int4 vs gemma3-270m | 0 | – | – |
| calarm-gemma3-1b-ft-int4 vs gemma3-4b | 63 | 86% | 0.52 |
| calarm-gemma3-1b-ft-int4 vs laya-ab | 63 | 40% | 0.09 |
| calarm-gemma3-1b-ft-int4 vs laya-choice | 63 | 73% | 0.24 |
| calarm-gemma3-1b-ft-int4 vs laya | 63 | 21% | -0.00 |
| calarm-gemma3-1b-ft-int4 vs qwen3-0.6b | 63 | 79% | 0.00 |
| calarm-gemma3-1b-ft vs calarm-gemma3-1b-rules-int4 | 63 | 87% | 0.61 |
| calarm-gemma3-1b-ft vs calarm-gemma3-1b-rules-iter1000-int4 | 63 | 83% | 0.48 |
| calarm-gemma3-1b-ft vs gemma-3-1b-it | 63 | 70% | 0.28 |
| calarm-gemma3-1b-ft vs gemma3-1b | 63 | 75% | 0.23 |
| calarm-gemma3-1b-ft vs gemma3-270m | 0 | – | – |
| calarm-gemma3-1b-ft vs gemma3-4b | 63 | 89% | 0.65 |
| calarm-gemma3-1b-ft vs laya-ab | 63 | 43% | 0.11 |
| calarm-gemma3-1b-ft vs laya-choice | 63 | 70% | 0.19 |
| calarm-gemma3-1b-ft vs laya | 63 | 24% | -0.00 |
| calarm-gemma3-1b-ft vs qwen3-0.6b | 63 | 76% | 0.00 |
| calarm-gemma3-1b-rules-int4 vs calarm-gemma3-1b-rules-iter1000-int4 | 63 | 95% | 0.84 |
| calarm-gemma3-1b-rules-int4 vs gemma-3-1b-it | 63 | 70% | 0.25 |
| calarm-gemma3-1b-rules-int4 vs gemma3-1b | 63 | 78% | 0.23 |
| calarm-gemma3-1b-rules-int4 vs gemma3-270m | 0 | – | – |
| calarm-gemma3-1b-rules-int4 vs gemma3-4b | 63 | 86% | 0.49 |
| calarm-gemma3-1b-rules-int4 vs laya-ab | 63 | 33% | 0.02 |
| calarm-gemma3-1b-rules-int4 vs laya-choice | 63 | 70% | 0.11 |
| calarm-gemma3-1b-rules-int4 vs laya | 63 | 17% | -0.00 |
| calarm-gemma3-1b-rules-int4 vs qwen3-0.6b | 63 | 83% | 0.00 |
| calarm-gemma3-1b-rules-iter1000-int4 vs gemma-3-1b-it | 63 | 68% | 0.22 |
| calarm-gemma3-1b-rules-iter1000-int4 vs gemma3-1b | 63 | 76% | 0.20 |
| calarm-gemma3-1b-rules-iter1000-int4 vs gemma3-270m | 0 | – | – |
| calarm-gemma3-1b-rules-iter1000-int4 vs gemma3-4b | 63 | 84% | 0.45 |
| calarm-gemma3-1b-rules-iter1000-int4 vs laya-ab | 63 | 32% | -0.02 |
| calarm-gemma3-1b-rules-iter1000-int4 vs laya-choice | 63 | 65% | -0.00 |
| calarm-gemma3-1b-rules-iter1000-int4 vs laya | 63 | 19% | 0.00 |
| calarm-gemma3-1b-rules-iter1000-int4 vs qwen3-0.6b | 63 | 81% | 0.00 |
| gemma-3-1b-it vs gemma3-1b | 63 | 76% | 0.41 |
| gemma-3-1b-it vs gemma3-270m | 0 | – | – |
| gemma-3-1b-it vs gemma3-4b | 63 | 71% | 0.28 |
| gemma-3-1b-it vs laya-ab | 63 | 44% | 0.05 |
| gemma-3-1b-it vs laya-choice | 63 | 49% | -0.19 |
| gemma-3-1b-it vs laya | 63 | 35% | 0.00 |
| gemma-3-1b-it vs qwen3-0.6b | 63 | 65% | 0.00 |
| gemma3-1b vs gemma3-270m | 0 | – | – |
| gemma3-1b vs gemma3-4b | 63 | 79% | 0.26 |
| gemma3-1b vs laya-ab | 63 | 33% | 0.02 |
| gemma3-1b vs laya-choice | 63 | 63% | -0.07 |
| gemma3-1b vs laya | 63 | 17% | -0.00 |
| gemma3-1b vs qwen3-0.6b | 63 | 83% | 0.00 |
| gemma3-270m vs gemma3-4b | 0 | – | – |
| gemma3-270m vs laya-ab | 0 | – | – |
| gemma3-270m vs laya-choice | 0 | – | – |
| gemma3-270m vs laya | 0 | – | – |
| gemma3-270m vs qwen3-0.6b | 0 | – | – |
| gemma3-4b vs laya-ab | 63 | 35% | 0.06 |
| gemma3-4b vs laya-choice | 63 | 65% | -0.05 |
| gemma3-4b vs laya | 63 | 16% | 0.00 |
| gemma3-4b vs qwen3-0.6b | 63 | 84% | 0.00 |
| laya-ab vs laya-choice | 63 | 41% | 0.08 |
| laya-ab vs laya | 63 | 78% | 0.00 |
| laya-ab vs qwen3-0.6b | 63 | 22% | 0.00 |
| laya-choice vs laya | 63 | 25% | 0.00 |
| laya-choice vs qwen3-0.6b | 63 | 75% | 0.00 |
| laya vs qwen3-0.6b | 63 | 0% | 0.00 |

## apple vs calarm-gemma3-1b-rules-iter1000-int4: every disagreement (7)

| Event | Expected | apple | calarm-gemma3-1b-rules-iter1000-int4 | apple reason | calarm-gemma3-1b-rules-iter1000-int4 reason |
|---|---|---|---|---|---|
| e048 Rent due | either | skip | arm | Not a personal appointment | Important deadline, needs timely completion |
| e052 gym 💪 | either | skip | arm | Not a personal appointment | Regular activity, needs consistent reminder |
| e056 Heads down: Q3 planning doc | skip | skip | arm | focus or heads-down time | Important work meeting with many attendees |
| e058 Hold for offsite planning | skip | arm | skip | Organised, needs attention | Placeholder event, doesn't need an alarm |
| e060 Tentative: maybe team lunch | skip | skip | arm | Not a personal appointment | It’s a work event with people |
| e076 Water plants | skip | skip | arm | Personal reminders skipped | Important task, needs timely attention |
| e084 Webinar: Intro to Kubernetes | skip | skip | arm | Not a personal appointment | Important work event with many attendees |

## Missed arms

Events labelled arm that a model left silent (skip, error or no row).

- **apple** (1): e120 Commute
- **calarm-gemma3-1b-ft-int4** (0): none
- **calarm-gemma3-1b-ft** (0): none
- **calarm-gemma3-1b-rules-int4** (0): none
- **calarm-gemma3-1b-rules-iter1000-int4** (1): e120 Commute
- **gemma-3-1b-it** (10): e004 Daily standup, e006 Sprint planning, e008 Weekly team sync, e012 Board prep, e036 ✈️ LHR→SFO BA285, e040 Rental car return by 10, e102 Dentst appt 🦷, e104 🔥🔥 prod incident review 🔥🔥, e108 cal w/ jordan re: contract!!, e110 Coffee chat (virtual)
- **gemma3-1b** (4): e004 Daily standup, e006 Sprint planning, e014 Interview: Senior iOS Engineer (panel), e104 🔥🔥 prod incident review 🔥🔥
- **gemma3-270m** (37): e002 Alex <> Jordan weekly 1:1, e004 Daily standup, e006 Sprint planning, e008 Weekly team sync, e010 Architecture review, e012 Board prep, e014 Interview: Senior iOS Engineer (panel), e016 Final round interview @ Lumen Labs, e018 Client call: Northwind renewal, e020 Sales demo – Fabrikam, e022 Investor update call, e024 Dr. Patel annual physical, e026 Physical therapy, e028 Eye exam, e030 Haircut w/ Marco, e032 Parent-teacher conference, e034 Plumber visit 8-10am, e036 ✈️ LHR→SFO BA285, e038 Airport shuttle pickup, e040 Rental car return by 10, e042 Pick up Mia from soccer, e044 Mia's piano recital, e046 Grant proposal due 5pm, e050 Spin class (booked), e054 Tennis with Sam, e094 Reunión con cliente – Acme, e096 会議: 予算レビュー, e100 Voo para Lisboa TP204, e102 Dentst appt 🦷, e104 🔥🔥 prod incident review 🔥🔥, e108 cal w/ jordan re: contract!!, e110 Coffee chat (virtual), e112 Wedding – Ana & Leo, e116 Lunch with Dana, e120 Commute, e124 Interview: Staff Engineer, e126 Gym class
- **gemma3-4b** (0): none
- **laya-ab** (26): e002 Alex <> Jordan weekly 1:1, e004 Daily standup, e008 Weekly team sync, e010 Architecture review, e012 Board prep, e014 Interview: Senior iOS Engineer (panel), e016 Final round interview @ Lumen Labs, e026 Physical therapy, e028 Eye exam, e030 Haircut w/ Marco, e032 Parent-teacher conference, e034 Plumber visit 8-10am, e036 ✈️ LHR→SFO BA285, e042 Pick up Mia from soccer, e044 Mia's piano recital, e046 Grant proposal due 5pm, e054 Tennis with Sam, e094 Reunión con cliente – Acme, e096 会議: 予算レビュー, e102 Dentst appt 🦷, e104 🔥🔥 prod incident review 🔥🔥, e108 cal w/ jordan re: contract!!, e110 Coffee chat (virtual), e116 Lunch with Dana, e124 Interview: Staff Engineer, e126 Gym class
- **laya-choice** (5): e004 Daily standup, e042 Pick up Mia from soccer, e100 Voo para Lisboa TP204, e116 Lunch with Dana, e124 Interview: Staff Engineer
- **laya** (37): e002 Alex <> Jordan weekly 1:1, e004 Daily standup, e006 Sprint planning, e008 Weekly team sync, e010 Architecture review, e012 Board prep, e014 Interview: Senior iOS Engineer (panel), e016 Final round interview @ Lumen Labs, e018 Client call: Northwind renewal, e020 Sales demo – Fabrikam, e022 Investor update call, e024 Dr. Patel annual physical, e026 Physical therapy, e028 Eye exam, e030 Haircut w/ Marco, e032 Parent-teacher conference, e034 Plumber visit 8-10am, e036 ✈️ LHR→SFO BA285, e038 Airport shuttle pickup, e040 Rental car return by 10, e042 Pick up Mia from soccer, e044 Mia's piano recital, e046 Grant proposal due 5pm, e050 Spin class (booked), e054 Tennis with Sam, e094 Reunión con cliente – Acme, e096 会議: 予算レビュー, e100 Voo para Lisboa TP204, e102 Dentst appt 🦷, e104 🔥🔥 prod incident review 🔥🔥, e108 cal w/ jordan re: contract!!, e110 Coffee chat (virtual), e112 Wedding – Ana & Leo, e116 Lunch with Dana, e120 Commute, e124 Interview: Staff Engineer, e126 Gym class
- **qwen3-0.6b** (0): none
