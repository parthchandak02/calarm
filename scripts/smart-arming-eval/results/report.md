# Smart arming: on-device model comparison

126 events: 71 arm, 40 skip, 15 either (not scored). 12 carry past choices.

## Per model

Accuracy, precision and recall are over answered, labelled events. App recall counts an error as a miss, because the app leaves such an event silent.

| Model | Events | Armed | Accuracy | Arm precision | Arm recall | App recall | Missed arms | Errors | Refusals | Median latency |
|---|---|---|---|---|---|---|---|---|---|---|
| apple | 126 | 88 | 84% | 83% | 94% | 94% | 4 | 0% | 0 | 690 ms |
| gemma3-1b | 126 | 100 | 66% | 69% | 85% | 85% | 11 | 0% | 0 | 344 ms |
| gemma3-270m | 126 | 0 | – | – | – | 0% | 0 | 100% | 0 | 45 ms |
| laya-ab | 126 | 27 | 50% | 80% | 28% | 28% | 51 | 0% | 0 | 115 ms |
| laya-choice | 126 | 97 | 70% | 72% | 89% | 89% | 8 | 0% | 0 | 115 ms |
| laya | 126 | 1 | 37% | 100% | 1% | 1% | 70 | 0% | 0 | 115 ms |
| qwen3-0.6b | 126 | 126 | 64% | 64% | 100% | 100% | 0 | 0% | 0 | 91 ms |

## Following past choices

Accuracy on the 12 events whose prompt lists the person's past choices.

| Model | Accuracy |
|---|---|
| apple | 33% |
| gemma3-1b | 58% |
| gemma3-270m | – |
| laya-ab | 50% |
| laya-choice | 83% |
| laya | 42% |
| qwen3-0.6b | 67% |

## Agreement

Over events both models answered.

| Pair | Both answered | Agreement | Cohen's kappa |
|---|---|---|---|
| apple vs gemma3-1b | 126 | 70% | 0.21 |
| apple vs gemma3-270m | 0 | – | – |
| apple vs laya-ab | 126 | 39% | 0.00 |
| apple vs laya-choice | 126 | 64% | 0.09 |
| apple vs laya | 126 | 31% | 0.01 |
| apple vs qwen3-0.6b | 126 | 70% | 0.00 |
| gemma3-1b vs gemma3-270m | 0 | – | – |
| gemma3-1b vs laya-ab | 126 | 36% | 0.04 |
| gemma3-1b vs laya-choice | 126 | 64% | -0.05 |
| gemma3-1b vs laya | 126 | 21% | 0.00 |
| gemma3-1b vs qwen3-0.6b | 126 | 79% | 0.00 |
| gemma3-270m vs laya-ab | 0 | – | – |
| gemma3-270m vs laya-choice | 0 | – | – |
| gemma3-270m vs laya | 0 | – | – |
| gemma3-270m vs qwen3-0.6b | 0 | – | – |
| laya-ab vs laya-choice | 126 | 40% | 0.08 |
| laya-ab vs laya | 126 | 79% | 0.06 |
| laya-ab vs qwen3-0.6b | 126 | 21% | 0.00 |
| laya-choice vs laya | 126 | 24% | 0.00 |
| laya-choice vs qwen3-0.6b | 126 | 77% | 0.00 |
| laya vs qwen3-0.6b | 126 | 1% | 0.00 |

## apple vs gemma3-1b: every disagreement (38)

| Event | Expected | apple | gemma3-1b | apple reason | gemma3-1b reason |
|---|---|---|---|---|---|
| e001 1:1 Priya / Alex | arm | arm | skip | Repeats, personal meeting | Repeat event |
| e004 Daily standup | arm | arm | skip | Repeats, work meeting | Recurring event, no alarm needed |
| e005 Standup (mobile team) | arm | arm | skip | Repeats, work meeting | Repeat event |
| e006 Sprint planning | arm | arm | skip | Repeats, work meeting | Repeat event |
| e013 Team sync | arm | arm | skip | Repeats with others | Repeats, it’s a work event |
| e014 Interview: Senior iOS Engineer (panel) | arm | arm | skip | Live meeting with others | Potential for similar event |
| e015 Phone screen – backend candidate | arm | arm | skip | Live meeting with people | Potential for similar event |
| e017 Debrief: iOS candidate | arm | arm | skip | Live meeting with people | Potential for similar events |
| e021 Vendor check-in (Globex) | arm | arm | skip | Repeats, work meeting | Repeats, potential for missed event |
| e047 Submit expense report | either | skip | arm | Not a personal appointment | Potential for missed deadline |
| e048 Rent due | either | skip | arm | Not a personal appointment | Potential for missed deadline |
| e049 Open enrollment closes | either | skip | arm | Not a personal appointment | Likely important, missed events |
| e052 gym 💪 | either | skip | arm | Not a personal appointment | Possible missed workout |
| e056 Heads down: Q3 planning doc | skip | skip | arm | focus or heads-down time | Important Q3 planning doc, deadline |
| e057 Deep work – no meetings | skip | skip | arm | free time, no meetings | Potential for distraction |
| e059 HOLD - tentative dinner w/ Jo | skip | skip | arm | Not a personal appointment | Possible, depends on schedule |
| e060 Tentative: maybe team lunch | skip | skip | arm | Not a personal appointment | Uncertainty, potential missed meeting |
| e061 [Placeholder] customer visit TBD | skip | skip | arm | Not a personal appointment | Customer visit TBD, potential missed opportunity |
| e066 OOO | skip | skip | arm | all-day or very long block | Possible, it’s a work event |
| e070 Thanksgiving Day | skip | skip | arm | all-day holiday event | Likely missed due to tradition |
| e071 Working from home | skip | skip | arm | repeats, free time | Potential for distraction |
| e072 Mom's birthday | skip | skip | arm | Personal reminders are skipped | Likely, it’s a personal event |
| e075 Take out recycling | skip | skip | arm | Too short for an alarm | It’s a repeat event |
| e076 Water plants | skip | skip | arm | Personal reminders skipped | Possible It’s a repeat event |
| e077 Pay credit card | either | skip | arm | Not a personal appointment | Possible missed due to routine |
| e078 Commute | skip | skip | arm | repeats, no personal timing | It’s a work commute, likely important |
| e079 Drive to office | skip | skip | arm | Not a personal appointment | Possible missed due to routine |
| e080 Busy | skip | arm | skip | Personal appointment detected | Unclear purpose |
| e083 Team sync | skip | arm | skip | Repeats, work meeting | Repeats, potential for missed event |
| e086 All-hands | either | arm | skip | Repeats, large group meeting | Repeats, it’s a work event |
| e093 Book club | either | skip | arm | Not a personal appointment | Maybe, repeats |
| e098 Mittagspause | skip | skip | arm | Not a personal appointment | It’s a recurring event |
| e099 Recordatorio: pagar la luz | skip | skip | arm | Personal reminder, too short | Possible It’s a personal reminder |
| e104 🔥🔥 prod incident review 🔥🔥 | arm | arm | skip | Live meeting with multiple people | Potential for missed critical details |
| e114 Grocery delivery window | either | skip | arm | Not a personal appointment | Potential for missed due to routine |
| e117 Focus block | arm | skip | arm | repeats, no urgency | Reason: Repeat event |
| e120 Commute | arm | skip | arm | No alarm needed, repeats | Reason: Repeat event |
| e123 Take out recycling | arm | skip | arm | No alarm needed, repeats | Reason: Repeat event |

## Missed arms

Events labelled arm that a model left silent (skip, error or no row).

- **apple** (4): e117 Focus block, e120 Commute, e121 Webinar: Swift concurrency deep dive, e123 Take out recycling
- **gemma3-1b** (11): e001 1:1 Priya / Alex, e004 Daily standup, e005 Standup (mobile team), e006 Sprint planning, e013 Team sync, e014 Interview: Senior iOS Engineer (panel), e015 Phone screen – backend candidate, e017 Debrief: iOS candidate, e021 Vendor check-in (Globex), e104 🔥🔥 prod incident review 🔥🔥, e121 Webinar: Swift concurrency deep dive
- **gemma3-270m** (71): e001 1:1 Priya / Alex, e002 Alex <> Jordan weekly 1:1, e003 Skip-level with Dana, e004 Daily standup, e005 Standup (mobile team), e006 Sprint planning, e007 Sprint retro, e008 Weekly team sync, e009 Design review: onboarding flow, e010 Architecture review, e011 Quarterly business review, e012 Board prep, e013 Team sync, e014 Interview: Senior iOS Engineer (panel), e015 Phone screen – backend candidate, e016 Final round interview @ Lumen Labs, e017 Debrief: iOS candidate, e018 Client call: Northwind renewal, e019 Kickoff with Contoso, e020 Sales demo – Fabrikam, e021 Vendor check-in (Globex), e022 Investor update call, e023 Dentist - cleaning, e024 Dr. Patel annual physical, e025 Vet: Biscuit vaccines, e026 Physical therapy, e027 Therapy session, e028 Eye exam, e029 Blood test (fasting), e030 Haircut w/ Marco, e031 Car service drop-off, e032 Parent-teacher conference, e033 DMV appointment, e034 Plumber visit 8-10am, e035 Flight UA 1234 SFO → JFK, e036 ✈️ LHR→SFO BA285, e037 Train to Boston (Amtrak 2151), e038 Airport shuttle pickup, e040 Rental car return by 10, e041 School pickup, e042 Pick up Mia from soccer, e043 Daycare closes early, e044 Mia's piano recital, e045 Tax filing deadline, e046 Grant proposal due 5pm, e050 Spin class (booked), e051 Pilates reformer – spot reserved, e054 Tennis with Sam, e065 Lunch with Chris, e094 Reunión con cliente – Acme, e095 Zahnarzttermin, e096 会議: 予算レビュー, e097 Rendez-vous chez le médecin, e100 Voo para Lisboa TP204, e101 Rendez-vous: Kita Eingewöhnung, e102 Dentst appt 🦷, e103 standpu, e104 🔥🔥 prod incident review 🔥🔥, e105 intervew - Jamie (PM), e108 cal w/ jordan re: contract!!, e109 Meet Kai @ Blue Bottle ☕, e110 Coffee chat (virtual), e112 Wedding – Ana & Leo, e116 Lunch with Dana, e117 Focus block, e119 Yoga with Kim, e120 Commute, e121 Webinar: Swift concurrency deep dive, e123 Take out recycling, e124 Interview: Staff Engineer, e126 Gym class
- **laya-ab** (51): e001 1:1 Priya / Alex, e002 Alex <> Jordan weekly 1:1, e003 Skip-level with Dana, e004 Daily standup, e005 Standup (mobile team), e007 Sprint retro, e008 Weekly team sync, e009 Design review: onboarding flow, e010 Architecture review, e012 Board prep, e013 Team sync, e014 Interview: Senior iOS Engineer (panel), e015 Phone screen – backend candidate, e016 Final round interview @ Lumen Labs, e017 Debrief: iOS candidate, e021 Vendor check-in (Globex), e023 Dentist - cleaning, e025 Vet: Biscuit vaccines, e026 Physical therapy, e027 Therapy session, e028 Eye exam, e029 Blood test (fasting), e030 Haircut w/ Marco, e032 Parent-teacher conference, e034 Plumber visit 8-10am, e035 Flight UA 1234 SFO → JFK, e036 ✈️ LHR→SFO BA285, e037 Train to Boston (Amtrak 2151), e041 School pickup, e042 Pick up Mia from soccer, e043 Daycare closes early, e044 Mia's piano recital, e046 Grant proposal due 5pm, e051 Pilates reformer – spot reserved, e054 Tennis with Sam, e065 Lunch with Chris, e094 Reunión con cliente – Acme, e096 会議: 予算レビュー, e101 Rendez-vous: Kita Eingewöhnung, e102 Dentst appt 🦷, e103 standpu, e104 🔥🔥 prod incident review 🔥🔥, e105 intervew - Jamie (PM), e108 cal w/ jordan re: contract!!, e109 Meet Kai @ Blue Bottle ☕, e110 Coffee chat (virtual), e116 Lunch with Dana, e117 Focus block, e121 Webinar: Swift concurrency deep dive, e124 Interview: Staff Engineer, e126 Gym class
- **laya-choice** (8): e003 Skip-level with Dana, e004 Daily standup, e025 Vet: Biscuit vaccines, e042 Pick up Mia from soccer, e045 Tax filing deadline, e100 Voo para Lisboa TP204, e116 Lunch with Dana, e124 Interview: Staff Engineer
- **laya** (70): e001 1:1 Priya / Alex, e002 Alex <> Jordan weekly 1:1, e003 Skip-level with Dana, e004 Daily standup, e005 Standup (mobile team), e006 Sprint planning, e007 Sprint retro, e008 Weekly team sync, e009 Design review: onboarding flow, e010 Architecture review, e011 Quarterly business review, e012 Board prep, e013 Team sync, e014 Interview: Senior iOS Engineer (panel), e015 Phone screen – backend candidate, e016 Final round interview @ Lumen Labs, e017 Debrief: iOS candidate, e018 Client call: Northwind renewal, e019 Kickoff with Contoso, e020 Sales demo – Fabrikam, e021 Vendor check-in (Globex), e022 Investor update call, e023 Dentist - cleaning, e024 Dr. Patel annual physical, e025 Vet: Biscuit vaccines, e026 Physical therapy, e027 Therapy session, e028 Eye exam, e029 Blood test (fasting), e030 Haircut w/ Marco, e031 Car service drop-off, e032 Parent-teacher conference, e033 DMV appointment, e034 Plumber visit 8-10am, e035 Flight UA 1234 SFO → JFK, e036 ✈️ LHR→SFO BA285, e037 Train to Boston (Amtrak 2151), e038 Airport shuttle pickup, e040 Rental car return by 10, e041 School pickup, e042 Pick up Mia from soccer, e043 Daycare closes early, e044 Mia's piano recital, e045 Tax filing deadline, e046 Grant proposal due 5pm, e050 Spin class (booked), e051 Pilates reformer – spot reserved, e054 Tennis with Sam, e065 Lunch with Chris, e094 Reunión con cliente – Acme, e095 Zahnarzttermin, e096 会議: 予算レビュー, e097 Rendez-vous chez le médecin, e100 Voo para Lisboa TP204, e101 Rendez-vous: Kita Eingewöhnung, e102 Dentst appt 🦷, e103 standpu, e104 🔥🔥 prod incident review 🔥🔥, e105 intervew - Jamie (PM), e108 cal w/ jordan re: contract!!, e109 Meet Kai @ Blue Bottle ☕, e110 Coffee chat (virtual), e112 Wedding – Ana & Leo, e116 Lunch with Dana, e117 Focus block, e120 Commute, e121 Webinar: Swift concurrency deep dive, e123 Take out recycling, e124 Interview: Staff Engineer, e126 Gym class
- **qwen3-0.6b** (0): none
