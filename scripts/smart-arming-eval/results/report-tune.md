# Smart arming: on-device model comparison (tune split: odd ids)

63 events: 34 arm, 21 skip, 8 either (not scored). 6 carry past choices.

## Per model

Accuracy, precision and recall are over answered, labelled events. App recall counts an error as a miss, because the app leaves such an event silent.

| Model | Events | Armed | Accuracy | Arm precision | Arm recall | App recall | Missed arms | Errors | Refusals | Median latency |
|---|---|---|---|---|---|---|---|---|---|---|
| apple | 63 | 42 | 80% | 79% | 91% | 91% | 3 | 0% | 0 | 689 ms |
| calarm-gemma3-1b-ft-int4 | 63 | 45 | 85% | 84% | 94% | 94% | 2 | 0% | 0 | 1624 ms |
| calarm-gemma3-1b-ft | 63 | 42 | 89% | 89% | 94% | 94% | 2 | 0% | 0 | 482 ms |
| gemma-3-1b-it | 63 | 40 | 62% | 69% | 71% | 71% | 10 | 0% | 0 | 484 ms |
| gemma3-1b | 63 | 48 | 62% | 66% | 79% | 79% | 7 | 0% | 0 | 344 ms |
| gemma3-270m | 63 | 0 | – | – | – | 0% | 0 | 100% | 0 | 45 ms |
| gemma3-4b | 63 | 54 | 76% | 72% | 100% | 100% | 0 | 0% | 0 | 1429 ms |
| laya-ab | 63 | 13 | 49% | 75% | 26% | 26% | 25 | 0% | 0 | 114 ms |
| laya-choice | 63 | 50 | 71% | 70% | 91% | 91% | 3 | 0% | 0 | 114 ms |
| laya | 63 | 1 | 40% | 100% | 3% | 3% | 33 | 0% | 0 | 114 ms |
| qwen3-0.6b | 63 | 63 | 62% | 62% | 100% | 100% | 0 | 0% | 0 | 97 ms |

## Following past choices

Accuracy on the 6 events whose prompt lists the person's past choices.

| Model | Accuracy |
|---|---|
| apple | 17% |
| calarm-gemma3-1b-ft-int4 | 67% |
| calarm-gemma3-1b-ft | 67% |
| gemma-3-1b-it | 67% |
| gemma3-1b | 50% |
| gemma3-270m | – |
| gemma3-4b | 67% |
| laya-ab | 67% |
| laya-choice | 100% |
| laya | 50% |
| qwen3-0.6b | 67% |

## Agreement

Over events both models answered.

| Pair | Both answered | Agreement | Cohen's kappa |
|---|---|---|---|
| apple vs calarm-gemma3-1b-ft-int4 | 63 | 86% | 0.67 |
| apple vs calarm-gemma3-1b-ft | 63 | 84% | 0.64 |
| apple vs gemma-3-1b-it | 63 | 52% | -0.05 |
| apple vs gemma3-1b | 63 | 68% | 0.23 |
| apple vs gemma3-270m | 0 | – | – |
| apple vs gemma3-4b | 63 | 78% | 0.42 |
| apple vs laya-ab | 63 | 38% | -0.04 |
| apple vs laya-choice | 63 | 62% | 0.05 |
| apple vs laya | 63 | 35% | 0.02 |
| apple vs qwen3-0.6b | 63 | 67% | 0.00 |
| calarm-gemma3-1b-ft-int4 vs calarm-gemma3-1b-ft | 63 | 95% | 0.89 |
| calarm-gemma3-1b-ft-int4 vs gemma-3-1b-it | 63 | 57% | 0.03 |
| calarm-gemma3-1b-ft-int4 vs gemma3-1b | 63 | 70% | 0.22 |
| calarm-gemma3-1b-ft-int4 vs gemma3-270m | 0 | – | – |
| calarm-gemma3-1b-ft-int4 vs gemma3-4b | 63 | 79% | 0.41 |
| calarm-gemma3-1b-ft-int4 vs laya-ab | 63 | 37% | -0.01 |
| calarm-gemma3-1b-ft-int4 vs laya-choice | 63 | 67% | 0.11 |
| calarm-gemma3-1b-ft-int4 vs laya | 63 | 30% | 0.01 |
| calarm-gemma3-1b-ft-int4 vs qwen3-0.6b | 63 | 71% | 0.00 |
| calarm-gemma3-1b-ft vs gemma-3-1b-it | 63 | 59% | 0.09 |
| calarm-gemma3-1b-ft vs gemma3-1b | 63 | 68% | 0.23 |
| calarm-gemma3-1b-ft vs gemma3-270m | 0 | – | – |
| calarm-gemma3-1b-ft vs gemma3-4b | 63 | 81% | 0.50 |
| calarm-gemma3-1b-ft vs laya-ab | 63 | 41% | 0.02 |
| calarm-gemma3-1b-ft vs laya-choice | 63 | 65% | 0.13 |
| calarm-gemma3-1b-ft vs laya | 63 | 35% | 0.02 |
| calarm-gemma3-1b-ft vs qwen3-0.6b | 63 | 67% | 0.00 |
| gemma-3-1b-it vs gemma3-1b | 63 | 75% | 0.41 |
| gemma-3-1b-it vs gemma3-270m | 0 | – | – |
| gemma-3-1b-it vs gemma3-4b | 63 | 68% | 0.21 |
| gemma-3-1b-it vs laya-ab | 63 | 48% | 0.10 |
| gemma-3-1b-it vs laya-choice | 63 | 62% | 0.09 |
| gemma-3-1b-it vs laya | 63 | 38% | 0.02 |
| gemma-3-1b-it vs qwen3-0.6b | 63 | 63% | 0.00 |
| gemma3-1b vs gemma3-270m | 0 | – | – |
| gemma3-1b vs gemma3-4b | 63 | 78% | 0.29 |
| gemma3-1b vs laya-ab | 63 | 38% | 0.05 |
| gemma3-1b vs laya-choice | 63 | 65% | -0.01 |
| gemma3-1b vs laya | 63 | 25% | 0.01 |
| gemma3-1b vs qwen3-0.6b | 63 | 76% | 0.00 |
| gemma3-270m vs gemma3-4b | 0 | – | – |
| gemma3-270m vs laya-ab | 0 | – | – |
| gemma3-270m vs laya-choice | 0 | – | – |
| gemma3-270m vs laya | 0 | – | – |
| gemma3-270m vs qwen3-0.6b | 0 | – | – |
| gemma3-4b vs laya-ab | 63 | 32% | 0.04 |
| gemma3-4b vs laya-choice | 63 | 78% | 0.23 |
| gemma3-4b vs laya | 63 | 16% | 0.01 |
| gemma3-4b vs qwen3-0.6b | 63 | 86% | 0.00 |
| laya-ab vs laya-choice | 63 | 38% | 0.08 |
| laya-ab vs laya | 63 | 81% | 0.12 |
| laya-ab vs qwen3-0.6b | 63 | 21% | 0.00 |
| laya-choice vs laya | 63 | 22% | 0.01 |
| laya-choice vs qwen3-0.6b | 63 | 79% | 0.00 |
| laya vs qwen3-0.6b | 63 | 2% | 0.00 |

## apple vs calarm-gemma3-1b-ft-int4: every disagreement (9)

| Event | Expected | apple | calarm-gemma3-1b-ft-int4 | apple reason | calarm-gemma3-1b-ft-int4 reason |
|---|---|---|---|---|---|
| e047 Submit expense report | either | skip | arm | Not a personal appointment | Important deadline, needs timely completion |
| e077 Pay credit card | either | skip | arm | Not a personal appointment | Important deadline, needs timely attention |
| e079 Drive to office | skip | skip | arm | Not a personal appointment | Important appointment, needs timely action |
| e083 Team sync | skip | arm | skip | Repeats, work meeting | Team sync repeats, shown as free |
| e093 Book club | either | skip | arm | Not a personal appointment | Regular event, repeats, important personal comm… |
| e107 asdf | either | skip | arm | Not a personal appointment | Important personal appointment, needs timely at… |
| e115 Daily standup | skip | arm | skip | Past events: alarm used | Personal reminder, repeats, no alarm |
| e121 Webinar: Swift concurrency deep dive | arm | skip | arm | Not a personal appointment | Large group, important work event |
| e125 Team sync | skip | arm | skip | Past events had no alarm | Personal reminder, no alarm |

## Missed arms

Events labelled arm that a model left silent (skip, error or no row).

- **apple** (3): e117 Focus block, e121 Webinar: Swift concurrency deep dive, e123 Take out recycling
- **calarm-gemma3-1b-ft-int4** (2): e117 Focus block, e123 Take out recycling
- **calarm-gemma3-1b-ft** (2): e117 Focus block, e123 Take out recycling
- **gemma-3-1b-it** (10): e003 Skip-level with Dana, e005 Standup (mobile team), e013 Team sync, e015 Phone screen – backend candidate, e033 DMV appointment, e035 Flight UA 1234 SFO → JFK, e043 Daycare closes early, e101 Rendez-vous: Kita Eingewöhnung, e105 intervew - Jamie (PM), e121 Webinar: Swift concurrency deep dive
- **gemma3-1b** (7): e001 1:1 Priya / Alex, e005 Standup (mobile team), e013 Team sync, e015 Phone screen – backend candidate, e017 Debrief: iOS candidate, e021 Vendor check-in (Globex), e121 Webinar: Swift concurrency deep dive
- **gemma3-270m** (34): e001 1:1 Priya / Alex, e003 Skip-level with Dana, e005 Standup (mobile team), e007 Sprint retro, e009 Design review: onboarding flow, e011 Quarterly business review, e013 Team sync, e015 Phone screen – backend candidate, e017 Debrief: iOS candidate, e019 Kickoff with Contoso, e021 Vendor check-in (Globex), e023 Dentist - cleaning, e025 Vet: Biscuit vaccines, e027 Therapy session, e029 Blood test (fasting), e031 Car service drop-off, e033 DMV appointment, e035 Flight UA 1234 SFO → JFK, e037 Train to Boston (Amtrak 2151), e041 School pickup, e043 Daycare closes early, e045 Tax filing deadline, e051 Pilates reformer – spot reserved, e065 Lunch with Chris, e095 Zahnarzttermin, e097 Rendez-vous chez le médecin, e101 Rendez-vous: Kita Eingewöhnung, e103 standpu, e105 intervew - Jamie (PM), e109 Meet Kai @ Blue Bottle ☕, e117 Focus block, e119 Yoga with Kim, e121 Webinar: Swift concurrency deep dive, e123 Take out recycling
- **gemma3-4b** (0): none
- **laya-ab** (25): e001 1:1 Priya / Alex, e003 Skip-level with Dana, e005 Standup (mobile team), e007 Sprint retro, e009 Design review: onboarding flow, e013 Team sync, e015 Phone screen – backend candidate, e017 Debrief: iOS candidate, e021 Vendor check-in (Globex), e023 Dentist - cleaning, e025 Vet: Biscuit vaccines, e027 Therapy session, e029 Blood test (fasting), e035 Flight UA 1234 SFO → JFK, e037 Train to Boston (Amtrak 2151), e041 School pickup, e043 Daycare closes early, e051 Pilates reformer – spot reserved, e065 Lunch with Chris, e101 Rendez-vous: Kita Eingewöhnung, e103 standpu, e105 intervew - Jamie (PM), e109 Meet Kai @ Blue Bottle ☕, e117 Focus block, e121 Webinar: Swift concurrency deep dive
- **laya-choice** (3): e003 Skip-level with Dana, e025 Vet: Biscuit vaccines, e045 Tax filing deadline
- **laya** (33): e001 1:1 Priya / Alex, e003 Skip-level with Dana, e005 Standup (mobile team), e007 Sprint retro, e009 Design review: onboarding flow, e011 Quarterly business review, e013 Team sync, e015 Phone screen – backend candidate, e017 Debrief: iOS candidate, e019 Kickoff with Contoso, e021 Vendor check-in (Globex), e023 Dentist - cleaning, e025 Vet: Biscuit vaccines, e027 Therapy session, e029 Blood test (fasting), e031 Car service drop-off, e033 DMV appointment, e035 Flight UA 1234 SFO → JFK, e037 Train to Boston (Amtrak 2151), e041 School pickup, e043 Daycare closes early, e045 Tax filing deadline, e051 Pilates reformer – spot reserved, e065 Lunch with Chris, e095 Zahnarzttermin, e097 Rendez-vous chez le médecin, e101 Rendez-vous: Kita Eingewöhnung, e103 standpu, e105 intervew - Jamie (PM), e109 Meet Kai @ Blue Bottle ☕, e117 Focus block, e121 Webinar: Swift concurrency deep dive, e123 Take out recycling
- **qwen3-0.6b** (0): none
