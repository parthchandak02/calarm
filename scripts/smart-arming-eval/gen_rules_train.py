#!/usr/bin/env python3
"""Training data for the Android rule check: which of the person's rules is about this event?

    python3 gen_rules_train.py --base /Volumes/ExternalSSD/models/sft --out /Volumes/ExternalSSD/models/sft-rules

Unlike the arm-or-skip task no teacher is needed: a rule and an event are built from the same
topic, person, calendar or condition, so the right answer is known. Rules that would also fit
are never used as distractors. No title or rule from rules.jsonl is used, and HELD_OUT topics are
left out entirely, so the eval shows whether the model learned to match rules or only these topics.
The chat rows in --base (make_sft.py) are mixed in, so the model keeps its first task.
"""

import argparse
import json
import os
import random

import gen_train as gt
import smart_arming as sa

# In rules.jsonl, never here.
HELD_OUT = ("classpass", "haircut", "all hands", "town hall", "language", "plants", "trash")

# topic group | how a rule names it | event titles. Topics sharing a group are never each other's distractors.
TOPICS = """
fitness|the gym,gym sessions,workouts|Gym session,Leg day,Upper body + cardio,Lifting,PT session at Equinox,Strength training,HIIT,Bootcamp 6:30,Orangetheory,Barry's
fitness|yoga,yoga classes|Hot yoga,Yin with Sara,Ashtanga,Yoga (online),Sunrise vinyasa,Restorative yoga
fitness|pilates,pilates classes|Reformer class,Mat pilates,Club Pilates 7am
fitness|runs,running|Morning run,5k with the club,Long run 12 mi,Track intervals,Tempo run,Parkrun
fitness|swimming,the pool|Swim laps,Masters swim,Pool: 40 min
fitness|cycling,bike rides,spin|Spin class,Peloton 45 min,Group ride,Sunday bike loop
fitness|tennis,racket sports|Tennis with Omar,Padel doubles,Squash court 3,Badminton
climbing|climbing|Bouldering,Climbing gym,Top rope w/ Ben
standup|standups,daily standups,stand-ups|Growth standup,Daily scrum,DSU,Morning stand up,Infra daily,Scrum (15 min)
planning|sprint planning,planning meetings|Sprint 42 planning,Iteration planning,Backlog grooming,Refinement,Quarterly planning
retro|retros,retrospectives|Team retro,Sprint 41 retrospective,Lessons learned session
oneonone|1:1s,one on ones,my 1:1s|1:1 Mei,Dana <> Tom,Omar / Lena weekly,1-1 with my manager,Skip level: Marcus
interview|interviews,candidate interviews|Interview: PM candidate,Onsite loop - Zoe,Phone screen (iOS),Technical interview,Hiring panel
client|client calls,customer calls,calls with clients|Hooli check-in call,Customer call - Globex,Client review: Wayne,Initech QBR,Renewal call - Stark
demo|demos,product demos|Sprint demo,Demo Friday,Show and tell,Demo for Umbrella
review|design reviews,design critiques|Design crit,Design review: onboarding,UX review
codereview|code reviews,architecture reviews|Architecture review,RFC review,Code walkthrough
oncall|on-call handoffs,on-call|On-call handoff,Pager rotation starts,PagerDuty shift
incident|incident reviews,postmortems|Postmortem: login outage,Incident 88 review
training|training,compliance training|Security training,Harassment prevention course,Compliance refresher,New manager training
social|happy hours,work socials,team socials|Team happy hour,Offsite karaoke,Friday drinks,Social: board games
officehours|office hours|Data office hours,HR open hour,IT drop-in
webinar|webinars,online talks|Webinar: tax basics,Live talk: AI in retail,Virtual summit keynote,Online seminar
focus|focus time,focus blocks,deep work|Heads down,No-meeting block,Writing time,Deep focus,Maker time,Do not disturb - coding
lunch|lunch,lunches,lunch breaks|Lunch break,Lunch w/ Nina,Lunch @ Tartine,Working lunch
dinner|dinners,dinner|Dinner at Zuni,Dinner with Grace,Family dinner,Supper club
coffee|coffee chats,coffee|Coffee with Pavel,Coffee chat - Ines,Donut: coffee intro
drinks|drinks|Drinks with Lucas,Cocktails @ Trick Dog,Beers after work
brunch|brunch|Brunch with Aisha,Sunday brunch
date|date night|Date night,Dinner & movie with Kim
doctor|doctor appointments,doctors,medical appointments|Dr. Gomez,GP visit,Cardiologist,Dermatology follow-up,MRI,Annual physical,Blood test
dentist|the dentist,dentist appointments,dental appointments|Teeth cleaning,Orthodontist,Dental crown fitting,Hygienist 10am
therapy|therapy,therapy sessions|Therapy w/ Elena,Counselling,Session with my therapist
vet|the vet,vet visits|Vet - Luna,Vaccines for the cat,Dog checkup
beauty|nail appointments,manicures|Nails,Gel manicure,Pedicure @ Lux
massage|massages,massage|Deep tissue massage,Massage w/ Yuki,Spa: 60 min massage
meds|medicine,taking medicine,my pills,medication|Take ibuprofen,Insulin,Blood pressure pill,Metformin 500,Eye drops,Birth control,Thyroid tablet
vitamins|vitamins,supplements|Magnesium,Fish oil,Multivitamin,Iron supplement
flight|flights,flying|Flight to Austin,UA 233 SFO-ORD,✈ DEL→BOM,Fly home,AS 1189 to Seattle,6E 204 BLR-DEL
train|trains,train rides|Amtrak to NYC,Train to Paris,Eurostar 9:31,Caltrain 7:12
hotel|hotel check-ins,hotel check-outs,hotels|Check out of Marriott,Hotel check-in,Checkout by 11
airporttransfer|airport rides,rides to the airport|Uber to SFO,Taxi to airport,Airport shuttle
commute|my commute,commuting,leaving for work|Drive to work,Head to the office,Bus to work,Leave home,Travel time to HQ
pickup|school pickup,picking up the kids,school runs|Pick up Mia,School run,Daycare pickup,Get kids from practice
dropoff|school drop-off,dropping off the kids|Drop Leo at school,Daycare drop-off,Morning drop off
kidsports|kids' sports,soccer practice|Leo soccer practice,Mia swim meet,Little league game
music|piano lessons,music lessons|Piano - Mia,Guitar lesson,Violin with Mrs. Park
playdate|playdates|Playdate with Noah,Park w/ Ana's kids
schoolevent|school events|School concert,Science fair,Open house at school
birthday|birthdays,people's birthdays|Lena's bday,Birthday: Grandpa,Omar's 40th,🎂 Rosa
anniversary|anniversaries,our anniversary|Anniversary,Mom & Dad 35 years
holiday|public holidays,holidays|Bank holiday,Labor Day,Diwali,Boxing Day
bills|bills,bill payments,payments|Rent due,Electric bill,Pay Visa,Mortgage payment,Pay water bill,Internet bill due
taxes|taxes,tax deadlines|File taxes,Quarterly estimated tax,Tax extension deadline
subscription|subscription renewals,free trials ending|Cancel Hulu trial,Netflix renews,Domain renewal
errand|errands,shopping|Return Amazon box,Target run,Pick up dry cleaning,Costco,Post office
grocery|groceries,grocery shopping|Grocery run,Trader Joe's,Weekly food shop
laundry|laundry|Wash sheets,Laundry night,Move clothes to dryer
cleaning|cleaning,chores,housework|Vacuum,Clean the bathroom,Mop floors,Dust shelves
pets|feeding the cat,feeding the pets|Feed Milo,Cat dinner,Dog food
dogwalk|walking the dog,dog walks|Walk Biscuit,Dog walk,Take Rex out
carservice|car service,car maintenance|Oil change,Tire rotation,Smog check,Brake inspection
homerepair|repair visits,home repairs|Plumber 1-3pm,Electrician,Fridge repair,Handyman
delivery|deliveries,packages|IKEA delivery,FedEx window,Sofa arrives
realestate|apartment viewings,house viewings|Apt tour: Oak St,Open house 2pm,Viewing - 3BR
church|church,mass|Sunday mass,Church,Bible study
meditation|meditation,meditating|Meditate,Headspace 10 min,Breathwork
reading|reading time,reading|Read 20 pages,Reading hour
bookclub|book club|Book club: Dune,Novel night
concert|concerts,live shows|Concert: Khruangbin,Jazz night,The National @ Fox
movie|movies,the movies|Movie: Dune 3,Cinema with Hiro,IMAX tickets
theater|plays,the theater|Hamilton,Theater tickets,Opera
sportsgame|games on TV,watching games|Warriors vs Lakers,F1 qualifying,World Cup final
gaming|game nights,gaming|D&D,Game night,Raid with guild
wedding|weddings|Sofia & Tom's wedding,Wedding: Arjun,Sangeet
wine|wine tastings|Wine tasting,Napa tour
volunteering|volunteering,volunteer shifts|Food bank shift,Beach cleanup,Soup kitchen
class|cooking classes,art classes|Pottery class,Knife skills class,Life drawing,Sourdough workshop
exam|exams,tests|Bio midterm,GRE,Final exam: Stats,Driving test
lecture|lectures,my lectures|CS 161 lecture,Econ lecture,Organic chem
studygroup|study groups,studying|Study group,Library: revise,Exam prep
deadline|deadlines|Proposal due,Grant deadline,Submit abstract
report|status reports,weekly reports|Send weekly report,Status update due
timesheet|timesheets|Submit timesheet,Timesheet reminder
payroll|payroll|Run payroll,Approve payroll
parking|street cleaning,moving the car|Move car - street sweeping,Alternate side parking
hold|holds,tentative holds|HOLD: Q1 kickoff,Hold - TBD,Tentative: vendor
ooo|vacation blocks,out of office,time off|OOO,PTO,Annual leave,Away - Lisbon
callfamily|calling my parents,calls with family|Call Mom,FaceTime grandma,Ring Dad
sleep|bedtime,sleep|Wind down,Bedtime,Lights out
water|drinking water|Hydrate,Drink water
stretch|stretching,breaks|Stretch,Stand up and move,Eye break
"""

RING = ["Always ring for {x}", "Ring for {x}", "Ring for {x} too", "Always alarm {x}", "I never want to miss {x}", "Don't let me miss {x}",
        "Make sure {x} ring", "Set an alarm for {x}", "Alarm for {x}", "Wake me for {x}", "{X}: always ring",
        "I need an alarm for {x}", "always ring {x}", "Remind me loudly about {x}", "Yes to {x}"]
MUTE = ["Never ring for {x}", "No alarms for {x}", "No alarm for {x}", "Don't ring for {x}", "Skip {x}", "Mute {x}",
        "{X} don't need an alarm", "Stop ringing for {x}", "Ignore {x}", "Leave {x} off", "I don't need alarms for {x}",
        "{X}: never ring", "never ring {x}", "Silence {x}", "No to {x}", "Do not ring for {x}, I remember those"]
# None that names a topic: "Church events" would half fit Sunday mass on another calendar.
CALENDARS = ["Work", "Personal", "Family", "Home", "Kids", "Side project", "Shared", "Private", "Reminders", "Ana & Tom"]
WORK_GROUPS = {"standup", "planning", "retro", "oneonone", "interview", "client", "demo", "review", "codereview", "oncall",
               "incident", "training", "social", "officehours", "webinar", "focus", "hold", "report", "timesheet", "payroll"}
MEETING_GROUPS = WORK_GROUPS - {"focus", "hold", "report", "timesheet", "payroll"}


def topics():
    out = []
    for line in TOPICS.strip().splitlines():
        group, names, titles = line.split("|")
        out.append((group, names.split(","), titles.split(",")))
    return out


def phrase(rng, ring, x):
    return gt.pick(rng, RING if ring else MUTE).format(x=x, X=x[0].upper() + x[1:])


def make_event(rng, all_topics):
    group, names, titles = gt.pick(rng, all_topics)
    title, person = gt.pick(rng, titles), None
    if group in ("oneonone", "client", "coffee", "lunch", "dinner", "planning", "review") and rng.random() < 0.5:
        person = gt.pick(rng, gt.NAMES)
        title = gt.pick(rng, ["{t} with {p}", "{p}: {t}", "{t} / {p}", "{t} (w/ {p})"]).format(t=title, p=person)
    work = group in WORK_GROUPS
    if rng.random() < 0.06:
        title = title.lower() if rng.random() < 0.5 else title + " " + gt.pick(rng, gt.EMOJI)
    return {
        "title": title, "group": group, "names": names,
        "calendarTitle": "Work" if work and rng.random() < 0.8 else gt.pick(rng, CALENDARS),
        "weekday": gt.pick(rng, gt.WEEKDAYS),
        "time": f"{rng.randint(6, 21):02d}:{gt.pick(rng, [0, 0, 15, 30, 45]):02d}",
        "durationMinutes": gt.pick(rng, [5, 15, 30, 30, 45, 60, 60, 90, 120, 240]),
        "attendeeCount": gt.pick(rng, [2, 3, 5, 8, 12, 18, 30, 55, 200]) if group in MEETING_GROUPS else gt.pick(rng, [None, None, None, 2, 4]),
        "isOrganizer": gt.pick(rng, [None, True, False]), "response": gt.pick(rng, [None, "accepted", "maybe"]),
        "isRecurring": True if rng.random() < 0.4 else None, "showsAsFree": True if rng.random() < 0.05 else None,
    }


def make_rule(rng, event, all_topics, applies):
    """One rule that is, or is not, about the event: (text, verdict), or None when this kind cannot say."""
    ring = rng.random() < 0.45
    verdict = "ARM" if ring else "SKIP"
    kind = rng.choices(["topic", "person", "calendar", "day", "hour", "size", "length"], [58, 11, 11, 7, 5, 5, 3])[0]
    if kind == "topic":
        if applies:
            text = gt.pick(rng, event["names"])
            if rng.random() < 0.15:  # "yoga or happy hours"
                text += " or " + gt.pick(rng, gt.pick(rng, [t for t in all_topics if t[0] != event["group"]])[1])
        else:
            text = gt.pick(rng, gt.pick(rng, [t for t in all_topics if t[0] != event["group"] and not related(t[0], event["group"])])[1])
        return phrase(rng, ring, text), verdict
    if kind == "person":
        inside = [n for n in gt.NAMES if n.lower() in event["title"].lower()]
        if applies != bool(inside) and applies:
            return None
        name = gt.pick(rng, inside if applies else [n for n in gt.NAMES if n not in inside])
        return phrase(rng, ring, gt.pick(rng, ["anything with {}", "meetings with {}", "everything with {}", "{}"]).format(name)), verdict
    if kind == "calendar":
        names = [event["calendarTitle"]] if applies else [c for c in CALENDARS if c != event["calendarTitle"]]
        cal = gt.pick(rng, names)
        return phrase(rng, ring, gt.pick(rng, ["everything on my {} calendar", "the {} calendar", "anything in {}", "{} events"]).format(cal)), verdict
    if kind == "day":
        day = event["weekday"]
        if not applies:
            day = gt.pick(rng, [d for d in gt.WEEKDAYS if d != day])
        weekend = day in ("Saturday", "Sunday")
        if rng.random() < 0.3 and weekend == (event["weekday"] in ("Saturday", "Sunday")) == applies:
            return phrase(rng, ring, "anything on weekends" if weekend else "anything on weekdays"), verdict
        if rng.random() < 0.5:
            cal = event["calendarTitle"]
            if not ring and rng.random() < 0.5:
                return f"No {cal if ' ' in cal else cal.lower()} alarms on {day}s", verdict
            return phrase(rng, ring, f"{cal} events on {day}s"), verdict
        return phrase(rng, ring, f"anything on {day}s"), verdict
    if kind == "hour":
        hour, minute = map(int, event["time"].split(":"))
        now, limit = hour * 60 + minute, gt.pick(rng, [7, 8, 9, 10, 12, 17, 18, 19, 20])
        before = rng.random() < 0.5
        if (now < limit * 60 if before else now >= limit * 60) != applies:
            return None
        clock = f"{limit}am" if limit < 12 else "noon" if limit == 12 else f"{limit - 12}pm"
        return phrase(rng, ring, f"anything {'before' if before else 'after'} {clock}"), verdict
    if kind == "size":
        count, limit = event["attendeeCount"], gt.pick(rng, [5, 10, 15, 20, 25, 50, 100])
        if count is None or (count > limit) != applies:
            return None
        return phrase(rng, ring, gt.pick(rng, ["meetings with more than {} people", "anything over {} people", "meetings bigger than {}"]).format(limit)), verdict
    limit = gt.pick(rng, [30, 60, 120])
    if (event["durationMinutes"] > limit) != applies:
        return None
    return phrase(rng, ring, f"anything longer than {limit} minutes"), verdict


RELATED = [{"client", "demo"}, {"client", "oneonone"}, {"meds", "vitamins"}, {"pickup", "dropoff", "kidsports", "schoolevent"},
           {"doctor", "dentist", "therapy", "vet"}, {"dinner", "date"}, {"date", "movie"}, {"drinks", "social"}, {"brunch", "lunch"},
           {"errand", "grocery", "laundry", "cleaning"}, {"commute", "airporttransfer", "train"}, {"flight", "airporttransfer"},
           {"ooo", "holiday"}, {"deadline", "taxes", "report", "timesheet", "bills", "subscription"}, {"exam", "studygroup", "lecture"},
           {"review", "codereview", "retro", "incident"}, {"class", "music"}, {"concert", "theater"}, {"fitness", "climbing", "stretch"},
           {"beauty", "massage"}, {"webinar", "training", "lecture"}, {"client", "lunch"}, {"meditation", "stretch", "sleep"}]


def related(a, b):
    return any(a in group and b in group for group in RELATED)


def example(rng, all_topics):
    event = make_event(rng, all_topics)
    hit = None
    if rng.random() < 0.6:
        while hit is None:
            hit = make_rule(rng, event, all_topics, True)
    size = rng.choices([1, 2, 3, 4, 6, 8, 10], [42, 18, 14, 10, 7, 5, 4])[0]
    rules = [hit[0]] if hit else []
    while len(rules) < size:
        other = make_rule(rng, event, all_topics, False)
        if other and other[0] not in rules:
            rules.append(other[0])
    rng.shuffle(rules)
    event["rules"] = rules
    event["answer"] = f"{hit[0]}|{hit[1]}" if hit else "no rule|NONE"
    return event


def main():
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("--base", help="make_sft.py's folder, mixed in")
    parser.add_argument("--out", required=True)
    parser.add_argument("--count", type=int, default=6000)
    parser.add_argument("--seed", type=int, default=20261225)
    args = parser.parse_args()

    rng = random.Random(args.seed)
    seen = sa.load_events(os.path.join(sa.HERE, "rules.jsonl")) + sa.load_events()
    titles = {gt.normalise(e["title"]) for e in seen}
    # A lone short rule ("Ring for flights") is the only way to say it; what must be unseen is the pair.
    rows, all_topics = [], [(g, n, [t for t in ts if gt.normalise(t) not in titles]) for g, n, ts in topics()]
    all_topics = [t for t in all_topics if t[2]]
    assert not any(word in TOPICS.lower() for word in HELD_OUT)
    while len(rows) < args.count:
        e = example(rng, all_topics)
        rows.append({"messages": [
            {"role": "system", "content": sa.CHECK_INSTRUCTIONS},
            {"role": "user", "content": sa.check_prompt(e)},
            {"role": "assistant", "content": e["answer"]},
        ]})
    cut = args.count // 20
    splits = {"valid": rows[:cut], "train": rows[cut:]}
    for name, part in splits.items():
        if args.base:
            with open(os.path.join(args.base, f"{name}.jsonl"), encoding="utf-8") as f:
                part += [json.loads(line) for line in f]
        rng.shuffle(part)
        sa.write_jsonl(os.path.join(args.out, f"{name}.jsonl"), part)
    counts = {v: sum(r["messages"][2]["content"].endswith("|" + v) for r in rows) for v in ("ARM", "SKIP", "NONE")}
    print({k: len(v) for k, v in splits.items()}, counts, f"{len(all_topics)} topics")


if __name__ == "__main__":
    main()
