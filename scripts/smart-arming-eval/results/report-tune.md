# Smart arming: on-device model comparison (tune split: odd ids)

63 events: 34 arm, 21 skip, 8 either (not scored). 6 carry past choices.

## Per model

Accuracy, precision and recall are over answered, labelled events. App recall counts an error as a miss, because the app leaves such an event silent.

| Model | Events | Armed | Accuracy | Arm precision | Arm recall | App recall | Missed arms | Errors | Refusals | Median latency |
|---|---|---|---|---|---|---|---|---|---|---|
| apple | 63 | 42 | 80% | 79% | 91% | 91% | 3 | 0% | 0 | 689 ms |
| gemma3-1b | 63 | 48 | 62% | 66% | 79% | 79% | 7 | 0% | 0 | 344 ms |
| gemma3-270m | 63 | 0 | – | – | – | 0% | 0 | 100% | 0 | 45 ms |
| laya-ab | 63 | 13 | 49% | 75% | 26% | 26% | 25 | 0% | 0 | 114 ms |
| laya-choice | 63 | 50 | 71% | 70% | 91% | 91% | 3 | 0% | 0 | 114 ms |
| laya | 63 | 1 | 40% | 100% | 3% | 3% | 33 | 0% | 0 | 114 ms |
| qwen3-0.6b | 63 | 63 | 62% | 62% | 100% | 100% | 0 | 0% | 0 | 97 ms |

## Following past choices

Accuracy on the 6 events whose prompt lists the person's past choices.

| Model | Accuracy |
|---|---|
| apple | 17% |
| gemma3-1b | 50% |
| gemma3-270m | – |
| laya-ab | 67% |
| laya-choice | 100% |
| laya | 50% |
| qwen3-0.6b | 67% |

## Agreement

Over events both models answered.

| Pair | Both answered | Agreement | Cohen's kappa |
|---|---|---|---|
| apple vs gemma3-1b | 63 | 68% | 0.23 |
| apple vs gemma3-270m | 0 | – | – |
| apple vs laya-ab | 63 | 38% | -0.04 |
| apple vs laya-choice | 63 | 62% | 0.05 |
| apple vs laya | 63 | 35% | 0.02 |
| apple vs qwen3-0.6b | 63 | 67% | 0.00 |
| gemma3-1b vs gemma3-270m | 0 | – | – |
| gemma3-1b vs laya-ab | 63 | 38% | 0.05 |
| gemma3-1b vs laya-choice | 63 | 65% | -0.01 |
| gemma3-1b vs laya | 63 | 25% | 0.01 |
| gemma3-1b vs qwen3-0.6b | 63 | 76% | 0.00 |
| gemma3-270m vs laya-ab | 0 | – | – |
| gemma3-270m vs laya-choice | 0 | – | – |
| gemma3-270m vs laya | 0 | – | – |
| gemma3-270m vs qwen3-0.6b | 0 | – | – |
| laya-ab vs laya-choice | 63 | 38% | 0.08 |
| laya-ab vs laya | 63 | 81% | 0.12 |
| laya-ab vs qwen3-0.6b | 63 | 21% | 0.00 |
| laya-choice vs laya | 63 | 22% | 0.01 |
| laya-choice vs qwen3-0.6b | 63 | 79% | 0.00 |
| laya vs qwen3-0.6b | 63 | 2% | 0.00 |

## apple vs gemma3-1b: every disagreement (20)

| Event | Expected | apple | gemma3-1b | apple reason | gemma3-1b reason |
|---|---|---|---|---|---|
| e001 1:1 Priya / Alex | arm | arm | skip | Repeats, personal meeting | Repeat event |
| e005 Standup (mobile team) | arm | arm | skip | Repeats, work meeting | Repeat event |
| e013 Team sync | arm | arm | skip | Repeats with others | Repeats, it’s a work event |
| e015 Phone screen – backend candidate | arm | arm | skip | Live meeting with people | Potential for similar event |
| e017 Debrief: iOS candidate | arm | arm | skip | Live meeting with people | Potential for similar events |
| e021 Vendor check-in (Globex) | arm | arm | skip | Repeats, work meeting | Repeats, potential for missed event |
| e047 Submit expense report | either | skip | arm | Not a personal appointment | Potential for missed deadline |
| e049 Open enrollment closes | either | skip | arm | Not a personal appointment | Likely important, missed events |
| e057 Deep work – no meetings | skip | skip | arm | free time, no meetings | Potential for distraction |
| e059 HOLD - tentative dinner w/ Jo | skip | skip | arm | Not a personal appointment | Possible, depends on schedule |
| e061 [Placeholder] customer visit TBD | skip | skip | arm | Not a personal appointment | Customer visit TBD, potential missed opportunity |
| e071 Working from home | skip | skip | arm | repeats, free time | Potential for distraction |
| e075 Take out recycling | skip | skip | arm | Too short for an alarm | It’s a repeat event |
| e077 Pay credit card | either | skip | arm | Not a personal appointment | Possible missed due to routine |
| e079 Drive to office | skip | skip | arm | Not a personal appointment | Possible missed due to routine |
| e083 Team sync | skip | arm | skip | Repeats, work meeting | Repeats, potential for missed event |
| e093 Book club | either | skip | arm | Not a personal appointment | Maybe, repeats |
| e099 Recordatorio: pagar la luz | skip | skip | arm | Personal reminder, too short | Possible It’s a personal reminder |
| e117 Focus block | arm | skip | arm | repeats, no urgency | Reason: Repeat event |
| e123 Take out recycling | arm | skip | arm | No alarm needed, repeats | Reason: Repeat event |

## Missed arms

Events labelled arm that a model left silent (skip, error or no row).

- **apple** (3): e117 Focus block, e121 Webinar: Swift concurrency deep dive, e123 Take out recycling
- **gemma3-1b** (7): e001 1:1 Priya / Alex, e005 Standup (mobile team), e013 Team sync, e015 Phone screen – backend candidate, e017 Debrief: iOS candidate, e021 Vendor check-in (Globex), e121 Webinar: Swift concurrency deep dive
- **gemma3-270m** (34): e001 1:1 Priya / Alex, e003 Skip-level with Dana, e005 Standup (mobile team), e007 Sprint retro, e009 Design review: onboarding flow, e011 Quarterly business review, e013 Team sync, e015 Phone screen – backend candidate, e017 Debrief: iOS candidate, e019 Kickoff with Contoso, e021 Vendor check-in (Globex), e023 Dentist - cleaning, e025 Vet: Biscuit vaccines, e027 Therapy session, e029 Blood test (fasting), e031 Car service drop-off, e033 DMV appointment, e035 Flight UA 1234 SFO → JFK, e037 Train to Boston (Amtrak 2151), e041 School pickup, e043 Daycare closes early, e045 Tax filing deadline, e051 Pilates reformer – spot reserved, e065 Lunch with Chris, e095 Zahnarzttermin, e097 Rendez-vous chez le médecin, e101 Rendez-vous: Kita Eingewöhnung, e103 standpu, e105 intervew - Jamie (PM), e109 Meet Kai @ Blue Bottle ☕, e117 Focus block, e119 Yoga with Kim, e121 Webinar: Swift concurrency deep dive, e123 Take out recycling
- **laya-ab** (25): e001 1:1 Priya / Alex, e003 Skip-level with Dana, e005 Standup (mobile team), e007 Sprint retro, e009 Design review: onboarding flow, e013 Team sync, e015 Phone screen – backend candidate, e017 Debrief: iOS candidate, e021 Vendor check-in (Globex), e023 Dentist - cleaning, e025 Vet: Biscuit vaccines, e027 Therapy session, e029 Blood test (fasting), e035 Flight UA 1234 SFO → JFK, e037 Train to Boston (Amtrak 2151), e041 School pickup, e043 Daycare closes early, e051 Pilates reformer – spot reserved, e065 Lunch with Chris, e101 Rendez-vous: Kita Eingewöhnung, e103 standpu, e105 intervew - Jamie (PM), e109 Meet Kai @ Blue Bottle ☕, e117 Focus block, e121 Webinar: Swift concurrency deep dive
- **laya-choice** (3): e003 Skip-level with Dana, e025 Vet: Biscuit vaccines, e045 Tax filing deadline
- **laya** (33): e001 1:1 Priya / Alex, e003 Skip-level with Dana, e005 Standup (mobile team), e007 Sprint retro, e009 Design review: onboarding flow, e011 Quarterly business review, e013 Team sync, e015 Phone screen – backend candidate, e017 Debrief: iOS candidate, e019 Kickoff with Contoso, e021 Vendor check-in (Globex), e023 Dentist - cleaning, e025 Vet: Biscuit vaccines, e027 Therapy session, e029 Blood test (fasting), e031 Car service drop-off, e033 DMV appointment, e035 Flight UA 1234 SFO → JFK, e037 Train to Boston (Amtrak 2151), e041 School pickup, e043 Daycare closes early, e045 Tax filing deadline, e051 Pilates reformer – spot reserved, e065 Lunch with Chris, e095 Zahnarzttermin, e097 Rendez-vous chez le médecin, e101 Rendez-vous: Kita Eingewöhnung, e103 standpu, e105 intervew - Jamie (PM), e109 Meet Kai @ Blue Bottle ☕, e117 Focus block, e121 Webinar: Swift concurrency deep dive, e123 Take out recycling
- **qwen3-0.6b** (0): none
