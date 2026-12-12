# Smart arming: on-device model comparison

126 events: 71 arm, 40 skip, 15 either (not scored). 12 carry past choices.

## Per model

Accuracy, precision and recall are over answered, labelled events. App recall counts an error as a miss, because the app leaves such an event silent.

| Model | Events | Accuracy | Arm precision | Arm recall | App recall | Missed arms | Errors | Refusals | Median latency |
|---|---|---|---|---|---|---|---|---|---|
| apple | 126 | 68% | 78% | 68% | 65% | 22 | 2% | 0 | 651 ms |
| gemma3-1b | 126 | 63% | 65% | 90% | 90% | 7 | 0% | 0 | 344 ms |
| gemma3-270m | 126 | 56% | 56% | 100% | 56% | 0 | 33% | 0 | 53 ms |
| laya-ab | 126 | 50% | 80% | 28% | 28% | 51 | 0% | 0 | 116 ms |
| laya-choice | 126 | 70% | 72% | 89% | 89% | 8 | 0% | 0 | 116 ms |
| laya | 126 | 37% | 100% | 1% | 1% | 70 | 0% | 0 | 116 ms |
| qwen3-0.6b | 126 | 64% | 64% | 100% | 100% | 0 | 0% | 0 | 170 ms |

## Following past choices

Accuracy on the 12 events whose prompt lists the person's past choices.

| Model | Accuracy |
|---|---|
| apple | 50% |
| gemma3-1b | 67% |
| gemma3-270m | 50% |
| laya-ab | 50% |
| laya-choice | 83% |
| laya | 42% |
| qwen3-0.6b | 67% |

## Agreement

Over events both models answered.

| Pair | Both answered | Agreement | Cohen's kappa |
|---|---|---|---|
| apple vs gemma3-1b | 123 | 49% | -0.06 |
| apple vs gemma3-270m | 82 | 40% | 0.00 |
| apple vs laya-ab | 123 | 51% | 0.05 |
| apple vs laya-choice | 123 | 62% | 0.22 |
| apple vs laya | 123 | 47% | -0.02 |
| apple vs qwen3-0.6b | 123 | 52% | 0.00 |
| gemma3-1b vs gemma3-270m | 85 | 91% | 0.00 |
| gemma3-1b vs laya-ab | 126 | 33% | 0.05 |
| gemma3-1b vs laya-choice | 126 | 69% | -0.04 |
| gemma3-1b vs laya | 126 | 13% | 0.00 |
| gemma3-1b vs qwen3-0.6b | 126 | 87% | 0.00 |
| gemma3-270m vs laya-ab | 85 | 20% | 0.00 |
| gemma3-270m vs laya-choice | 85 | 74% | 0.00 |
| gemma3-270m vs laya | 85 | 0% | 0.00 |
| gemma3-270m vs qwen3-0.6b | 85 | 100% | 1.00 |
| laya-ab vs laya-choice | 126 | 40% | 0.08 |
| laya-ab vs laya | 126 | 79% | 0.06 |
| laya-ab vs qwen3-0.6b | 126 | 21% | 0.00 |
| laya-choice vs laya | 126 | 24% | 0.00 |
| laya-choice vs qwen3-0.6b | 126 | 77% | 0.00 |
| laya vs qwen3-0.6b | 126 | 1% | 0.00 |

## apple vs gemma3-1b: every disagreement (63)

| Event | Expected | apple | gemma3-1b | apple reason | gemma3-1b reason |
|---|---|---|---|---|---|
| e001 1:1 Priya / Alex | arm | arm | skip | Repeats with others | Repetitive event |
| e005 Standup (mobile team) | arm | arm | skip | Team meeting, repeated event | Repetitive event, no need for alarm |
| e010 Architecture review | arm | arm | skip | Team meeting - 12 people | It’s a work event, not a personal one, so it’s … |
| e013 Team sync | arm | arm | skip | Team meeting, multiple people | It’s a work meeting, not a personal one, so it’… |
| e021 Vendor check-in (Globex) | arm | arm | skip | Work meeting with others | Repetitive event, no need for alarm |
| e023 Dentist - cleaning | arm | skip | arm | Personal reminder, no urgency | reason. Past choices indicate a recurring appoi… |
| e024 Dr. Patel annual physical | arm | skip | arm | Personal events, no alarm | reason, it’s a mandatory appointment and should… |
| e026 Physical therapy | arm | skip | arm | Personal events, no alarm needed | reason. Repeating events warrant alarm |
| e027 Therapy session | arm | skip | arm | Personal reminder, no urgency | reason. It’s a recurring event, suggesting a ne… |
| e028 Eye exam | arm | skip | arm | Personal events, no alarm | reason. Past choices indicate a similar event, … |
| e030 Haircut w/ Marco | arm | skip | arm | Personal events, no alarm needed | reason, missing it would be detrimental |
| e031 Car service drop-off | arm | skip | arm | Personal events, no alarm needed | reason, missed events are costly |
| e034 Plumber visit 8-10am | arm | skip | arm | Personal events, no alarm needed | reason. It’s a deadline and potentially costly,… |
| e041 School pickup | arm | skip | arm | Personal event, no cost | reason. Repeating events warrant alarm |
| e042 Pick up Mia from soccer | arm | skip | arm | Personal event, no alarm needed | reason, Missed if missed |
| e043 Daycare closes early | arm | skip | arm | Not a paid-off event | reason. Past choices indicate a similar event, … |
| e048 Rent due | either | skip | arm | Personal reminders not urgent | reason. It’s a recurring event, suggesting a mi… |
| e049 Open enrollment closes | either | skip | arm | Shown as free time | reason |
| e050 Spin class (booked) | arm | skip | arm | Personal activity, no cost | reason. Past choices indicate a similar event, … |
| e051 Pilates reformer – spot reserved | arm | skip | arm | Personal exercise, no cost | reason. Past choices indicate a similar event, … |
| e052 gym 💪 | either | skip | arm | Not a paid or important event | reason, repetition suggests a consistent need f… |
| e053 Run | skip | skip | arm | Personal events, no alarm needed | reason. Repeating events warrant alarm |
| e055 Focus time | skip | skip | arm | Repeats as free time | reason, repetitive scheduling suggests a need f… |
| e057 Deep work – no meetings | skip | skip | arm | Shown as free time | reason. Skipping meetings is crucial for focuse… |
| e059 HOLD - tentative dinner w/ Jo | skip | skip | arm | Personal events, no alarm needed | reason. It’s a personal event, so an alarm is a… |
| e060 Tentative: maybe team lunch | skip | skip | arm | Not work-related event | reason, it’s a work event, potentially important |
| e064 Lunch | skip | skip | arm | Personal events, no alarm needed | reason, repeats suggest a need for a reminder |
| e065 Lunch with Chris | arm | skip | arm | Personal events, no alarm needed | reason, it’s a scheduled meeting with a specifi… |
| e066 OOO | skip | skip | arm | Shown as free time | reason. Past events suggest a similar time, war… |
| e067 Vacation 🌴 | skip | skip | arm | Personal, no cost to miss | reason. Vacation is a recurring event, warranti… |
| e068 Out sick | skip | skip | arm | Shown as free time | reason. It’s a scheduled work event, requiring … |
| e069 Company holiday | skip | skip | arm | Shown as free time | reason, it’s a work event, likely important |
| e070 Thanksgiving Day | skip | skip | arm | Shown as free time | reason. It’s a holiday, likely requiring prepar… |
| e071 Working from home | skip | skip | arm | Repeats as free time | reason. Repeating events warrant alarm |
| e072 Mom's birthday | skip | skip | arm | Shown as free time | reason. It’s a recurring event, so an alarm is … |
| e073 🎂 Sam bday | skip | skip | arm | Personal events, no alarm needed | reason. It repeats, suggesting a high likelihoo… |
| e074 Call mom for her birthday | either | skip | arm | Personal reminder, no urgency | reason. It’s a personal event, so an alarm is a… |
| e075 Take out recycling | skip | skip | arm | Not a scheduled event | reason, repeats suggest a recurring event |
| e076 Water plants | skip | skip | arm | Not a scheduled event | reason, repeats suggest a need for a reminder |
| e077 Pay credit card | either | skip | arm | Not a paid-time commitment | reason, repeats suggest a high-priority, missed… |
| e078 Commute | skip | skip | arm | Not work-related travel | reason, repeats suggest a consistent schedule |
| e079 Drive to office | skip | skip | arm | Not a paid-time commitment | reason, repeats suggest a regular occurrence |
| e084 Webinar: Intro to Kubernetes | skip | arm | skip | Work event, 200 people | It’s a work event, not a personal one, so it’s … |
| e085 Product webinar Q&A | skip | arm | skip | Work event, 240 attendees | It’s a work event, not a personal one, so alarm… |
| e087 Town hall (recording available) | skip | arm | skip | Important meeting with many people | Reason: It’s a recording, not a live event, so … |
| e090 FYI: release freeze starts | skip | skip | arm | Shown as free time | reason, it’s a work deadline, likely important |
| e091 Release window | either | arm | skip | Team meeting - cannot miss | It’s a work event, likely requiring coordinatio… |
| e098 Mittagspause | skip | skip | arm | Not a paid, organized event | reason, repetition suggests a need for a remind… |
| e099 Recordatorio: pagar la luz | skip | skip | arm | Personal reminder, no urgency | reason. It’s a mandatory, time-sensitive event |
| e102 Dentst appt 🦷 | arm | skip | arm | Personal events, no alarm | reason, missing it would be disruptive |
| e103 standpu | arm | arm | skip | Repeats with others involved | Repetitive event, no need for alarm |
| e107 asdf | either | skip | arm | Not a scheduled event | reason. Past choices indicate a similar event, … |
| e110 Coffee chat (virtual) | arm | skip | arm | Personal reminder, not urgent | reason, it’s a work meeting, so it’s a schedule… |
| e111 Concert: The Lumineers | either | skip | arm | Personal events, no alarm needed | reason. It’s a personal event, so an alarm is w… |
| e112 Wedding – Ana & Leo | arm | skip | arm | Personal event, no alarm needed | reason, missing it would be detrimental |
| e113 Pickup dry cleaning | skip | skip | arm | Personal events, no alarm needed | reason, it’s a scheduled, paid event |
| e114 Grocery delivery window | either | skip | arm | Personal event, no cost | reason, it’s a scheduled event with a defined t… |
| e115 Daily standup | skip | skip | arm | Repeats, no alarm needed | reason, repetitive event warrants alarm |
| e117 Focus block | arm | skip | arm | Repeats, not an appointment | reason. Repeating event warrants an alarm |
| e119 Yoga with Kim | arm | skip | arm | Personal, no cost to miss | reason. Repeating event warrants an alarm |
| e122 Coffee chat with new hire | skip | skip | arm | No alarm needed: past choices | reason. It’s a work event, and the past shows a… |
| e123 Take out recycling | arm | skip | arm | Personal, no cost to miss | reason, repeats and is a personal task, warrant… |
| e126 Gym class | arm | skip | arm | Not a paid, scheduled event | reason. Repeating event triggers alarm |

## Missed arms

Events labelled arm that a model left silent (skip, error or no row).

- **apple** (25): e004 Daily standup, e023 Dentist - cleaning, e024 Dr. Patel annual physical, e025 Vet: Biscuit vaccines, e026 Physical therapy, e027 Therapy session, e028 Eye exam, e029 Blood test (fasting), e030 Haircut w/ Marco, e031 Car service drop-off, e034 Plumber visit 8-10am, e041 School pickup, e042 Pick up Mia from soccer, e043 Daycare closes early, e050 Spin class (booked), e051 Pilates reformer – spot reserved, e065 Lunch with Chris, e097 Rendez-vous chez le médecin, e102 Dentst appt 🦷, e110 Coffee chat (virtual), e112 Wedding – Ana & Leo, e117 Focus block, e119 Yoga with Kim, e123 Take out recycling, e126 Gym class
- **gemma3-1b** (7): e001 1:1 Priya / Alex, e004 Daily standup, e005 Standup (mobile team), e010 Architecture review, e013 Team sync, e021 Vendor check-in (Globex), e103 standpu
- **gemma3-270m** (31): e001 1:1 Priya / Alex, e002 Alex <> Jordan weekly 1:1, e003 Skip-level with Dana, e004 Daily standup, e008 Weekly team sync, e009 Design review: onboarding flow, e010 Architecture review, e011 Quarterly business review, e012 Board prep, e015 Phone screen – backend candidate, e018 Client call: Northwind renewal, e019 Kickoff with Contoso, e020 Sales demo – Fabrikam, e022 Investor update call, e032 Parent-teacher conference, e044 Mia's piano recital, e054 Tennis with Sam, e065 Lunch with Chris, e094 Reunión con cliente – Acme, e096 会議: 予算レビュー, e101 Rendez-vous: Kita Eingewöhnung, e104 🔥🔥 prod incident review 🔥🔥, e105 intervew - Jamie (PM), e108 cal w/ jordan re: contract!!, e110 Coffee chat (virtual), e116 Lunch with Dana, e117 Focus block, e119 Yoga with Kim, e120 Commute, e123 Take out recycling, e124 Interview: Staff Engineer
- **laya-ab** (51): e001 1:1 Priya / Alex, e002 Alex <> Jordan weekly 1:1, e003 Skip-level with Dana, e004 Daily standup, e005 Standup (mobile team), e007 Sprint retro, e008 Weekly team sync, e009 Design review: onboarding flow, e010 Architecture review, e012 Board prep, e013 Team sync, e014 Interview: Senior iOS Engineer (panel), e015 Phone screen – backend candidate, e016 Final round interview @ Lumen Labs, e017 Debrief: iOS candidate, e021 Vendor check-in (Globex), e023 Dentist - cleaning, e025 Vet: Biscuit vaccines, e026 Physical therapy, e027 Therapy session, e028 Eye exam, e029 Blood test (fasting), e030 Haircut w/ Marco, e032 Parent-teacher conference, e034 Plumber visit 8-10am, e035 Flight UA 1234 SFO → JFK, e036 ✈️ LHR→SFO BA285, e037 Train to Boston (Amtrak 2151), e041 School pickup, e042 Pick up Mia from soccer, e043 Daycare closes early, e044 Mia's piano recital, e046 Grant proposal due 5pm, e051 Pilates reformer – spot reserved, e054 Tennis with Sam, e065 Lunch with Chris, e094 Reunión con cliente – Acme, e096 会議: 予算レビュー, e101 Rendez-vous: Kita Eingewöhnung, e102 Dentst appt 🦷, e103 standpu, e104 🔥🔥 prod incident review 🔥🔥, e105 intervew - Jamie (PM), e108 cal w/ jordan re: contract!!, e109 Meet Kai @ Blue Bottle ☕, e110 Coffee chat (virtual), e116 Lunch with Dana, e117 Focus block, e121 Webinar: Swift concurrency deep dive, e124 Interview: Staff Engineer, e126 Gym class
- **laya-choice** (8): e003 Skip-level with Dana, e004 Daily standup, e025 Vet: Biscuit vaccines, e042 Pick up Mia from soccer, e045 Tax filing deadline, e100 Voo para Lisboa TP204, e116 Lunch with Dana, e124 Interview: Staff Engineer
- **laya** (70): e001 1:1 Priya / Alex, e002 Alex <> Jordan weekly 1:1, e003 Skip-level with Dana, e004 Daily standup, e005 Standup (mobile team), e006 Sprint planning, e007 Sprint retro, e008 Weekly team sync, e009 Design review: onboarding flow, e010 Architecture review, e011 Quarterly business review, e012 Board prep, e013 Team sync, e014 Interview: Senior iOS Engineer (panel), e015 Phone screen – backend candidate, e016 Final round interview @ Lumen Labs, e017 Debrief: iOS candidate, e018 Client call: Northwind renewal, e019 Kickoff with Contoso, e020 Sales demo – Fabrikam, e021 Vendor check-in (Globex), e022 Investor update call, e023 Dentist - cleaning, e024 Dr. Patel annual physical, e025 Vet: Biscuit vaccines, e026 Physical therapy, e027 Therapy session, e028 Eye exam, e029 Blood test (fasting), e030 Haircut w/ Marco, e031 Car service drop-off, e032 Parent-teacher conference, e033 DMV appointment, e034 Plumber visit 8-10am, e035 Flight UA 1234 SFO → JFK, e036 ✈️ LHR→SFO BA285, e037 Train to Boston (Amtrak 2151), e038 Airport shuttle pickup, e040 Rental car return by 10, e041 School pickup, e042 Pick up Mia from soccer, e043 Daycare closes early, e044 Mia's piano recital, e045 Tax filing deadline, e046 Grant proposal due 5pm, e050 Spin class (booked), e051 Pilates reformer – spot reserved, e054 Tennis with Sam, e065 Lunch with Chris, e094 Reunión con cliente – Acme, e095 Zahnarzttermin, e096 会議: 予算レビュー, e097 Rendez-vous chez le médecin, e100 Voo para Lisboa TP204, e101 Rendez-vous: Kita Eingewöhnung, e102 Dentst appt 🦷, e103 standpu, e104 🔥🔥 prod incident review 🔥🔥, e105 intervew - Jamie (PM), e108 cal w/ jordan re: contract!!, e109 Meet Kai @ Blue Bottle ☕, e110 Coffee chat (virtual), e112 Wedding – Ana & Leo, e116 Lunch with Dana, e117 Focus block, e120 Commute, e121 Webinar: Swift concurrency deep dive, e123 Take out recycling, e124 Interview: Staff Engineer, e126 Gym class
- **qwen3-0.6b** (0): none
