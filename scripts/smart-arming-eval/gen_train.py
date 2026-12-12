#!/usr/bin/env python3
"""Generates synthetic calendar events for fine-tuning, in the shape of events.jsonl.

    python3 gen_train.py                 # 3000 events -> results/train/train-events.jsonl
    python3 gen_train.py --count 500 --seed 7 --out /tmp/x.jsonl

The events carry no label: a teacher model labels them (label_train.py). Titles are built
from many templates, names, places and languages, with typos and emoji now and then, and none
may equal an eval title once case, spacing and punctuation are dropped, so the eval stays
unseen. Seeded, so a run is reproducible.
"""

import argparse
import json
import os
import random
import re
import unicodedata

import smart_arming as sa

NAMES = ["Priya", "Alex", "Jordan", "Dana", "Sam", "Chris", "Kim", "Jo", "Kai", "Mia", "Leo", "Ana",
         "Ravi", "Mei", "Tom", "Sofia", "Omar", "Lena", "Hiro", "Zoe", "Arjun", "Nina", "Ben", "Fatima",
         "Lucas", "Grace", "Diego", "Aisha", "Noah", "Elena", "Yuki", "Marcus", "Ines", "Pavel", "Rosa"]
COMPANIES = ["Acme", "Initech", "Umbrella", "Hooli", "Stark", "Wayne", "Globex", "Vandelay", "Pied Piper",
             "Soylent", "Tyrell", "Cyberdyne", "Wonka", "Gringotts", "Monarch", "Oscorp", "Aperture"]
TEAMS = ["platform", "mobile", "growth", "payments", "infra", "design", "data", "search", "billing", "web"]
TOPICS = ["roadmap", "Q4 plan", "pricing", "onboarding", "launch", "budget", "hiring plan", "API v2",
          "migration", "OKRs", "security audit", "metrics", "churn", "redesign", "incident 4312"]
DOCTORS = ["Dr. Lee", "Dr. Gomez", "Dr. Shah", "Dr. Novak", "Dr. Okafor", "Dr. Brandt"]
CITIES = [("SEA", "Seattle"), ("LAX", "Los Angeles"), ("ORD", "Chicago"), ("BOS", "Boston"), ("DEN", "Denver"),
          ("AUS", "Austin"), ("YVR", "Vancouver"), ("CDG", "Paris"), ("FRA", "Frankfurt"), ("NRT", "Tokyo"),
          ("DEL", "Delhi"), ("BOM", "Mumbai"), ("MEX", "Mexico City"), ("AMS", "Amsterdam")]
AIRLINES = ["AS", "DL", "AA", "UA", "LH", "AF", "JL", "AI", "KL", "WN"]
CAFES = ["Starbucks", "the corner cafe", "Philz", "Ritual", "Stumptown", "Blue Moon Diner", "Tartine"]
WEEKDAYS = ["Monday", "Tuesday", "Wednesday", "Thursday", "Friday", "Saturday", "Sunday"]


def pick(rng, items):
    return items[rng.randrange(len(items))]


def work_meeting(rng):
    a, b = rng.sample(NAMES, 2)
    team, topic, co = pick(rng, TEAMS), pick(rng, TOPICS), pick(rng, COMPANIES)
    title = pick(rng, [
        f"1:1 {a} <> {b}", f"{a} / {b} 1:1", f"Weekly 1:1 with {a}", f"{a} sync", f"Catch up w/ {a}",
        f"{team.title()} standup", f"Daily {team} standup", f"{team} team weekly", f"{topic} review",
        f"Design review: {topic}", f"{topic} working session", f"Planning: {topic}", f"Retro ({team})",
        f"{team.title()} sprint planning", f"Interview: {a} (backend)", f"Onsite loop – {a}",
        f"Hiring debrief: {a}", f"Call with {co} about {topic}", f"{co} QBR", f"{co} kickoff",
        f"Customer call – {co}", f"Demo for {co}", f"Partner sync: {co}", f"{topic} decision meeting",
        f"Skip level: {a}", f"Mentoring with {a}", f"Exec review – {topic}", f"Postmortem: {topic}",
        f"Pairing with {a}", f"{team} on-call handoff",
    ])
    attendees = pick(rng, [2, 2, 3, 4, 5, 6, 8, 10, 12, 15])
    return dict(title=title, calendarTitle=pick(rng, ["Work", "Work", "Work", "Calendar", f"{co} (shared)"]),
                durationMinutes=pick(rng, [15, 25, 30, 30, 45, 50, 60, 90]), attendeeCount=attendees,
                isOrganizer=rng.random() < 0.3, response=pick(rng, ["accepted", "accepted", "accepted", "maybe", "not answered"]),
                isRecurring=rng.random() < 0.45, hour=rng.randint(8, 17))


def big_broadcast(rng):
    topic = pick(rng, TOPICS)
    title = pick(rng, [f"Webinar: {topic}", f"All hands – {topic}", f"Company town hall", f"Tech talk: {topic}",
                       f"Optional: {topic} lunch & learn", f"Livestream: {topic} launch", f"Org update (recorded)",
                       f"FYI – {topic} brown bag", f"Community call: {topic}"])
    return dict(title=title, calendarTitle=pick(rng, ["Work", "Work", "Events"]), durationMinutes=pick(rng, [30, 45, 60, 90]),
                attendeeCount=pick(rng, [80, 150, 240, 400, 900, None]), isOrganizer=False,
                response=pick(rng, ["accepted", "not answered", "maybe", None]), isRecurring=rng.random() < 0.3,
                hour=rng.randint(9, 17))


def appointment(rng):
    a, doc = pick(rng, NAMES), pick(rng, DOCTORS)
    title = pick(rng, [
        f"Doctor – {doc}", f"{doc} follow-up", "Dentist cleaning", "Orthodontist", "Dermatologist", "Physio",
        f"Therapy w/ {a}", "Counseling session", "Vet appointment (Luna)", "Dog grooming", f"Haircut with {a}",
        "Barber", "Nail salon", "Oil change @ Jiffy", "Tire rotation", "Car inspection", "Passport appointment",
        "Bank appointment", "Notary", "Lawyer meeting", "Accountant – taxes", "Pediatrician – Mia",
        "Flu shot", "MRI scan", "X-ray", "Optometrist", "Allergy shots", "Massage", "Chiropractor",
        "Parent teacher meeting", "Pick up kids from school", "Drop off Leo at practice", "Daycare pickup",
        "Furnace repair 1-3pm", "Internet installer window", "Movers arrive", "Apartment viewing",
        "Electrician visit", "Piano lesson (Mia)", "Driving test",
    ])
    return dict(title=title, calendarTitle=pick(rng, ["Personal", "Personal", "Family", "Home", "Health"]),
                durationMinutes=pick(rng, [20, 30, 45, 60, 90, 120]), attendeeCount=None,
                isOrganizer=pick(rng, [True, None]), response=None, isRecurring=rng.random() < 0.15,
                hour=rng.randint(7, 18))


def travel(rng):
    (f, _), (t, city) = rng.sample(CITIES, 2)
    title = pick(rng, [f"Flight {pick(rng, AIRLINES)} {rng.randint(10, 2999)} {f} → {t}", f"✈️ {f}-{t}",
                       f"Fly to {city}", f"Train to {city}", f"Bus to {city}", f"Ferry to {city}",
                       f"Uber to airport", f"Check out of hotel by 11", f"Car rental pickup – {city}",
                       f"Shuttle to {t}", f"Hotel check-in {city}"])
    return dict(title=title, calendarTitle=pick(rng, ["Travel", "Personal", "Trips", "TripIt"]),
                durationMinutes=pick(rng, [30, 60, 120, 180, 300, 600]), attendeeCount=None, isOrganizer=None,
                response=None, isRecurring=False, hour=rng.randint(5, 21))


def attended_event(rng):
    a, b = rng.sample(NAMES, 2)
    title = pick(rng, [f"{a} & {b}'s wedding", f"{a}'s graduation", f"Funeral – {a}", f"{a}'s recital",
                       f"School play ({a})", f"Soccer game – {a}", f"Concert: {pick(rng, ['Coldplay', 'Phoebe Bridgers', 'Local band', 'the symphony'])}",
                       f"Dinner reservation @ {pick(rng, ['Nopa', 'Zuni', 'Canlis', 'Lupa'])}", f"Spin class (booked)",
                       f"Climbing with {a}", f"Tennis lesson", f"Book club", f"Baby shower – {a}",
                       f"Birthday party for {a}", f"Theater tickets", f"Cooking class", f"Coffee with {a} @ {pick(rng, CAFES)}",
                       f"Lunch w/ {a}", f"Drinks with {a} and {b}", f"Volunteer shift"])
    return dict(title=title, calendarTitle=pick(rng, ["Personal", "Family", "Social", "Personal"]),
                durationMinutes=pick(rng, [45, 60, 90, 120, 180]), attendeeCount=pick(rng, [None, None, 2, 3, 6]),
                isOrganizer=pick(rng, [True, False, None]), response=pick(rng, [None, "accepted", "maybe"]),
                isRecurring=rng.random() < 0.2, hour=rng.randint(9, 21))


def deadline(rng):
    topic = pick(rng, TOPICS)
    title = pick(rng, [f"{topic} due EOD", f"Submit {topic} proposal", "Property tax due", "Visa application deadline",
                       "Last day to return package", f"DEADLINE: {topic}", "Registration closes", "Pay rent",
                       "Renew car registration", "Quarterly estimated taxes", "Grant report due 5pm", "Expense report due"])
    return dict(title=title, calendarTitle=pick(rng, ["Work", "Personal", "Reminders"]), durationMinutes=pick(rng, [0, 15, 30, 1440]),
                attendeeCount=None, isOrganizer=True, response=None, isRecurring=rng.random() < 0.2, hour=rng.randint(8, 17))


def block(rng):
    a, topic, (_, city) = pick(rng, NAMES), pick(rng, TOPICS), pick(rng, CITIES)
    title = pick(rng, [
        "Focus", "No meetings", "Heads-down: " + topic, "Writing time", "Do not book", "Lunch break", "Lunch",
        "Gym", "Morning run", "Walk", "Meditate", "Commute home", "Travel time", "Drive to work", "OOO",
        "Out of office", "PTO", "Vacation – " + city, "Holiday", "Public holiday", "Bank holiday",
        "Working remotely", "WFH", f"{a}'s birthday", f"{a} bday 🎉", "Anniversary", "Water the garden",
        "Call grandma", "Buy groceries", "Pick up prescription", "Laundry", "Clean the fridge", "Pay phone bill",
        "Hold – " + topic, "Tentative: " + topic, "HOLD", "Placeholder", "TBD", "Maybe: dinner with " + a,
        "Busy", "Blocked", "Reminder: " + topic, "Read " + topic + " doc", "Inbox", "Admin time", "Prep time",
    ])
    long = rng.random() < 0.25
    return dict(title=title, calendarTitle=pick(rng, ["Personal", "Work", "Reminders", "Holidays", "Birthdays", "Work"]),
                durationMinutes=1440 if long else pick(rng, [15, 30, 60, 90, 120, 180, 240]),
                attendeeCount=pick(rng, [None, None, None, 1]), isOrganizer=pick(rng, [True, None]),
                response=None, isRecurring=rng.random() < 0.4, showsAsFree=rng.random() < 0.4,
                hour=0 if long else rng.randint(6, 19))


FOREIGN = [
    ("Reunión de equipo", "Trabajo"), ("Cita con el dentista", "Personal"), ("Entrevista – {a}", "Trabajo"),
    ("Vuelo a Madrid IB{n}", "Viajes"), ("Cumpleaños de {a}", "Cumpleaños"), ("Recordatorio: pagar internet", "Personal"),
    ("Teammeeting {t}", "Arbeit"), ("Arzttermin", "Privat"), ("Kundentermin {c}", "Arbeit"), ("Urlaub", "Privat"),
    ("Einkaufen", "Privat"), ("Réunion avec {c}", "Travail"), ("Dentiste", "Perso"), ("Vol pour Lyon AF{n}", "Voyage"),
    ("Anniversaire de {a}", "Perso"), ("Pause déjeuner", "Travail"), ("定例会議", "仕事"), ("歯医者", "プライベート"),
    ("出張: 大阪", "仕事"), ("誕生日 {a}", "誕生日"), ("Reunião com {c}", "Trabalho"), ("Consulta médica", "Pessoal"),
    ("Férias", "Pessoal"), ("Riunione settimanale", "Lavoro"), ("Dentista", "Personale"), ("टीम मीटिंग", "काम"),
    ("डॉक्टर अपॉइंटमेंट", "निजी"),
]


def foreign(rng):
    title, cal = pick(rng, FOREIGN)
    title = title.format(a=pick(rng, NAMES), c=pick(rng, COMPANIES), t=pick(rng, TEAMS), n=rng.randint(100, 999))
    work = cal in ("Trabajo", "Arbeit", "Travail", "仕事", "Trabalho", "Lavoro", "काम")
    return dict(title=title, calendarTitle=cal, durationMinutes=pick(rng, [30, 45, 60, 90, 1440 if not work else 60]),
                attendeeCount=pick(rng, [None, 3, 5]) if work else None, isOrganizer=pick(rng, [False, None]),
                response=pick(rng, ["accepted", None]) if work else None, isRecurring=rng.random() < 0.3,
                hour=rng.randint(8, 18))


KINDS = [(work_meeting, 30), (appointment, 16), (block, 22), (attended_event, 10), (travel, 7),
         (deadline, 5), (big_broadcast, 5), (foreign, 5)]

EMOJI = ["☕", "🎉", "🚀", "📞", "🦷", "✈️", "💪", "🔥", "📅"]


def typo(rng, title):
    words = title.split(" ")
    i = rng.randrange(len(words))
    w = words[i]
    if len(w) > 3:
        j = rng.randrange(1, len(w) - 1)
        w = w[:j] + w[j + 1] + w[j] + w[j + 2:] if rng.random() < 0.5 else w[:j] + w[j + 1:]
    words[i] = w
    return " ".join(words)


def normalise(title):
    text = unicodedata.normalize("NFKC", title).casefold()
    return re.sub(r"[\W_]+", "", text)


def event(rng, index, examples_pool):
    maker = rng.choices([k for k, _ in KINDS], weights=[w for _, w in KINDS])[0]
    e = maker(rng)
    title = e["title"]
    if rng.random() < 0.06:
        title = typo(rng, title)
    if rng.random() < 0.05:
        title = f"{title} {pick(rng, EMOJI)}"
    if rng.random() < 0.08:
        title = title.lower()
    busy_only = rng.random() < 0.03
    hour = e.pop("hour")
    row = {
        "id": f"t{index:04d}",
        "title": "Busy" if busy_only else title,
        "calendarTitle": e["calendarTitle"],
        "weekday": pick(rng, WEEKDAYS),
        "time": f"{hour:02d}:{pick(rng, [0, 0, 0, 15, 30, 30, 45]):02d}",
        "durationMinutes": e["durationMinutes"],
        "attendeeCount": e.get("attendeeCount"),
        "isOrganizer": e.get("isOrganizer"),
        "response": e.get("response"),
        "isRecurring": True if e.get("isRecurring") else None,
        "showsAsFree": True if e.get("showsAsFree") else None,
        "isBusyOnly": busy_only,
    }
    if rng.random() < 0.15 and examples_pool:
        chosen = rng.sample(examples_pool, rng.randint(1, 4))
        if rng.random() < 0.5:
            chosen[0] = {"title": row["title"], "armed": rng.random() < 0.5}
            rng.shuffle(chosen)
        row["examples"] = chosen
    return row


def main():
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("--count", type=int, default=3000)
    parser.add_argument("--seed", type=int, default=20261212)
    parser.add_argument("--out", default=os.path.join(sa.RESULTS, "train", "train-events.jsonl"))
    args = parser.parse_args()

    rng = random.Random(args.seed)
    eval_titles = {normalise(e["title"]) for e in sa.load_events()}
    for e in sa.load_events():
        for ex in e.get("examples") or []:
            eval_titles.add(normalise(ex["title"]))
    pool_rng = random.Random(args.seed + 1)
    examples_pool = []
    for _ in range(200):
        maker = pool_rng.choices([k for k, _ in KINDS], weights=[w for _, w in KINDS])[0]
        t = maker(pool_rng)["title"]
        if normalise(t) not in eval_titles:
            examples_pool.append({"title": t, "armed": pool_rng.random() < 0.5})

    rows, attempts = [], 0
    while len(rows) < args.count:
        attempts += 1
        row = event(rng, len(rows) + 1, examples_pool)
        titles = [row["title"]] + [ex["title"] for ex in row.get("examples", [])]
        if any(normalise(t) in eval_titles for t in titles):
            continue
        rows.append(row)
    sa.write_jsonl(args.out, rows)
    distinct = len({normalise(r["title"]) for r in rows})
    print(f"Wrote {len(rows)} events ({distinct} distinct titles, {attempts - len(rows)} dropped as eval look-alikes) to {args.out}")


if __name__ == "__main__":
    main()
