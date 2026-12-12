# Smart arming: on-device model comparison (holdout split: even ids)

63 events: 37 arm, 19 skip, 7 either (not scored). 6 carry past choices.

## Per model

Accuracy, precision and recall are over answered, labelled events. App recall counts an error as a miss, because the app leaves such an event silent.

| Model | Events | Armed | Accuracy | Arm precision | Arm recall | App recall | Missed arms | Errors | Refusals | Median latency |
|---|---|---|---|---|---|---|---|---|---|---|
| apple | 63 | 46 | 88% | 86% | 97% | 97% | 1 | 0% | 0 | 695 ms |
| gemma3-1b | 63 | 52 | 70% | 72% | 89% | 89% | 4 | 0% | 0 | 346 ms |
| gemma3-270m | 63 | 0 | – | – | – | 0% | 0 | 100% | 0 | 45 ms |
| laya-ab | 63 | 14 | 50% | 85% | 30% | 30% | 26 | 0% | 0 | 115 ms |
| laya-choice | 63 | 47 | 70% | 73% | 86% | 86% | 5 | 0% | 0 | 115 ms |
| laya | 63 | 0 | 34% | – | 0% | 0% | 37 | 0% | 0 | 115 ms |
| qwen3-0.6b | 63 | 63 | 66% | 66% | 100% | 100% | 0 | 0% | 0 | 90 ms |

## Following past choices

Accuracy on the 6 events whose prompt lists the person's past choices.

| Model | Accuracy |
|---|---|
| apple | 50% |
| gemma3-1b | 67% |
| gemma3-270m | – |
| laya-ab | 33% |
| laya-choice | 67% |
| laya | 33% |
| qwen3-0.6b | 67% |

## Agreement

Over events both models answered.

| Pair | Both answered | Agreement | Cohen's kappa |
|---|---|---|---|
| apple vs gemma3-1b | 63 | 71% | 0.18 |
| apple vs gemma3-270m | 0 | – | – |
| apple vs laya-ab | 63 | 40% | 0.04 |
| apple vs laya-choice | 63 | 67% | 0.14 |
| apple vs laya | 63 | 27% | -0.00 |
| apple vs qwen3-0.6b | 63 | 73% | 0.00 |
| gemma3-1b vs gemma3-270m | 0 | – | – |
| gemma3-1b vs laya-ab | 63 | 33% | 0.02 |
| gemma3-1b vs laya-choice | 63 | 63% | -0.07 |
| gemma3-1b vs laya | 63 | 17% | -0.00 |
| gemma3-1b vs qwen3-0.6b | 63 | 83% | 0.00 |
| gemma3-270m vs laya-ab | 0 | – | – |
| gemma3-270m vs laya-choice | 0 | – | – |
| gemma3-270m vs laya | 0 | – | – |
| gemma3-270m vs qwen3-0.6b | 0 | – | – |
| laya-ab vs laya-choice | 63 | 41% | 0.08 |
| laya-ab vs laya | 63 | 78% | 0.00 |
| laya-ab vs qwen3-0.6b | 63 | 22% | 0.00 |
| laya-choice vs laya | 63 | 25% | 0.00 |
| laya-choice vs qwen3-0.6b | 63 | 75% | 0.00 |
| laya vs qwen3-0.6b | 63 | 0% | 0.00 |

## apple vs gemma3-1b: every disagreement (18)

| Event | Expected | apple | gemma3-1b | apple reason | gemma3-1b reason |
|---|---|---|---|---|---|
| e004 Daily standup | arm | arm | skip | Repeats, work meeting | Recurring event, no alarm needed |
| e006 Sprint planning | arm | arm | skip | Repeats, work meeting | Repeat event |
| e014 Interview: Senior iOS Engineer (panel) | arm | arm | skip | Live meeting with others | Potential for similar event |
| e048 Rent due | either | skip | arm | Not a personal appointment | Potential for missed deadline |
| e052 gym 💪 | either | skip | arm | Not a personal appointment | Possible missed workout |
| e056 Heads down: Q3 planning doc | skip | skip | arm | focus or heads-down time | Important Q3 planning doc, deadline |
| e060 Tentative: maybe team lunch | skip | skip | arm | Not a personal appointment | Uncertainty, potential missed meeting |
| e066 OOO | skip | skip | arm | all-day or very long block | Possible, it’s a work event |
| e070 Thanksgiving Day | skip | skip | arm | all-day holiday event | Likely missed due to tradition |
| e072 Mom's birthday | skip | skip | arm | Personal reminders are skipped | Likely, it’s a personal event |
| e076 Water plants | skip | skip | arm | Personal reminders skipped | Possible It’s a repeat event |
| e078 Commute | skip | skip | arm | repeats, no personal timing | It’s a work commute, likely important |
| e080 Busy | skip | arm | skip | Personal appointment detected | Unclear purpose |
| e086 All-hands | either | arm | skip | Repeats, large group meeting | Repeats, it’s a work event |
| e098 Mittagspause | skip | skip | arm | Not a personal appointment | It’s a recurring event |
| e104 🔥🔥 prod incident review 🔥🔥 | arm | arm | skip | Live meeting with multiple people | Potential for missed critical details |
| e114 Grocery delivery window | either | skip | arm | Not a personal appointment | Potential for missed due to routine |
| e120 Commute | arm | skip | arm | No alarm needed, repeats | Reason: Repeat event |

## Missed arms

Events labelled arm that a model left silent (skip, error or no row).

- **apple** (1): e120 Commute
- **gemma3-1b** (4): e004 Daily standup, e006 Sprint planning, e014 Interview: Senior iOS Engineer (panel), e104 🔥🔥 prod incident review 🔥🔥
- **gemma3-270m** (37): e002 Alex <> Jordan weekly 1:1, e004 Daily standup, e006 Sprint planning, e008 Weekly team sync, e010 Architecture review, e012 Board prep, e014 Interview: Senior iOS Engineer (panel), e016 Final round interview @ Lumen Labs, e018 Client call: Northwind renewal, e020 Sales demo – Fabrikam, e022 Investor update call, e024 Dr. Patel annual physical, e026 Physical therapy, e028 Eye exam, e030 Haircut w/ Marco, e032 Parent-teacher conference, e034 Plumber visit 8-10am, e036 ✈️ LHR→SFO BA285, e038 Airport shuttle pickup, e040 Rental car return by 10, e042 Pick up Mia from soccer, e044 Mia's piano recital, e046 Grant proposal due 5pm, e050 Spin class (booked), e054 Tennis with Sam, e094 Reunión con cliente – Acme, e096 会議: 予算レビュー, e100 Voo para Lisboa TP204, e102 Dentst appt 🦷, e104 🔥🔥 prod incident review 🔥🔥, e108 cal w/ jordan re: contract!!, e110 Coffee chat (virtual), e112 Wedding – Ana & Leo, e116 Lunch with Dana, e120 Commute, e124 Interview: Staff Engineer, e126 Gym class
- **laya-ab** (26): e002 Alex <> Jordan weekly 1:1, e004 Daily standup, e008 Weekly team sync, e010 Architecture review, e012 Board prep, e014 Interview: Senior iOS Engineer (panel), e016 Final round interview @ Lumen Labs, e026 Physical therapy, e028 Eye exam, e030 Haircut w/ Marco, e032 Parent-teacher conference, e034 Plumber visit 8-10am, e036 ✈️ LHR→SFO BA285, e042 Pick up Mia from soccer, e044 Mia's piano recital, e046 Grant proposal due 5pm, e054 Tennis with Sam, e094 Reunión con cliente – Acme, e096 会議: 予算レビュー, e102 Dentst appt 🦷, e104 🔥🔥 prod incident review 🔥🔥, e108 cal w/ jordan re: contract!!, e110 Coffee chat (virtual), e116 Lunch with Dana, e124 Interview: Staff Engineer, e126 Gym class
- **laya-choice** (5): e004 Daily standup, e042 Pick up Mia from soccer, e100 Voo para Lisboa TP204, e116 Lunch with Dana, e124 Interview: Staff Engineer
- **laya** (37): e002 Alex <> Jordan weekly 1:1, e004 Daily standup, e006 Sprint planning, e008 Weekly team sync, e010 Architecture review, e012 Board prep, e014 Interview: Senior iOS Engineer (panel), e016 Final round interview @ Lumen Labs, e018 Client call: Northwind renewal, e020 Sales demo – Fabrikam, e022 Investor update call, e024 Dr. Patel annual physical, e026 Physical therapy, e028 Eye exam, e030 Haircut w/ Marco, e032 Parent-teacher conference, e034 Plumber visit 8-10am, e036 ✈️ LHR→SFO BA285, e038 Airport shuttle pickup, e040 Rental car return by 10, e042 Pick up Mia from soccer, e044 Mia's piano recital, e046 Grant proposal due 5pm, e050 Spin class (booked), e054 Tennis with Sam, e094 Reunión con cliente – Acme, e096 会議: 予算レビュー, e100 Voo para Lisboa TP204, e102 Dentst appt 🦷, e104 🔥🔥 prod incident review 🔥🔥, e108 cal w/ jordan re: contract!!, e110 Coffee chat (virtual), e112 Wedding – Ana & Leo, e116 Lunch with Dana, e120 Commute, e124 Interview: Staff Engineer, e126 Gym class
- **qwen3-0.6b** (0): none
