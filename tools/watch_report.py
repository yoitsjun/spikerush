"""What players like and what they ignore: a report from WatchService's daily counts.

  watch_report.py --cloud [--days 7]      read the live game's DataStore through Open Cloud. The key
                                          (Documents/NewVolleyball/.roblox_api_key) needs the data
                                          store scope "read entry" on this experience.
  watch_report.py dump.json               read what tools/watch_dump.luau printed in Studio
  ... --note FILE.md                      also write it as a note (the Obsidian vault)

Counts only: the store names no player. Today's numbers are part of a day, so return rates are only
given for days whose next day is in too.
"""
import argparse, datetime, glob, io, json, os, re, sys, urllib.error, urllib.parse, urllib.request

REPO = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
KEY = os.path.join(os.path.expanduser("~"), "Documents", "NewVolleyball", ".roblox_api_key")
UNIVERSE, STORE, SHARDS = 10773415799, "VRWatch_v1", 8
DAY_START = 10  # hours UTC (Watch.DayStart)
MIN_COHORT = 50  # players behind a return or quit rate before it's worth showing
GROUPS = ["reach", "reachNew", "back", "backNew", "time", "opens", "exit", "exitNew", "done", "quit", "forfeit", "chars"]


def days_back(n):
    today = (datetime.datetime.now(datetime.timezone.utc) - datetime.timedelta(hours=DAY_START)).date()
    return [(today - datetime.timedelta(days=i)).isoformat() for i in range(n)][::-1]


def cloud(n):
    key = open(KEY).read().strip()
    out = {}
    for day in days_back(n):
        for shard in range(1, SHARDS + 1):
            q = urllib.parse.urlencode({"datastoreName": STORE, "entryKey": "%s/%d" % (day, shard)})
            url = "https://apis.roblox.com/datastores/v1/universes/%d/standard-datastores/datastore/entries/entry?%s" % (UNIVERSE, q)
            try:
                with urllib.request.urlopen(urllib.request.Request(url, headers={"x-api-key": key}), timeout=30) as r:
                    out["%s/%d" % (day, shard)] = json.load(r)
            except urllib.error.HTTPError as e:
                if e.code == 404:
                    continue  # nothing stored there
                if e.code in (401, 403):
                    sys.exit("The API key can't read data stores yet (HTTP %d). Creator Hub > Open Cloud > the key > add "
                             "'universe-datastores' for this experience with 'objects: read', or use tools/watch_dump.luau in Studio." % e.code)
                raise
    return out


def by_day(entries):
    days = {}
    for key, doc in entries.items():
        d = days.setdefault(key.split("/")[0], {g: {} for g in GROUPS + ["n"]})
        for g in GROUPS + ["n"]:
            part = doc.get(g) or {}
            if isinstance(part, dict):  # (an empty Luau table arrives as [])
                for k, v in part.items():
                    d[g][k] = d[g].get(k, 0) + v
    return days


def known():
    """Every request and screen the game has, so one nobody touched shows up too."""
    keys = set()
    src = io.open(os.path.join(REPO, "src/shared/Watch.lua"), encoding="utf-8").read()
    names = src[src.index("local NAMES"):src.index("function Watch.request")]
    for k, v in re.findall(r'\["([\w.]+)"\] = "([^"]+)"', names):
        if not re.match(r"Profile\.hw|Lobby\.(halloween|colosseum)", k):  # (an event that's over)
            keys.add("do:" + v)
    for f in glob.glob(os.path.join(REPO, "src/client/Controllers/*.lua")):
        for name in re.findall(r'\b(?:page|modal)\("([A-Za-z]+)"', io.open(f, encoding="utf-8").read()):
            if not re.match(r"Halloween|Admin", name):
                keys.add("screen:" + name[0].upper() + name[1:])
    return keys


def label(key):
    return key.split(":", 1)[-1]


def report(days):
    if not days:
        return "Nothing stored yet. Counts start once the update is published and a server has been up for about 10 minutes."
    order = sorted(days)
    tot = {g: {} for g in GROUPS + ["n"]}
    for d in order:
        for g in tot:
            for k, v in days[d][g].items():
                tot[g][k] = tot[g].get(k, 0) + v
    players = tot["n"].get("players", 0) or 1
    new = tot["n"].get("playersNew", 0)
    # return rates: only days whose next day is complete
    base = {"all": 0, "new": 0, "allBack": 0, "newBack": 0}
    coh, coh_back = {}, {}
    today = days_back(1)[0]
    for d in order:
        nxt = (datetime.date.fromisoformat(d) + datetime.timedelta(days=1)).isoformat()
        if nxt not in days or nxt >= today:
            continue
        base["all"] += days[d]["n"].get("players", 0)
        base["new"] += days[d]["n"].get("playersNew", 0)
        base["allBack"] += days[nxt]["n"].get("returned", 0)
        base["newBack"] += days[nxt]["n"].get("returnedNew", 0)
        for k, v in days[d]["reach"].items():
            coh[k] = coh.get(k, 0) + v
        for k, v in days[nxt]["back"].items():
            coh_back[k] = coh_back.get(k, 0) + v

    def ret(k):
        return 100 * coh_back.get(k, 0) / coh[k] if coh.get(k, 0) >= MIN_COHORT else None

    def pct(x, of):
        return "%.0f%%" % (100 * x / of) if of else "-"

    out = ["# What players do: %s to %s" % (order[0], order[-1]), ""]
    out.append("- **Player-days:** %d (%d of them someone's first day)" % (players, new))
    if base["all"]:
        out.append("- **Back the next day:** %s of everyone, %s of new players" % (pct(base["allBack"], base["all"]), pct(base["newBack"], base["new"])))
    else:
        out.append("- **Back the next day:** needs two full days of data first")
    if players < 200:
        out.append("- **Careful:** under 200 player-days, so small differences here are mostly noise")

    def table(title, head, rows, note=None):
        out.extend(["", "## " + title] + ([note] if note else []) + [""])
        if not rows:
            out.append("Nothing yet.")
            return
        out.append("| " + " | ".join(head) + " |")
        out.append("|" + "---|" * len(head))
        out.extend("| " + " | ".join(str(c) for c in r) + " |" for r in rows)

    total_time = sum(v for k, v in tot["time"].items() if k.startswith("screen:") and k != "screen:Idle") or 1
    rows = []
    for k, v in sorted(tot["time"].items(), key=lambda x: -x[1]):
        if k.startswith("screen:"):
            r = tot["reach"].get(k, 0)
            rows.append([label(k), pct(v, total_time) if k != "screen:Idle" else "(away)", pct(r, players), "%.1f min" % (v / 60 / r) if r else "-"])
    table("Where the time goes", ["Screen", "Share of active time", "Players who saw it", "Time each"], rows[:20])

    rows = []
    for k, v in sorted(tot["opens"].items(), key=lambda x: -tot["reach"].get(x[0], 0)):
        if k.startswith("mode:") and not k.startswith("mode:Story "):
            ended = sum(tot[g].get(k, 0) for g in ("done", "quit", "forfeit"))
            r = tot["reach"].get(k, 0)
            rr = ret(k)
            rows.append([label(k), pct(r, players), "%.1f" % (v / r) if r else "-", pct(tot["quit"].get(k, 0), ended) if ended >= MIN_COHORT else "-", "%.0f%%" % rr if rr is not None else "-"])
    table("Modes", ["Mode", "Players who played it", "Matches each", "Quit before the end", "Back next day"], rows)

    rows = []
    for k in sorted((k for k in tot["opens"] if k.startswith("mode:Story ")), key=lambda k: [int(x) if x.isdigit() else x for x in re.split(r"[-\s]", label(k))[1:]] if re.match(r"mode:Story \d+-\d+$", k) else [999, 999]):
        ended = sum(tot[g].get(k, 0) for g in ("done", "quit", "forfeit"))
        rows.append([label(k), tot["reach"].get(k, 0), pct(tot["quit"].get(k, 0), ended) if ended >= MIN_COHORT else "-"])
    if rows:
        table("Story, stage by stage", ["Stage", "Players", "Quit before the end"], rows)

    feats = [k for k in tot["reach"] if k.startswith("do:")]
    feats.sort(key=lambda k: -tot["reach"][k])
    rows = []
    for k in feats[:20]:
        rr = ret(k)
        rows.append([label(k), pct(tot["reach"][k], players), "%.1f" % (tot["opens"].get(k, 0) / tot["reach"][k]), "%.0f%%" % rr if rr is not None else "-"])
    table("Most used", ["Feature", "Players who used it", "Times each", "Back next day"], rows)

    rows = []
    for k in sorted(known() | {k for k in tot["reach"] if k.startswith(("do:", "screen:"))}, key=lambda k: (tot["reach"].get(k, 0), k)):
        r = tot["reach"].get(k, 0)
        if r / players < 0.05:
            rows.append([label(k), "screen" if k.startswith("screen:") else "action", r, "%.1f%%" % (100 * r / players)])
    table("Ignored (under 5% of players)", ["What", "Kind", "Players", "Share"], rows,
          "Some are meant to be rare (S tickets, gifts). A feature can be ignored because it's hard to find, not because it's bad.")

    left, left_new = sum(tot["exit"].values()), sum(tot["exitNew"].values())
    rows = [[label(k), pct(v, left), pct(tot["exitNew"].get(k, 0), left_new)] for k, v in sorted(tot["exit"].items(), key=lambda x: -x[1])[:12]]
    table("The last thing before leaving", ["Where", "Everyone", "New players"], rows)

    starts = sum(tot["chars"].values())
    table("Characters played", ["Character", "Share of matches"], [[k, pct(v, starts)] for k, v in sorted(tot["chars"].items(), key=lambda x: -x[1])[:15]])

    out.extend(["", "\"Back next day\" shows what returning players had done, not what made them return: keen players try more of everything."])
    return "\n".join(out) + "\n"


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("dump", nargs="?")
    ap.add_argument("--cloud", action="store_true")
    ap.add_argument("--days", type=int, default=7)
    ap.add_argument("--note")
    a = ap.parse_args()
    if not a.cloud and not a.dump:
        ap.error("give a dump file or --cloud")
    text = report(by_day(cloud(a.days) if a.cloud else json.load(io.open(a.dump, encoding="utf-8"))))
    sys.stdout.reconfigure(encoding="utf-8")
    print(text)
    if a.note:
        with io.open(a.note, "w", encoding="utf-8", newline="\n") as f:
            f.write(text)


if __name__ == "__main__":
    main()
