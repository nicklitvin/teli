"""Writes a made-up logbook for the App Store screenshots, dated relative to today: demo-data.py OUT.json"""
import json, sys, time

DAY = 86_400_000
now = int(time.time() * 1000)
RATED = [  # id, verdict, watch again, days ago, note
    ("m-arrival-2016", "good", True, 1, "Still thinking about the ending"),
    ("t-severance-2022", "good", True, 2, "Best opening titles on TV"),
    ("m-knives-out-2019", "good", True, 3, "Even better the second time"),
    ("m-spirited-away-2001", "good", True, 4, None), ("m-gravity-2013", "ok", False, 5, None),
    ("t-the-bear-2022", "good", False, 6, "Yes, chef"), ("m-tenet-2020", "bad", False, 7, "Lost me halfway"),
    ("m-the-grand-budapest-hotel-2014", "good", True, 9, None), ("t-ted-lasso-2020", "good", True, 10, None),
    ("m-la-la-land-2016", "ok", False, 12, None), ("m-the-martian-2015", "good", True, 13, None),
    ("m-coco-2017", "good", True, 15, "Cried. Twice."), ("t-the-crown-2016", "dnf", False, 17, None),
    ("m-parasite-2019", "good", False, 19, None), ("m-jurassic-park-1993", "good", True, 22, None),
    ("m-avatar-2009", "ok", False, 24, None), ("m-paddington-2-2017", "good", True, 26, None),
    ("t-stranger-things-2016", "ok", False, 28, None), ("m-interstellar-2014", "good", True, 40, None),
    ("m-back-to-the-future-1985", "good", True, 45, None), ("t-the-office-2005", "good", True, 52, None),
    ("m-cats-2019", "bad", False, 60, None), ("m-the-princess-bride-1987", "good", True, 66, None),
    ("m-wall-e-2008", "good", True, 71, None), ("m-casablanca-1942", "good", False, 80, None),
    ("m-amelie-2001", "good", True, 88, None), ("m-inception-2010", "good", False, 95, None),
]
SAVED = [("m-dune-2021", 2), ("t-arcane-2021", 5), ("m-her-2013", 8), ("t-succession-2018", 14), ("m-alien-1979", 21)]
reviews = {}
for id_, verdict, again, days, note in RATED:
    r = {"verdict": verdict, "again": again, "at": now - days * DAY}
    if note: r["note"] = note
    if days % 4 == 1: r["fromList"] = now - (days + 9) * DAY
    reviews[id_] = r
data = {"reviews": reviews, "watchlist": [i for i, _ in SAVED], "dismissed": [], "custom": [],
        "saved": {i: now - d * DAY for i, d in SAVED}}
json.dump(data, open(sys.argv[1], "w"))
