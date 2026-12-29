#!/usr/bin/env python3
"""#711 Gate T-6 rehearsal: play docs/playtest-protocol.md on an EXPORTED Linux kit by input only.

Input: every click, wheel turn and key press goes through the X server (XTEST, xinput.py), so the
game receives what a mouse and keyboard send. There is no teleport, debug key or state edit.
Eyes: state_probe.gd, a read-only extra autoload loaded through an override.cfg beside a COPY of
the kit; it says where things are in the window. The executable and .pck are unchanged.

  python3 rehearse.py --kit <kit dir> --work <scratch dir> --out <evidence dir> [--stop-after STEP]

A script's minutes are not a person's: it does not read, think, or get lost. See the README.
"""
import argparse
import json
import math
import os
import random
import shutil
import socket
import subprocess
import sys
import time

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from xinput import XInput  # noqa: E402

HERE = os.path.dirname(os.path.abspath(__file__))
SIZE = (1280, 720)


class Stuck(Exception):
    """The path cannot go on by input. The message is the finding."""


class Run:
    def __init__(self, args):
        self.args = args
        self.port = random.randint(20000, 40000)
        self.display = ":%d" % args.display
        self.procs = []
        self.steps = []
        self.shots = 0
        self.t0 = time.time()
        self.seen = {}
        os.makedirs(os.path.join(args.out, "frames"), exist_ok=True)
        self.log_file = open(os.path.join(args.out, "run.log"), "w")
        self.sock = None

    # --- process and probe --------------------------------------------------------------------
    def start(self):
        work = self.args.work
        play = os.path.join(work, "play")
        data = os.path.join(work, "data")
        for path in (play, data):
            shutil.rmtree(path, ignore_errors=True)
            os.makedirs(path)
        for name in ("SoulMeter.x86_64", "SoulMeter.pck"):
            os.link(os.path.join(self.args.kit, name), os.path.join(play, name))
        shutil.copy(os.path.join(HERE, "state_probe.gd"), os.path.join(play, "state_probe.gd"))
        with open(os.path.join(play, "override.cfg"), "w") as cfg:
            cfg.write('[autoload]\n\nT6StateProbe="*%s"\n' % os.path.join(play, "state_probe.gd"))
        self.procs.append(subprocess.Popen(
            ["Xvfb", self.display, "-screen", "0", "%dx%dx24" % SIZE, "-nolisten", "tcp"],
            stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL))
        time.sleep(2)
        env = dict(os.environ, DISPLAY=self.display, XDG_DATA_HOME=data,
                   SOUL_METER_T6_PROBE_PORT=str(self.port))
        env.pop("WAYLAND_DISPLAY", None)
        game_log = open(os.path.join(work, "game.log"), "w")
        self.t0 = time.time()
        self.procs.append(subprocess.Popen(
            [os.path.join(play, "SoulMeter.x86_64")], cwd=play, env=env,
            stdout=game_log, stderr=subprocess.STDOUT))
        deadline = time.time() + 120
        while time.time() < deadline:
            try:
                self.sock = socket.create_connection(("127.0.0.1", self.port), timeout=60)
                break
            except OSError:
                if self.procs[-1].poll() is not None:
                    raise Stuck("the game exited at launch; see game.log")
                time.sleep(0.5)
        if self.sock is None:
            raise Stuck("the probe never answered; see game.log")
        self.reader = self.sock.makefile("r")
        self.x = XInput(self.display)

    def stop(self):
        for proc in reversed(self.procs):
            if proc.poll() is None:
                proc.terminate()
                try:
                    proc.wait(15)
                except subprocess.TimeoutExpired:
                    proc.kill()

    def ask(self, q, **more):
        if self.procs[-1].poll() is not None:
            raise Stuck("the game process ended (exit %s)" % self.procs[-1].returncode)
        asked = time.time()
        self.sock.sendall((json.dumps(dict(q=q, **more)) + "\n").encode())
        line = self.reader.readline()
        if time.time() - asked > 1.0:
            self.note("(slow answer: %s %s took %.1f s)" % (q, more, time.time() - asked))
        if not line:
            raise Stuck("the game stopped answering")
        return json.loads(line)

    # --- evidence -----------------------------------------------------------------------------
    def note(self, text):
        line = "%7.1fs  %s" % (time.time() - self.t0, text)
        print(line, flush=True)
        self.log_file.write(line + "\n")
        self.log_file.flush()

    def shoot(self, label):
        self.shots += 1
        name = "%02d-%s.jpg" % (self.shots, label)
        subprocess.run(
            ["ffmpeg", "-loglevel", "error", "-y", "-f", "x11grab", "-draw_mouse", "0",
             "-video_size", "%dx%d" % SIZE, "-i", self.display, "-frames:v", "1", "-q:v", "4",
             os.path.join(self.args.out, "frames", name)], check=False)
        self.note("frame %s" % name)

    def item(self, number, text):
        if number not in self.seen:
            self.seen[number] = text
            self.note("ITEM %d SEEN: %s" % (number, text))

    # --- waiting ------------------------------------------------------------------------------
    def wait(self, check, seconds, why, poll=0.15):
        deadline = time.time() + seconds
        while time.time() < deadline:
            value = check()
            if value:
                return value
            time.sleep(poll)
        self.shoot("stuck")
        state = self.ask("state")
        raise Stuck("%s (scene %s, screens %s, chart %s)" % (
            why, state["scene"], state["screens"], state["chart"]))

    def state(self):
        return self.ask("state")

    def arrive(self, scene, seconds=90):
        self.wait(lambda: (lambda s: s["scene"] == scene and not s["loading"]
                           and "Loading" not in s["chart"])(self.state()),
                  seconds, "never arrived in %s" % scene)
        time.sleep(1.2)
        self.note("arrived in %s" % scene)

    # --- the mouse on UI ----------------------------------------------------------------------
    def controls(self):
        return self.ask("ui")["controls"]

    def find(self, text=None, name=None, enabled=True, prefix=False):
        for row in self.controls():
            if enabled and row["disabled"]:
                continue
            if name is not None and not (row["name"] == name or prefix and row["name"].startswith(name)):
                continue
            if text is not None and text.lower() not in row["text"].lower():
                continue
            return row
        return None

    def need(self, seconds=15, **which):
        return self.wait(lambda: self.find(**which), seconds, "no control %s on screen" % which)

    def reveal(self, row):
        """Turns the wheel over a scrolling list until the control shows, as a player does."""
        for _ in range(60):
            left, top, width, height = row["rect"]
            want = 8 if not row["scroll"] else min(14, row["scroll"][3] * 0.5)
            if width > 6 and height >= want:
                return row
            if not row["scroll"]:
                raise Stuck("%s is off screen and nothing scrolls to it" % row["name"])
            sx, sy, sw, sh, center = row["scroll"]
            self.x.wheel(sx + sw / 2, sy + sh / 2, down=center > sy + sh / 2)
            time.sleep(0.15)
            again = [r for r in self.controls() if r["path"] == row["path"]]
            if not again:
                raise Stuck("%s went away while scrolling" % row["name"])
            row = again[0]
        raise Stuck("the wheel never brought %s into view" % row["name"])

    def press(self, row, settle=0.35):
        row = self.reveal(row)
        left, top, width, height = row["rect"]
        px, py = left + width / 2, top + height / 2
        self.x.move(px - 3, py - 1)
        time.sleep(0.05)
        self.x.move(px, py)
        time.sleep(0.12)
        hovered = self.ask("hover")["control"]
        if not (hovered.startswith(row["path"]) or row["path"].startswith(hovered) and hovered):
            self.note("mouse over %s, wanted %s" % (hovered or "nothing", row["path"]))
        self.x.click(px, py)
        time.sleep(settle)

    def click_text(self, text, seconds=15, **more):
        self.press(self.need(seconds, text=text, **more))

    def click_name(self, name, seconds=15, **more):
        self.press(self.need(seconds, name=name, **more))

    # --- walking ------------------------------------------------------------------------------
    def thing(self, key):
        rows = [r for r in self.ask("world")["things"]
                if key in (r["name"], r["npc_id"], r["meta_id"])]
        rows.sort(key=lambda r: (not r["visible"], r["kind"] == ""))
        return rows[0] if rows else None

    def interrupted(self, state, scene):
        return state["scene"] != scene or state["loading"] or state["battle_active"] \
            or state["balloon"] or "Battle" in state["chart"]

    def on_world(self, x, y):
        if not (10 < x < SIZE[0] - 10 and 10 < y < SIZE[1] - 10):
            return False
        self.x.move(x, y)
        time.sleep(0.07)
        return self.ask("hover")["control"] == ""

    def walk(self, target, done, seconds=240, label=""):
        """Clicks the ground along the way until done(). target() gives the world point."""
        scene = self.state()["scene"]
        deadline = time.time() + seconds
        clicks, idle, last = 0, 0, None
        while time.time() < deadline:
            state = self.state()
            if self.interrupted(state, scene) or done():
                return clicks
            at = target()
            route = self.ask("path", x=at[0], y=at[1])
            if not route.get("grid", True):
                # A room with no walk grid ignores clicks on the floor; the keys still walk.
                return self.walk_by_keys(target, done, scene, deadline, label)
            path = route.get("path", [])
            if len(path) < 2:
                here = state["player"]
                idle += 1
                if idle > 6:
                    self.shoot("no-route")
                    raise Stuck("no walkable route to %s from %s (goal %s)" % (label, here, at))
                # Already on the last open cell: lean toward the target with the keys.
                dx, dy = at[0] - here[0], at[1] - here[1]
                keys = ([("d" if dx > 0 else "a")] if abs(dx) > 8 else []) + \
                    ([("s" if dy > 0 else "w")] if abs(dy) > 8 else [])
                for key in keys:
                    self.x.key_down(key)
                time.sleep(0.4)
                for key in keys:
                    self.x.key_up(key)
                self.x.counts["key"] += len(keys)
                time.sleep(0.2)
                continue
            spot = None
            step = max(1, len(path) // 24)
            for point in list(reversed(path[1:]))[::step]:
                if self.on_world(point[2], point[3]):
                    spot = point
                    break
            if spot is None:
                spot = path[1]
            self.x.click(spot[2], spot[3], settle=0.02)
            clicks += 1
            if self.args.verbose:
                self.note("  from %s click %s of %d-step route" % (state["player"], spot, len(path)))
            until = time.time() + 15
            still = 0
            previous = None
            while time.time() < until:
                time.sleep(0.12)
                state = self.state()
                if self.interrupted(state, scene) or done():
                    return clicks
                here = state["player"]
                if math.dist(here, spot[:2]) < 90 and spot is not path[-1] or math.dist(here, spot[:2]) < 8:
                    break
                still = still + 1 if previous == here else 0
                previous = here
                if still > 5:
                    break
            here = state["player"]
            if last is not None and math.dist(here, last) < 4:
                idle += 1
                if idle > 8:
                    self.shoot("walk-stuck")
                    raise Stuck("walking to %s stops at %s (goal %s)" % (label, here, at))
                ahead = path[min(3, len(path) - 1)]
                dx, dy = ahead[0] - here[0], ahead[1] - here[1]
                along, across = ("d" if dx > 0 else "a"), ("s" if dy > 0 else "w")
                back = {"a": "d", "d": "a", "w": "s", "s": "w"}
                # Toward the route first, then round whatever stands in the way.
                order = [along, across, back[across], back[along]]
                key = order[(idle - 1) % 4]
                self.note("stuck at %s on the way to %s; stepping %s" % (here, label, key.upper()))
                self.x.key(key, 0.3 + 0.1 * (idle // 4))
            else:
                idle = 0
            last = here
        self.shoot("walk-timeout")
        raise Stuck("walking to %s took over %d s" % (label, seconds))

    def walk_by_keys(self, target, done, scene, deadline, label):
        held, still, last, around = set(), 0, None, 0
        def hold(keys):
            for key in held - keys:
                self.x.key_up(key)
            for key in keys - held:
                self.x.key_down(key)
                self.x.counts["key"] += 1
            held.clear()
            held.update(keys)
        try:
            while time.time() < deadline:
                state = self.state()
                if self.interrupted(state, scene) or done():
                    return 0
                here, at = state["player"], target()
                dx, dy = at[0] - here[0], at[1] - here[1]
                keys = ({"d" if dx > 0 else "a"} if abs(dx) > 10 else set()) | \
                    ({"s" if dy > 0 else "w"} if abs(dy) > 10 else set())
                still = still + 1 if last and math.dist(here, last) < 2 else 0
                last = here
                if still > 5:
                    # Furniture in the way: go round it, a longer sidestep each time.
                    around += 1
                    if around > 14:
                        hold(set())
                        self.shoot("keys-stuck")
                        raise Stuck("the keys cannot reach %s from %s (goal %s)" % (label, here, at))
                    side = ("a", "d") if abs(dy) > abs(dx) else ("w", "s")
                    hold({side[around % 2]})
                    time.sleep(0.35 * (1 + around // 2))
                    still = 0
                    continue
                hold(keys)
                time.sleep(0.06)
        finally:
            hold(set())
        self.shoot("walk-timeout")
        raise Stuck("walking to %s took too long" % label)

    def clear_reward(self):
        """Presses CONTINUE on a reward card, which covers the whole screen."""
        while self.state()["reward"]:
            row = self.find(name="Continue")
            if row:
                self.shoot("reward")
                self.press(row)
                self.note("pressed CONTINUE on a reward card")
            time.sleep(0.4)

    def face(self, key):
        """E answers the nearest target in range. Steps round a bystander until that is `key`."""
        for _ in range(10):
            world = self.ask("world")
            mine = next((r for r in world["things"] if key in (r["name"], r["npc_id"], r["meta_id"])), None)
            if mine is None or world["focus"] in ("", mine["name"]):
                return
            other = next(r for r in world["things"] if r["name"] == world["focus"])
            self.note("%s would answer E, not %s; stepping round" % (other["name"], key))
            gap = max(1.0, math.dist(mine["at"], other["at"]))
            away = [mine["at"][i] + (mine["at"][i] - other["at"][i]) / gap * 40 for i in (0, 1)]
            here = world["player"]
            keys = ([("d" if away[0] > here[0] else "a")] if abs(away[0] - here[0]) > 8 else []) + \
                ([("s" if away[1] > here[1] else "w")] if abs(away[1] - here[1]) > 8 else [])
            for name in keys:
                self.x.key_down(name)
            time.sleep(0.2)
            for name in keys:
                self.x.key_up(name)
            self.x.counts["key"] += len(keys)
            time.sleep(0.3)

    def flag(self, name):
        return self.ask("flags", names=[name])[name]

    def settle_fight(self):
        """A foe met on the way: fight it before walking on."""
        if self.state()["battle_active"]:
            self.fight("on-the-way")
            return True
        return False

    def go(self, key):
        """Walks until `key` has the player in its range (its E prompt), fighting what it meets."""
        thing = self.wait(lambda: self.thing(key), 10, "no %s here" % key)
        clicks, started = 0, time.time()
        for _ in range(8):
            clicks += self.walk(lambda: (self.thing(key) or thing)["at"],
                                lambda: (self.thing(key) or thing)["in_range"], label=key)
            if not self.settle_fight():
                break
        time.sleep(0.25)
        self.note("walked to %s in %d click(s), %.0f s" % (key, clicks, time.time() - started))

    def use_door(self, key, scene):
        for _ in range(4):
            self.go(key)
            self.x.key("e")
            until = time.time() + 4
            while time.time() < until:
                state = self.state()
                if state["loading"] or state["scene"] == scene:
                    self.arrive(scene)
                    return
                if state["balloon"]:
                    self.note("E at %s opened a conversation instead; closing it" % key)
                    self.x.key("Escape")
                    time.sleep(0.6)
                    break
                time.sleep(0.15)
            # Nearer: the door's own threshold.
            door = self.thing(key)
            self.walk(lambda: door["at"], lambda: math.dist(self.state()["player"], door["at"]) < 24,
                      20, key)
        self.shoot("door-stuck")
        raise Stuck("E at %s never opened it (row %s)" % (key, self.thing(key)))

    def take_exit(self, key, scene):
        thing = self.wait(lambda: self.thing(key), 10, "no exit %s here" % key)
        self.walk(lambda: thing["at"], lambda: False, label=key)
        self.arrive(scene)

    def leave_interior(self, scene="starting_town.tscn"):
        if self.thing("ExitDoor"):
            return self.use_door("ExitDoor", scene)
        rows = [r for r in self.ask("world")["things"] if r["kind"] == "TravelExit" or r["name"] == "Exit"]
        if not rows:
            raise Stuck("no way out of %s" % self.state()["scene"])
        self.take_exit(rows[0]["name"], scene)

    def use(self, key, done):
        """Walks to a lever or pickup and presses E until done()."""
        for _ in range(6):
            if done():
                return
            self.go(key)
            self.x.key("e")
            time.sleep(0.7)
            self.settle_fight()
        self.shoot("use-stuck")
        raise Stuck("E at %s did nothing (%s)" % (key, self.thing(key)))

    # --- talking ------------------------------------------------------------------------------
    def talk(self, key, picks, label, frame=True):
        """Walks up, presses E, reads on with E, clicks choices. Returns (picked, lines)."""
        for _ in range(4):
            self.go(key)
            self.clear_reward()
            self.face(key)
            self.x.key("e")
            deadline = time.time() + 3
            while time.time() < deadline and not self.state()["balloon"]:
                time.sleep(0.1)
            if self.state()["balloon"]:
                break
            who = self.thing(key)
            self.walk(lambda: (self.thing(key) or who)["at"],
                      lambda: math.dist(self.state()["player"], (self.thing(key) or who)["at"]) < 45,
                      15, key)
        else:
            self.shoot("talk-stuck")
            raise Stuck("E beside %s opened no conversation (row %s)" % (key, self.thing(key)))
        picked, lines, left = [], [], list(picks)
        deadline = time.time() + 120
        while self.state()["balloon"] and time.time() < deadline:
            time.sleep(0.35)
            self.clear_reward()
            shown = self.ask("ui")
            for text in shown["labels"]:
                if len(text) > 30 and text not in lines:
                    lines.append(text)
            options = [r for r in shown["controls"] if "ConversationBlock" in r["path"] and r["text"]]
            if not options:
                self.x.key("e")
                time.sleep(0.25)
                continue
            choice = None
            if left:
                wanted = left[0] if isinstance(left[0], (list, tuple)) else [left[0]]
                for want in wanted:
                    choice = next((r for r in options if want.lower() in r["text"].lower()
                                   and not r["disabled"]), None)
                    if choice:
                        break
            if choice is None:
                open_rows = [r for r in options if not r["disabled"]]
                if not open_rows:
                    raise Stuck("%s offers no open choice: %s" % (key, [r["text"] for r in options]))
                choice = open_rows[-1]
            elif left:
                left.pop(0)
            self.note("%s: '%s' of %s" % (key, choice["text"], [
                ("LOCKED " if r["disabled"] else "") + r["text"] for r in options]))
            if frame:
                self.shoot("%s-choice" % label)
            picked.append(choice["text"])
            self.press(choice)
        if self.state()["balloon"]:
            self.shoot("talk-open")
            raise Stuck("%s's conversation never closed" % key)
        if left:
            self.shoot("talk-missing")
            raise Stuck("%s never offered %s (picked %s)" % (key, left, picked))
        time.sleep(0.4)
        return picked, lines

    # --- fighting -----------------------------------------------------------------------------
    def battle(self):
        return self.ask("battle")

    def ready(self, seconds=90):
        """Waits for our turn with the field still, or the end. Returns the battle row."""
        deadline = time.time() + seconds
        while time.time() < deadline:
            row = self.battle()
            if not row.get("active") or row.get("ended") or not self.state()["battle_active"]:
                return row
            if row["ally_turn"] and row["idle"]:
                return row
            time.sleep(0.15)
        self.shoot("fight-stuck")
        raise Stuck("no party turn in %d s: %s" % (seconds, {k: row.get(k) for k in ("ally_turn", "idle", "ally")}))

    def bring_into_view(self, get):
        """Scrolls the field with WASD on our turn until a point is on open ground."""
        for _ in range(24):
            at = get()
            if at is None:
                return None
            x, y = at
            if self.on_world_or_stage(x, y):
                return x, y
            key = "a" if x < 60 else "d" if x > SIZE[0] - 60 else "w" if y < SIZE[1] * 0.35 else "s"
            self.x.key(key, 0.12)
            time.sleep(0.1)
        return None

    def on_world_or_stage(self, x, y):
        if not (12 < x < SIZE[0] - 12 and 12 < y < SIZE[1] - 12):
            return False
        self.x.move(x, y)
        time.sleep(0.07)
        hovered = self.ask("hover")["control"]
        return hovered == "" or "Stage" in hovered.rsplit("/", 1)[-1]

    def actor(self, ident, row=None):
        row = row or self.battle()
        return next((a for a in row.get("actors", []) if a["id"] == ident), None)

    def arm(self, command):
        """Presses the command's tile; opens MORE when it is not on the hotbar."""
        name = "Command_%s" % command.replace("-", "_")
        tile = self.find(name=name)
        if tile is None:
            more = self.find(text="MORE")
            if more is None:
                return False
            self.press(more)
            tile = self.find(name=name)
            if tile is None:
                return False
        self.press(tile, settle=0.25)
        less = self.find(text="LESS")
        if less is not None and less["name"] != name:
            self.press(less, settle=0.15)
        return True

    @staticmethod
    def mark(row):
        return (row.get("ally"), row.get("balance"), row.get("enemy_rounds"), row.get("ended"),
                tuple((a["id"], a["hp"], tuple(a["cell"]), a["tile"]) for a in row.get("actors", [])),
                str(row.get("weather", {}).get("total_ticks", "")))

    def act_on(self, command, ident):
        """Arms a command and clicks a creature. True when the fight moved on."""
        before = self.battle()
        if not self.arm(command):
            return False
        time.sleep(0.2)
        now = self.battle()
        if self.mark(now) != self.mark(before):
            return True
        at = self.bring_into_view(lambda: (self.actor(ident) or {"screen": None})["screen"])
        if at is None:
            return False
        self.x.click(*at)
        time.sleep(0.4)
        return self.mark(self.battle()) != self.mark(before)

    def step_to(self, cell):
        before = self.battle()
        def where():
            return next(([r[3], r[4]] for r in self.battle().get("reach", []) if r[:2] == list(cell)), None)
        at = self.bring_into_view(where)
        if at is None:
            return False
        self.x.click(*at)
        time.sleep(0.4)
        return self.mark(self.battle()) != self.mark(before)

    def end_turn(self):
        self.x.key("space")
        time.sleep(0.4)

    def wait_out(self):
        """Ends the turn; Guards when the game refuses a third wait in a row."""
        before = self.mark(self.battle())
        self.end_turn()
        time.sleep(0.4)
        if self.mark(self.battle()) == before and self.arm("guard"):
            time.sleep(0.4)
            return "guards"
        return "ends the turn"

    @staticmethod
    def hexes(a, b):
        dq, dr = a[0] - b[0], a[1] - b[1]
        return max(abs(dq), abs(dr), abs(dq + dr))

    def simple_turn(self, row):
        """Strike the weakest near foe (the game walks in); else step closer; else end the turn."""
        me = next((a for a in row["actors"] if a["name"] == row["ally"] and not a["enemy"]), None)
        foes = [a for a in row["actors"] if a["enemy"] and a["alive"]]
        foes.sort(key=lambda a: (self.hexes(a["cell"], me["cell"]), a["hp"]))
        for foe in foes[:2]:
            if self.act_on("strike", foe["id"]):
                return "strikes %s" % foe["name"]
        near = foes[0]
        options = sorted(row.get("reach", []), key=lambda r: self.hexes(r[:2], near["cell"]))
        if options and self.hexes(options[0][:2], near["cell"]) < self.hexes(me["cell"], near["cell"]):
            if self.step_to(options[0][:2]):
                return "steps toward %s" % near["name"]
        return self.wait_out()

    def fight(self, label, plan=None, seconds=1500):
        self.wait(lambda: self.battle().get("active"), 30, "the %s fight never opened" % label)
        time.sleep(1.5)
        self.shoot("%s-fight" % label)
        deadline = time.time() + seconds
        turns, same, last = 0, 0, None
        while time.time() < deadline:
            row = self.ready()
            if not row.get("active") or row.get("ended") or not self.state()["battle_active"]:
                break
            mark = self.mark(row)
            same = same + 1 if mark == last else 0
            last = mark
            if same >= 3:
                self.end_turn()
                if same > 12:
                    self.shoot("%s-stuck" % label)
                    raise Stuck("the %s fight stopped responding on %s's turn" % (label, row["ally"]))
                continue
            did = plan(row) if plan else None
            did = did or self.simple_turn(row)
            turns += 1
            self.note("%s %s [%s] balance %s" % (row["ally"], did, " ".join(
                "%s:%d" % (a["name"].split()[-1], a["hp"]) for a in row["actors"]), row["balance"]))
        end = self.battle()
        self.note("%s fight over after %d orders: %s %s" % (label, turns, end.get("result"), end.get("outcome")))
        time.sleep(2.0)
        self.shoot("%s-ended" % label)
        self.leave_fight(label)
        return end

    def leave_fight(self, label):
        deadline, taken = time.time() + 60, False
        while time.time() < deadline:
            state = self.state()
            if state["chart"] == ["Active"] and not state["screens"] and not state["reward"]:
                return
            if state["reward"]:
                self.x.key("Return")
                time.sleep(0.6)
                continue
            for which in ({"name": "TakeAllButton"}, {"name": "CloseButton"}, {"name": "ContinueButton"}):
                if taken and which["name"] == "TakeAllButton":
                    continue  # it stays pressable on the empty panel
                row = self.find(**which)
                if row:
                    if which["name"] == "TakeAllButton":
                        taken = True
                        self.shoot("%s-spoils" % label)
                    self.press(row)
                    break
            else:
                time.sleep(0.4)
        self.shoot("fight-leave-stuck")
        raise Stuck("the %s fight's end never gave the field back: %s" % (label, self.state()))

    # --- steps --------------------------------------------------------------------------------
    def step(self, key, title, work):
        started = time.time()
        clicks = dict(self.x.counts) if self.sock else {}
        self.note("=== %s: %s" % (key, title))
        row = {"step": key, "title": title, "ok": False}
        self.steps.append(row)
        try:
            work()
            row["ok"] = True
        except Stuck as why:
            row["stopped"] = str(why)
            raise
        finally:
            row["seconds"] = round(time.time() - started, 1)
            row["minutes"] = round(row["seconds"] / 60, 2)
            if self.sock:
                row["input"] = {k: v - clicks.get(k, 0) for k, v in self.x.counts.items()}
            self.note("=== %s took %.2f min" % (key, row["minutes"]))




def main():
    sys.modules["rehearse"] = sys.modules["__main__"]  # one Stuck class for both files
    from protocol_path import STEPS
    parser = argparse.ArgumentParser()
    parser.add_argument("--kit", required=True)
    parser.add_argument("--work", required=True)
    parser.add_argument("--out", required=True)
    parser.add_argument("--display", type=int, default=146)
    parser.add_argument("--stop-after", default="")
    parser.add_argument("--take-trial", action="store_true", help="answer the aide with the trial, not the skill check")
    parser.add_argument("--verbose", action="store_true", help="log every step of a walk")
    parser.add_argument("--hold", action="store_true", help="leave the game up after a stop, for diagnosis")
    args = parser.parse_args()
    for name in ("kit", "work", "out"):
        setattr(args, name, os.path.abspath(getattr(args, name)))
    os.makedirs(args.work, exist_ok=True)
    run = Run(args)
    result = "stopped"
    try:
        run.step("0", "Launch the kit to the title", run.start_and_title)
        for key, title, work in STEPS:
            run.step(key, title, lambda: work(run))
            if key == args.stop_after:
                break
        else:
            result = "complete"
    except Stuck as why:
        run.note("STOPPED: %s" % why)
        if args.hold:
            run.note("holding on display %s, port %d" % (run.display, run.port))
            time.sleep(1800)
    finally:
        missing = [n for n in range(1, 8) if n not in run.seen]
        if result == "complete" and missing:
            result = "complete, protocol items not seen: %s" % missing
        summary = {"result": result, "items_seen": run.seen, "steps": run.steps,
                   "total_minutes": round((time.time() - run.t0) / 60, 2)}
        with open(os.path.join(args.out, "times.json"), "w") as out:
            json.dump(summary, out, indent=2)
            out.write("\n")
        run.note("REHEARSAL: %s" % result)
        run.stop()
    return 0 if result == "complete" else 1


def _start_and_title(self):
    self.start()
    self.wait(lambda: self.state()["scene"] == "main_menu.tscn", 90, "the title never came up")
    self.note("window %s" % (self.x.focus_game(),))
    time.sleep(1.5)
    self.shoot("title")


Run.start_and_title = _start_and_title

if __name__ == "__main__":
    sys.exit(main())
