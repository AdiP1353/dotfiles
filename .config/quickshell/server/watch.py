#!/usr/bin/env python3
"""Behind the "server" window (qs -c server): watches the home server.

  watch.py watch          the background service (rice-server.service)
  watch.py connect        fetch the ntfy topic of the phone alerts from the server, so
                          the same messages (requests, downloads, logins) come here too
  watch.py refresh        ask the service to check again now
  watch.py open           open the window, or go to it if it is open
  watch.py run "<words>"  run a tank command in this terminal, then wait for enter

Everything about the server comes from the `tank` command (~/home-server/tank), used
as a module: this file knows no addresses, names or passwords of its own. The checks
only read. Results go to ~/.local/state/rice/server:

  status.json   what the window shows
  events.json   the last messages of the phone alerts
  memory.json   which problems and updates you were already told about
  marks/        the pictures on the notifications
  posters/      the posters of requested films and series, at most 60
  topic         the ntfy topic (works as a password: mode 600, never in dotfiles)
"""
import calendar, fcntl, html, io, importlib.machinery, importlib.util, json, os, re, shlex, signal, subprocess, sys, threading, time
import urllib.parse, urllib.request

TANK = os.environ.get("TANK", os.path.expanduser("~/home-server/tank"))
STATE = os.path.join(os.environ.get("XDG_STATE_HOME") or os.path.expanduser("~/.local/state"), "rice/server")
NTFY = os.environ.get("RICE_SERVER_NTFY", "https://ntfy.sh")
EVERY, SOON = 120, 30          # seconds between checks; sooner while something looks wrong
CONFIRM = 60                   # a problem must last this long before you are told
SHOW = 15                      # a normal notification stays this long; an urgent one until you close it
KEEP = 60                      # messages kept for the window
POSTERS = "https://image.tmdb.org/t/p/"       # the only place a poster may come from
FETCH = 8                      # seconds for one poster
RETRY_UPDATES = 30 * 60        # after an update check that did not work


def path(name):
    return os.path.join(STATE, name)


def load(name, default):
    try:
        with open(path(name)) as f:
            return json.load(f)
    except (OSError, ValueError):
        return default


def save(name, value, text=False):
    os.makedirs(STATE, mode=0o700, exist_ok=True)
    tmp = f"{path(name)}.{threading.get_ident()}.tmp"
    with open(os.open(tmp, os.O_WRONLY | os.O_CREAT | os.O_TRUNC, 0o600), "w") as f:
        f.write(value) if text else json.dump(value, f)
    os.replace(tmp, path(name))


def log(*words):
    print(*words, flush=True)


def load_tank():
    """Loaded again for every check, so a changed tank is used at once."""
    loader = importlib.machinery.SourceFileLoader("tank", TANK)
    sys.dont_write_bytecode = True
    t = importlib.util.module_from_spec(importlib.util.spec_from_loader("tank", loader))
    loader.exec_module(t)
    # no terminal here: never ask anything, and give up on a connection that went silent
    t.SSH[1:1] = ["-o", "BatchMode=yes", "-o", "ServerAliveInterval=10", "-o", "ServerAliveCountMax=3"]
    return t


# ---- notifications ----

def open_window():
    here = os.path.dirname(os.path.abspath(__file__))
    subprocess.run([sys.executable, os.path.join(here, "watch.py"), "open"])


def notify(title, body="", urgent=False, picture=None, tone="info"):
    """Clicking it opens the window. The text can come from outside, so it is never markup.
    tone: the colour of the server mark on it (see mark).
    picture: a slow function that returns a poster file or None. The notification never waits
    for it: a picture that is late is added to the notification that is already there."""
    safe = html.escape(body, quote=False).replace("\\", "\\\\")       # notify-send reads \\n and the like in the body

    def send(icon, instead=""):
        # urgent ones stay until they are closed
        return subprocess.Popen(["notify-send", "-a", "home server", "-u", "critical" if urgent else "normal", "-t", "0" if urgent else str(SHOW * 1000),
                                 *(["-r", instead] if instead else []), *(["-i", icon] if icon else []), "-p", "-A", "default=open", "--", title, safe],
                                stdout=subprocess.PIPE, stderr=subprocess.DEVNULL, text=True)

    def show():
        found, ready, plain = [], threading.Event(), mark(tone)

        def look():
            try:
                file = picture()
                found.append(file and with_mark(file, tone))
            except Exception as e:
                log(f"picture: {type(e).__name__}")
            ready.set()
        if picture:
            threading.Thread(target=look, daemon=True).start()
            ready.wait(0.3)
        for _ in range(24):              # right after login nothing may be there yet to show it
            icon = found[0] if found else None
            first = p = send(icon or plain)
            number = p.stdout.readline().strip()          # its id; then notify-send waits for a click
            if number:
                break
            p.wait()
            time.sleep(5)
        else:
            return log("could not show:", title)
        if picture and not icon:
            ready.wait(FETCH + 5)
            if found and found[0] and first.poll() is None:            # still on the screen
                p = send(found[0], number)
                if p.stdout.readline().strip():
                    first.kill()                          # the new one gets the click now
                    first.wait()
                else:
                    p = first
        if p.stdout.read().strip() == "default":
            open_window()
        p.wait()
    log("notify:", title)
    threading.Thread(target=show, daemon=True).start()


# ---- pictures: the server mark and film posters ----

FIXED = {"good": "#9fb98a", "warn": "#cdb98a", "info": "#8fbcb6"}      # as in Tones.qml; "bad" is the palette's error
K, SLOT = 4, 45                          # noctalia's picture is 45 px square, drawn here at 4x


def palette(role, otherwise):
    try:
        with open(os.path.expanduser("~/.local/state/rice/colors.json")) as f:
            return json.load(f)[role]
    except (OSError, ValueError, KeyError, TypeError):
        return otherwise


def keep(image, folder, name, **how):
    """Saves an image in the state folder, with at most KEEP in each folder. Returns its path."""
    folder = path(folder)
    os.makedirs(folder, mode=0o700, exist_ok=True)
    file = os.path.join(folder, name)
    tmp = f"{file}.{threading.get_ident()}.tmp"
    image.save(tmp, **how)
    os.replace(tmp, file)
    try:
        for f in sorted(os.scandir(folder), key=lambda f: f.stat().st_mtime)[:-KEEP]:
            os.remove(f)
    except FileNotFoundError:            # another thread was first
        pass
    return file


def boxes(image, *rows):
    from PIL import ImageDraw
    d = ImageDraw.Draw(image)
    for x, y, x2, y2, fill in rows:
        d.rectangle((x * K, y * K, x2 * K - 1, y2 * K - 1), fill=fill)


def mark(tone):
    """The picture on every server notification: two server units, all in the tone."""
    try:
        from PIL import Image            # python-pillow
        c, none = FIXED.get(tone) or palette("error", "#ffb4ab"), (0, 0, 0, 0)
        image = Image.new("RGBA", (SLOT * K, SLOT * K), none)
        for y in (7, 24):
            boxes(image, (5, y, 40, y + 14, c), (7, y + 2, 38, y + 12, none), (10, y + 5, 14, y + 9, c), (24, y + 6, 35, y + 8, c))
        return keep(image, "marks", f"server-{tone}-{c.strip('#')}.png", format="PNG")
    except Exception as e:
        log(f"mark: {type(e).__name__}")
        return "network-server"          # the icon theme's


def with_mark(file, tone):
    """The poster cropped to the square (a quarter from the top: faces, not credits), with a
    small server mark in the corner, so it is not taken for an album cover."""
    from PIL import Image
    c = FIXED.get(tone) or palette("error", "#ffb4ab")
    with Image.open(file) as image:
        w, h = image.size
        side = min(w, h)
        x, y = (w - side) // 2, (h - side) // 4
        image = image.convert("RGB").crop((x, y, x + side, y + side)).resize((SLOT * K, SLOT * K), Image.LANCZOS)
    boxes(image, (29, 31, 45, 45, palette("surface", "#121318")), (32, 34, 45, 38, c), (32, 41, 45, 45, c))
    return keep(image, "marks", f"{os.path.basename(file)[:-4]}-{tone}.png", format="PNG")



class NoRedirect(urllib.request.HTTPRedirectHandler):
    def redirect_request(self, *_):
        return None


def poster(url):
    """The poster of a request as a local file, or None. The address comes from outside: only a
    plain file name on the poster site is used, and what comes back must be a picture."""
    m = re.fullmatch(re.escape(POSTERS) + r"\w+/(\w+)\.(jpg|jpeg|png)", url, re.ASCII)
    if not m:
        return None
    file = os.path.join(path("posters"), m[1][:80] + ".jpg")
    if os.path.exists(file):
        os.utime(file)
        return file
    from PIL import Image                # without python-pillow there are just no posters
    end, data = time.monotonic() + FETCH, b""
    with urllib.request.build_opener(NoRedirect).open(f"{POSTERS}w342/{m[1]}.{m[2]}", timeout=FETCH / 2) as r:
        while part := r.read1(65536):
            data += part
            if len(data) > 1_000_000 or time.monotonic() > end:
                raise ValueError("too big or too slow")
    with Image.open(io.BytesIO(data), formats=("JPEG", "PNG")) as image:
        if image.width * image.height > 4_000_000:
            raise ValueError("too large")
        image = image.convert("RGB")     # drawn again, so nothing else in the file is kept
        image.thumbnail((342, 513))
        return keep(image, "posters", os.path.basename(file), format="JPEG", quality=88)


# ---- the state of the server ----

def link():
    """Why the server cannot be asked from here, or "" when it should answer."""
    if not subprocess.run(["ip", "route", "show", "default"], capture_output=True, text=True).stdout.strip():
        return "offline"
    try:
        r = subprocess.run(["tailscale", "status", "--json"], capture_output=True, text=True, timeout=10)
        return "" if json.loads(r.stdout)["BackendState"] == "Running" else "no tailscale"
    except (OSError, ValueError, KeyError, subprocess.TimeoutExpired):
        return ""


def share(d):
    return d["used"] / d["total"] if d and d["total"] else 0


def describe_host(t, h):
    problems, machines, disks, backups = {}, [], [], []
    for g in h["guests"]:
        word, ok = g["state"], g["state"] == "running"
        if ok and g["service_ok"] is False:
            word, ok = "service stopped", False
        if not ok:
            problems[f"host:machine {g['name']}"] = {"text": f"{g['name']}: {word}", "logs": g["name"] if g["name"] in t.GUESTS else ""}
        machines.append({"name": g["name"], "ok": ok, "word": word, "memory": share(g["memory"])})
    for name, d in h["disks"].items():
        full = share(d) >= t.FULL
        disks.append({"name": name.lower(), "ok": bool(d) and not full, "share": share(d), "total": t.size(d["total"]) if d else ""})
        if not d:
            problems[f"host:disk {name}"] = {"text": f"{name.lower()} is not mounted", "logs": ""}
        elif full:
            problems[f"host:disk {name}"] = {"text": f"{name.lower()} is almost full", "logs": ""}
    jobs = [("photos and files", h["backups"].get("photos")), ("proxmox settings", h["backups"].get("settings")),
            ("google copy", h["backups"].get("google"))]
    if h["guests"]:
        oldest = min(g["backup"] for g in h["guests"])
        jobs.insert(2, ("machines", {"time": oldest, "ok": bool(oldest), "running": False}))
    for name, b in jobs:
        if not b:
            continue
        late = h["now"] - b["time"] > t.LATE
        ok = b["running"] or b["ok"] and not late
        backups.append({"name": name, "ok": ok, "time": b["time"], "running": b["running"], "failed": bool(b["time"]) and not b["ok"]})
        if not ok:
            problems[f"host:backup {name}"] = {"text": f"backup of {name} " + ("is late" if b["ok"] else "failed" if b["time"] else "was never made"), "logs": "backup"}
    for unit in h["failed"]:
        problems[f"host:unit {unit}"] = {"text": f"proxmox: {unit} failed", "logs": "proxmox"}
    server = {"uptime": h["uptime"], "cpu": h["load"] / h["cpus"], "memory": share(h["memory"]), "restart": h["restart"]}
    return problems, {"server": server, "machines": machines, "disks": disks, "backups": backups}


def describe_vm(t, v):
    problems, apps = {}, {}
    for c in v["containers"]:
        word, ok = t.container_state(c)
        since = 0
        if c["state"] == "running":
            since = calendar.timegm(time.strptime(c["started"][:19], "%Y-%m-%dT%H:%M:%S"))
        apps.setdefault(c["app"], []).append({"name": c["name"], "ok": ok, "word": word, "since": since})
        if not ok:
            problems[f"vm:app {c['name']}"] = {"text": f"{c['name']}: {word}", "logs": c["name"]}
    for name in v["stacks"]:
        apps.setdefault(name, [])
    if share(v["disk"]) >= t.FULL:
        problems["vm:disk"] = {"text": "the docker vm's disk is almost full", "logs": ""}
    if not v["data"]:
        problems["vm:data"] = {"text": "the docker vm does not see the 1 tb drive", "logs": ""}
    for unit in v["failed"]:
        problems[f"vm:unit {unit}"] = {"text": f"docker vm: {unit} failed", "logs": ""}
    disk = {"name": "docker vm", "ok": share(v["disk"]) < t.FULL, "share": share(v["disk"]), "total": t.size(v["disk"]["total"])}
    return problems, {"apps": [{"name": n, "parts": p} for n, p in sorted(apps.items())], "vm_disk": disk, "vm_restart": v["restart"]}


def describe_updates(t, saved):
    """The waiting updates, and which tank command installs each."""
    v, h, rows = saved["v"], saved["h"], []
    for i in v["images"]:
        if i["result"] != "available":
            continue
        if not i["managed"]:
            rows.append({"name": i["name"], "what": "new version, by hand", "how": ""})
        elif i["failed"] or i["state"] != "running":
            rows.append({"name": i["name"], "what": "failed before" if i["failed"] else "stopped now", "how": f"update {i['name']}"})
        else:
            rows.append({"name": i["name"], "what": f"new version, now {i['version']}", "how": "update all"})
    for name, u in h.items():
        if name != "proxmox" and t.describe(u):
            rows.append({"name": name, "what": t.describe(u), "how": "update all"})
    if v["packages"]:
        rows.append({"name": "ubuntu (docker vm)", "what": f"{v['packages']} package{'' if v['packages'] == 1 else 's'}", "how": "safe update all"})
    if t.describe(h["proxmox"]):
        refused = h["proxmox"].get("refused")
        rows.append({"name": "proxmox", "what": refused or t.describe(h["proxmox"]), "how": "" if refused else "safe update all"})
    unknown = [i["name"] for i in v["images"] if i["result"] == "unknown"] + [n for n, u in h.items() if not u["complete"]]
    return {"checked": saved["time"], "rows": rows, "unknown": unknown}


def commands(t):
    """The commands in tank's own help text, so this list never goes out of date."""
    found = []
    for line in (t.__doc__ or "").splitlines():
        m = re.match(r"  tank(?: (\S.*?))?\s{2,}(\S.*)$", line)
        if m:
            found.append({"words": m[1] or "", "about": m[2]})
        elif found and re.match(r"\s{20,}\S", line):
            found[-1]["about"] += " " + line.strip()
    return [c for c in found if c["words"]]


def in_words(e):
    """An error of the check itself, for the window. The details are in the service's log."""
    if isinstance(e, FileNotFoundError) and e.filename == TANK:
        return "the tank command is not in its folder"
    if isinstance(e, subprocess.TimeoutExpired):
        return "the check took too long"
    return "the check itself went wrong: journalctl --user -u rice-server"


class Watcher:
    def __init__(self):
        self.wake = threading.Event()
        self.memory = load("memory.json", {})
        self.told = self.memory.get("problems", {})      # key -> text: you know about these
        self.seen = {}                                   # key -> when it was first seen (not told yet)
        self.status = load("status.json", {})
        self.checking_updates = False
        self.next_updates = 0
        self.lock = threading.Lock()

    def remember(self):
        save("memory.json", {**self.memory, "problems": self.told})

    def publish(self, **changes):
        with self.lock:
            self.status.update(changes)
            save("status.json", self.status)

    # -- problems: told once when they last, and once when they are over --
    def compare(self, now, answered):
        """now: the current problems. answered: the sources ("host", "vm", "link") that could be asked."""
        new = []
        for key, p in now.items():
            if key not in self.told:
                first = self.seen.setdefault(key, time.monotonic())
                if time.monotonic() - first >= CONFIRM:
                    new.append((key, p["text"]))
        self.seen = {k: v for k, v in self.seen.items() if k in now}
        over = [k for k in self.told if k not in now and k.split(":")[0] in answered]
        if new:
            notify("server: problem" if len(new) == 1 else f"server: {len(new)} problems", "\n".join(x for _, x in new[:6]), urgent=True, tone="bad")
            self.told.update(new)
        if over:
            notify("server: fixed", "\n".join(self.told.pop(k) for k in over[:]), tone="good")
        if new or over:
            self.remember()
        return any(k not in self.told for k in now)

    def check(self):
        t = load_tank()
        v, h = t.both(lambda: t.vm("status"), lambda: t.host("status"))
        failed = [x for x in (v, h) if isinstance(x, BaseException)]
        why, problems, answered, shown = "", {}, set(), {}
        if len(failed) == 2:
            why = link() or "no answer"
        if why in ("offline", "no tailscale"):
            # nothing is known about the server, so nothing is said about it
            self.seen = {}
            self.publish(link=why, tried=time.time())
            return False
        for name, answer, describe in (("host", h, describe_host), ("vm", v, describe_vm)):
            if isinstance(answer, BaseException):
                if len(failed) == 1:
                    who = "the docker vm" if name == "vm" else "proxmox"
                    problems[f"link:{name}"] = {"text": f"{who} does not answer" if "no connection" in str(answer) else f"{who}: {answer}", "logs": ""}
                continue
            found, part = describe(t, answer)
            problems.update(found)
            shown.update(part)
            answered.add(name)
        if len(failed) == 2:
            problems = {"link:server": {"text": "the server does not answer", "logs": ""}}
        else:
            answered.add("link")         # with no answer at all, one half is not "fixed" either
        # when each half last answered: the window greys out the one that is silent
        seen = {**self.status.get("seen", {}), **{name: time.time() for name in answered & {"host", "vm"}}}
        silent = next((n for n in ("host", "vm") if n not in answered), "") if len(failed) == 1 else ""
        self.publish(link=why, seen=seen, silent=silent, tried=time.time(), problems=list(problems.values()), commands=commands(t), **shown,
                     **({"checked": time.time()} if answered & {"host", "vm"} else {}))
        if not failed:
            self.updates(t, v, h)
        return self.compare(problems, answered)

    # -- updates: tank keeps its answer for 6 hours, or until something is installed --
    def updates(self, t, v, h):
        now = t.installed(v, h)
        saved = t.saved_updates(now)
        if saved:
            self.show_updates(t, saved)
        elif not self.checking_updates and time.monotonic() >= self.next_updates:
            self.checking_updates = True
            self.publish(checking=True)
            threading.Thread(target=self.look_for_updates, args=(t, now), daemon=True).start()

    def look_for_updates(self, t, now):
        try:
            v, h = t.check_updates(now)
            bad = [str(x) for x in (v, h) if isinstance(x, BaseException)]
            if bad:
                log("update check:", *bad)
            else:
                self.show_updates(t, {"time": time.time(), "v": v, "h": h})
        except Exception as e:
            log(f"update check: {type(e).__name__}: {e}")
        finally:
            self.next_updates = time.monotonic() + RETRY_UPDATES
            self.checking_updates = False
            self.publish(checking=False)

    def show_updates(self, t, saved):
        found = describe_updates(t, saved)
        self.publish(updates=found)
        names = {r["name"]: r["what"] for r in found["rows"]}
        before = self.memory.get("updates", {})
        if names != before:
            new = [n for n in names if names[n] != before.get(n)]
            self.memory["updates"] = names
            self.remember()
            if new:
                notify(f"server: {len(names)} update{'' if len(names) == 1 else 's'} waiting", ", ".join(new), tone="warn")

    def run(self):
        while True:
            soon = True
            try:
                soon = self.check()
                self.publish(error="")
            except Exception as e:           # tank missing or changed: say so in the window, keep going
                log(f"check: {type(e).__name__}: {e}")
                self.publish(error=in_words(e), tried=time.time())
            self.wake.wait(SOON if soon else EVERY)
            self.wake.clear()


# ---- the phone alerts ----

ARR = {"Movie Grabbed": ("download started", "info"), "Episode Grabbed": ("download started", "info"),
       "Movie Downloaded": ("ready to watch", "good"), "Episode Downloaded": ("ready to watch", "good"),
       "Import Complete": ("ready to watch", "good"), "Movie Upgraded": ("better version ready", "good"),
       "Manual Interaction": ("download stuck", "warn")}
SEERR = {"Automatically Approved": ("request approved", "info"), "Approved": ("request approved", "info"),
         "Declined": ("request declined", "warn"), "Failed": ("request failed", "bad"), "Now Available": ("ready to watch", "good")}


def readable(title, text, urgent):
    """What a phone alert says, made clear for a small box: what happened, how it looks (tone), which
    film or series it is about ("" for none), the lines of the notification, and the text for the window."""
    app, _, event = title.partition(" - ")
    if app in ("Radarr", "Sonarr") and event in ARR:
        m = re.fullmatch(r"(.+) \[([^\]]*)\](?: https?://\S+)?", text.strip())       # "Dune (2021) [Bluray-1080p] https://..."
        name, rest = (m[1], f"{m[2]}, from {app.lower()}") if m else ("", text)
        return *ARR[event], name, [rest], rest
    lines = [x for x in text.splitlines() if x.strip()]
    facts = {m[1].lower(): plain(m[2]) for x in lines if (m := re.match(r"\*\*(.+?):\*\* *(.*)", x))}
    story = [plain(x) for x in lines if not re.match(r"\*\*.+?:\*\*", x)]
    if m := re.fullmatch(r"(?:New )?(?:4K )?(Movie|Series)(?: Request)?(?: (.+?))?(?: - (.+))", title):
        what, tone = SEERR.get(m[2], ("request", "info")) if m[2] else ("film requested" if m[1] == "Movie" else "series requested", "info")
        by = [f"asked by {facts['requested by']}"] if facts.get("requested by") else []
        return what, tone, m[3], by, "\n".join(by + story)
    if m := re.fullmatch(r"New .*Issue.*? - (.+)", title):
        by = [f"reported by {facts['reported by']}"] if facts.get("reported by") else []
        return "problem reported", "warn", m[1], by + story, "\n".join(by + story)
    tone = "bad" if urgent else "info"
    if m := re.fullmatch(r"(Failed login|New sign-in): (.+)", title):
        return m[1].lower(), "bad" if m[1] == "Failed login" else tone, m[2], [text], text
    return re.sub(r"^(Host|Photos)\b", lambda m: m[0].lower(), title), tone, "", [text], text


def plain(line):
    return re.sub(r"\\([^\w\s]|_)", r"\1", line.replace("**", "")).strip()


def same(a, b):
    """The same film or series? Sonarr adds the episode, and may leave out the year that Seerr has."""
    a, b = (re.sub(r" - (\d+x\d+|Season \d+|\d{4}-\d\d-\d\d)\b.*", "", x).strip().lower() for x in (a, b))
    year = r" \(\d{4}\)$"
    if bool(re.search(year, a)) != bool(re.search(year, b)):
        a, b = re.sub(year, "", a), re.sub(year, "", b)
    return a != "" and a == b


class Alerts:
    """Follows the ntfy topic that the phone follows too."""
    def __init__(self):
        self.events = load("events.json", None)
        self.first = self.events is None
        self.events = self.events or []
        self.lock = threading.Lock()

    def take(self, raw):
        m = json.loads(raw)
        if m.get("event") != "message" or any(e["id"] == m["id"] for e in self.events):
            return None
        urgent = m.get("priority", 3) >= 4
        what, tone, name, lines, text = readable(str(m.get("title") or "message"), str(m.get("message") or ""), urgent)
        e = {"id": m["id"], "time": m["time"], "title": f"{what}: {name}" if name else what, "text": text, "urgent": urgent, "tone": tone}
        address = str((m.get("attachment") or {}).get("url") or "")
        with self.lock:
            self.events = sorted([*self.events, e], key=lambda x: x["time"])[-KEEP:]
        return e, {"title": f"server: {what}", "body": "\n".join([name] * bool(name) + lines), "urgent": urgent, "tone": tone,
                   "picture": (lambda: self.add_poster(e, name, address)) if name else None}

    def store(self):
        with self.lock:
            save("events.json", self.events)

    def add_poster(self, e, name, address):
        """The poster that came with it, else the one of an earlier message about the same film or series."""
        file = poster(address) if address else None
        if not file:
            with self.lock:
                known = [x["image"] for x in self.events if x.get("image") and same(name, x["title"].partition(": ")[2])]
            file = next((x for x in reversed(known) if os.path.exists(x)), None)
        if file:
            with self.lock:
                e["image"] = file
                save("events.json", self.events)
        return file

    def request(self, topic, **query):
        url = f"{NTFY}/{topic}/json?" + urllib.parse.urlencode(query)
        return urllib.request.urlopen(urllib.request.Request(url, headers={"User-Agent": "rice-server"}), timeout=75)

    def follow(self, topic):
        since = self.events[-1]["time"] if self.events else "all"
        with self.request(topic, poll=1, since=since) as r:            # what came while this laptop was off
            missed = [x for x in map(self.take, r.read().splitlines()) if x]
        self.store()
        quiet = self.first or len(missed) > 3
        if quiet:                                                      # the window still shows the posters
            threading.Thread(target=self.fetch_all, args=([n["picture"] for _, n in missed if n["picture"]],), daemon=True).start()
        if self.first:                                                 # just connected: old news
            self.first = False
        elif quiet:
            notify(f"server: {len(missed)} messages while you were away", "\n".join(e["title"] for e, _ in missed[:-4:-1]),
                   urgent=any(e["urgent"] for e, _ in missed), tone="bad" if any(e["urgent"] for e, _ in missed) else "info")        # the newest three: more do not fit
        else:
            for _, n in missed:
                notify(**n)
        since = self.events[-1]["time"] if self.events else "all"
        with self.request(topic, since=since) as r:                    # stays open; a keepalive comes every 45 s
            for line in r:
                new = self.take(line)
                if new:
                    self.store()
                    notify(**new[1])

    def fetch_all(self, pictures):
        for picture in pictures:
            try:
                picture()
            except Exception as e:
                log(f"picture: {type(e).__name__}")

    def run(self):
        wait = 5
        while True:
            try:
                with open(path("topic")) as f:
                    topic = f.read().strip()
            except OSError:
                time.sleep(5)
                continue
            started = time.monotonic()
            try:
                self.follow(topic)
            except Exception as e:                                      # the address holds the topic: log only the kind
                log(f"alerts: {type(e).__name__}")
            wait = 5 if time.monotonic() - started > 60 else min(wait * 2, 60)
            time.sleep(wait)


# ---- commands ----

def watch():
    os.makedirs(STATE, mode=0o700, exist_ok=True)
    only = open(path("lock"), "w")
    try:
        fcntl.flock(only, fcntl.LOCK_EX | fcntl.LOCK_NB)
    except OSError:
        sys.exit("already running")
    w = Watcher()
    w.publish(checking=False)
    signal.signal(signal.SIGUSR1, lambda *_: w.wake.set())
    threading.Thread(target=Alerts().run, daemon=True).start()
    w.run()


def refresh():
    return subprocess.run(["systemctl", "--user", "kill", "-s", "USR1", "--kill-whom=main", "rice-server.service"]).returncode


def connect():
    t = load_tank()
    r = subprocess.run([*t.SSH, t.HOST, "cat /etc/server-alerts.json"], capture_output=True, text=True, stdin=subprocess.DEVNULL, timeout=60)
    try:
        topic = json.loads(r.stdout)["topic"]
    except (ValueError, KeyError):
        sys.exit("could not read the address of the phone alerts from the server")
    if not re.fullmatch(r"[\w-]{1,64}", topic):
        sys.exit("the address of the phone alerts on the server looks wrong")
    save("topic", topic, text=True)
    print("connected")


def open_():
    clients = subprocess.run(["hyprctl", "clients", "-j"], capture_output=True, text=True).stdout
    w = next((c for c in json.loads(clients or "[]") if c.get("initialTitle") == "home server"), None)
    if w:
        subprocess.run(["hyprctl", "dispatch", f'hl.dsp.focus({{ window = "address:{w["address"]}" }})'], capture_output=True)
    else:
        # its own unit, so it does not end with the service that opened it
        subprocess.run(["systemd-run", "--user", "--quiet", "--collect", "--slice=app-graphical.slice", "qs", "-c", "server"])


def run(words):
    try:
        args = shlex.split(words)
    except ValueError as e:
        print(f"tank {words}\n{e}")
        args = None
    if args is not None:
        if args[:1] == ["tank"]:
            args = args[1:]
        print(f"\033[2mtank {shlex.join(args)}\033[0m\n", flush=True)
        try:
            subprocess.run([TANK, *args])
        except KeyboardInterrupt:
            pass
        refresh()
    try:
        input("\npress enter to close ")
    except (EOFError, KeyboardInterrupt):
        pass


if __name__ == "__main__":
    what = sys.argv[1:] or [""]
    if what[0] == "run" and len(what) == 2:
        run(what[1])
    elif len(what) == 1 and what[0] in ("watch", "refresh", "connect", "open"):
        sys.exit({"watch": watch, "refresh": refresh, "connect": connect, "open": open_}[what[0]]())
    else:
        sys.exit(__doc__)
