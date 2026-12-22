"""The protocol path (docs/playtest-protocol.md section 2) as steps for rehearse.py."""
import math
import time

from rehearse import Stuck

TOWN, HALL = "starting_town.tscn", "town_hall.tscn"
FIGHT = {}


def new_game(run):
    run.click_text("New Game")
    time.sleep(0.6)
    again = run.find(text="Confirm New Game")
    if again:
        run.press(again)
    run.need(30, name="BeginButton", enabled=False)
    time.sleep(1.0)
    run.shoot("chargen")
    run.click_name("RandomizeButton")
    origin = run.find(text="ORIGIN")
    if origin:
        run.press(origin)
    # Undertone and Recall training: the hall's first visible check.
    run.click_name("Background_wintervast-rimewalker")
    field = next((r for r in run.controls() if r["type"] == "LineEdit"), None)
    if field is None:
        raise Stuck("chargen shows no name field")
    run.press(field)
    run.x.key_down("Control_L")
    run.x.key("a")
    run.x.key_up("Control_L")
    run.x.type("Tesser Vane")
    time.sleep(0.4)
    run.shoot("chargen-named")
    run.click_name("BeginButton")
    run.need(40, text="Skip")
    time.sleep(1.0)
    run.shoot("intro")
    run.click_text("Skip")
    run.arrive("lower_trial_hall.tscn")
    run.shoot("trial-hall")


def trial_hall(run):
    done = lambda: run.flag("tutorial_gauntlet_complete")
    answers = ["I will take the trial"] if run.args.take_trial else ["Read the trial's intent", "I will take the trial"]
    picked, _ = run.talk("EntranceAide", [answers], "aide")
    if "[UNDERTONE]" in picked[0]:
        run.item(2, "%s (%s)" % (picked[0], "passed" if done() else "failed"))
    if not done():
        take_the_trial(run, done)
    run.take_exit("ExitToDom", TOWN)
    run.shoot("dom")


def take_the_trial(run, done):
    """The ten rooms, as the hall teaches them: lever, warden, key, store, charge, keeper."""
    run.use("InteractionSwitch", lambda: run.flag("tutorial_interaction_gate_open"))
    # The court's warden engages whoever crosses the doorway; then the alcove's key.
    run.use("TrialDoorKey", lambda: run.flag("tutorial_skill_door_open"))
    run.shoot("trial-key")
    while not run.flag("trial_store_door_open"):
        run.talk("StoreDoorLatch", [["quietly", "Put your shoulder"]], "store-door")
        run.settle_fight()
    run.use("BlastingCharge", lambda: run.flag("trial_charge_taken"))
    run.talk("BlastSeam", ["Set the blasting charge"], "blast-seam")
    run.wait(lambda: run.flag("trial_blast_door_open"), 10, "the blast door never opened")
    run.shoot("blast-door")
    while not done():
        picked, _ = run.talk("TrialKeeper", [["No blood is needed", "Fight me"]], "keeper")
        if "[SWAY]" in picked[0]:
            run.item(2, picked[0])
        if "Fight me" in picked[0]:
            run.fight("keeper")


def company(run):
    run.use_door("TavernDoor", "dom_tavern.tscn")
    counter = run.thing("CounterInteraction")
    for reach in (60, 40, 20, 8):
        run.walk(lambda: counter["at"], lambda: math.dist(run.state()["player"], counter["at"]) < reach,
                 60, "the counter")
        run.x.key("e")
        time.sleep(1.0)
        if run.state()["screens"]:
            break
    else:
        run.shoot("counter-stuck")
        raise Stuck("E at the Four Arms counter opened nothing")
    run.shoot("four-arms")
    chosen = 0
    for row in [r for r in run.controls() if r["type"] == "CheckBox"]:
        if not row["disabled"] and chosen < 2:
            run.press(row)
            chosen += 1
    run.shoot("four-arms-chosen")
    run.click_text("Confirm")
    run.wait(lambda: len(run.state()["party"]) >= 3, 10, "confirming formed no company")
    run.item(1, "company: %s" % ", ".join(m["name"] for m in run.state()["party"]))
    if run.state()["screens"]:
        run.x.key("Escape")
        time.sleep(0.6)
    run.leave_interior()


def side_thread(run):
    before = run.state()["rennen"]
    run.use_door("TownHallEntrance", HALL)
    run.talk("hadrik-vale", ["Reconstruct the rainbound register"], "hadrik-take")
    run.leave_interior()
    for who in ("brinna-fourbells", "enna-grayscar", "kessa-nightrail"):
        run.talk(who, [], who, frame=False)
    run.shoot("participants-heard")
    run.use_door("TownHallEntrance", HALL)
    run.talk("hadrik-vale", ["The census name matches both watch records"], "hadrik-trace")
    run.talk("hadrik-vale", ["Restore the crossed-out name"], "hadrik-rule")
    state = run.state()
    if state["flags"]["register"] != "restore-the-entry":
        raise Stuck("the ruling recorded %r" % state["flags"]["register"])
    run.note("ruled %s; Rennen %s -> %s" % (state["flags"]["register"], before, state["rennen"]))
    run.shoot("register-ruled")
    run.leave_interior()


def commission(run):
    run.talk("MarshalCoiljaw", ["Give me the road commission"], "coiljaw")
    run.take_exit("NorthRoad", "dorthkor_road.tscn")
    run.shoot("dorthkor-road")


def approach(run, name):
    foe = run.wait(lambda: run.thing(name), 10, "no %s on the road" % name)
    run.walk(lambda: (run.thing(name) or foe)["at"], lambda: False, 240, name)
    run.wait(lambda: run.state()["battle_active"], 20, "walking up to %s opened no fight" % name)
    run.note("walked up to %s: the fight opened" % name)


def look(run, row):
    """Notes what the HUD shows this turn."""
    if row["scheduler"]:
        FIGHT.setdefault("ct", row["scheduler"])
    if row["facing"]:
        FIGHT.setdefault("facing", row["facing"])
    if row["height_steps"]:
        if "height" not in FIGHT:
            FIGHT["height"] = "%s, height steps %s" % (row["ally"], row["height_steps"])
            run.note("height: %s" % FIGHT["height"])
            run.shoot("height")
    if row.get("weather"):
        FIGHT.setdefault("weather", str(row["weather"].get("element_id")))
    FIGHT.setdefault("balances", set()).add(row["balance"])
    for actor in row["actors"]:
        if actor["tile"] and "tile" not in FIGHT:
            FIGHT["tile"] = "%s's tile %s" % (actor["name"], actor["tile"])
            run.note("tile: %s" % FIGHT["tile"])
            run.shoot("tile-charge")


def blocked_cast(run, row):
    """Opens MORE and rests the mouse on a spell that cannot be cast; its card says why."""
    locked = [c for c in row["commands"] if not c["allowed"] and not c["positional"]
              and (c["spell"] or c["kind"] == "CAST")
              and c["blocked_by"] not in ("class_resource", "perk_missing", "not_your_people")]
    if not locked:
        return
    more = run.find(text="MORE")
    if more:
        run.press(more)
    for command in locked:
        tile = run.find(name="Command_%s" % command["id"].replace("-", "_"), enabled=False)
        if tile is None:
            continue
        tile = run.reveal(tile)
        left, top, width, height = tile["rect"]
        run.x.move(left + width / 2 - 3, top + height / 2)
        time.sleep(0.05)
        run.x.move(left + width / 2, top + height / 2)
        time.sleep(0.6)
        if any(command["message"] and command["message"] in text for text in run.ask("ui")["labels"]):
            run.item(5, "%s: '%s' (blocked_by %s, unblock %s)" % (
                command["name"], command["message"], command["blocked_by"], command["unblock"]))
            run.shoot("blocked-cast")
            break
    less = run.find(text="LESS")
    if less:
        run.press(less)


def ready_command(row, ident):
    return next((c for c in row["commands"] if c["id"] == ident and (c["allowed"] or c["positional"])), None)


def nearest_foes(run, row):
    me = next(a for a in row["actors"] if a["name"] == row["ally"] and not a["enemy"])
    foes = [a for a in row["actors"] if a["enemy"] and a["alive"]]
    return me, sorted(foes, key=lambda a: run.hexes(a["cell"], me["cell"]))


def defining_strike(run, row):
    """Beside a foe with a known weakness: DEFINING STRIKE, then CONFIRM in its dialog."""
    command = next((c for c in row["commands"] if c["kind"] == "DEFINING_STRIKE"), None)
    if command is None or not row["weaknesses"] or not (command["allowed"] or command["positional"]):
        return None
    me, foes = nearest_foes(run, row)
    target = next((f for f in foes if f["id"] == row["target"]), foes[0])
    if not command["allowed"]:
        cells = sorted(row["reach"], key=lambda r: (run.hexes(r[:2], target["cell"]), -r[2]))
        cells = [r for r in cells if run.hexes(r[:2], target["cell"]) >= 1]
        if not cells or run.hexes(cells[0][:2], target["cell"]) >= run.hexes(me["cell"], target["cell"]):
            return None
        return "steps toward %s for a Defining Strike" % target["name"] if run.step_to(cells[0][:2]) else None
    before = run.mark(row)
    if not run.arm(command["id"]):
        return None
    confirm = run.find(name="ConfirmDefiningStrike")
    if confirm is None:
        return None
    run.shoot("defining-strike-dialog")
    run.press(confirm)
    time.sleep(1.0)
    if run.mark(run.battle()) == before:
        return None
    FIGHT["defining"] = "%s on %s" % (row["ally"], target["name"])
    run.shoot("defining-strike")
    return "uses a Defining Strike on %s" % target["name"]


def cast_at_enemy(run, row):
    spells = [c for c in row["commands"] if c["spell"] and not c["cells"] and not c["no_damage"]
              and (c["allowed"] or c["positional"])]
    _, foes = nearest_foes(run, row)
    for spell in spells[:2]:
        for foe in foes[:2]:
            if run.act_on(spell["id"], foe["id"]):
                FIGHT["casts"] = FIGHT.get("casts", 0) + 1
                run.shoot("spell-cast")
                look(run, run.battle())
                return "casts %s at %s" % (spell["name"], foe["name"])
    return None


def climb(run, row):
    me, _ = nearest_foes(run, row)
    if me["height"] >= 1 or not row.get("raised") or FIGHT.get("climbs", 0) >= 12:
        return None
    goal = min(row["raised"], key=lambda c: run.hexes(c, me["cell"]))
    options = sorted(row["reach"], key=lambda r: (0 if r[2] >= 1 else run.hexes(r[:2], goal), -r[2]))
    if not options or options[0][2] < 1 and run.hexes(options[0][:2], goal) >= run.hexes(me["cell"], goal):
        return None
    FIGHT["climbs"] = FIGHT.get("climbs", 0) + 1
    return "heads for the rocks" if run.step_to(options[0][:2]) else None


def vanguard_plan(run):
    def plan(row):
        look(run, row)
        if 5 not in run.seen:
            blocked_cast(run, row)
        if "tile" not in FIGHT and FIGHT.get("casts", 0) < 10:
            did = cast_at_enemy(run, row)
            if did:
                return did
        if "defining" not in FIGHT:
            did = defining_strike(run, row)
            if did:
                return did
        if "height" not in FIGHT:
            return climb(run, row)
        return None
    return plan


def vanguard(run):
    approach(run, "BreachHound")
    end = run.fight("vanguard", vanguard_plan(run))
    if end.get("result") != "VICTORY":
        raise Stuck("the vanguard fight ended %s" % end.get("result"))


def bloodbellow_plan(run):
    def plan(row):
        look(run, row)
        for route in ("release-bound-soldier", "speak-muster-name"):
            command = next((c for c in row["commands"] if c["id"] == route), None)
            if command is None:
                continue
            if "route-" + route not in FIGHT:
                FIGHT["route-" + route] = command["message"]
                run.note("%s: allowed=%s %s" % (route, command["allowed"], command["message"]))
            if command["allowed"]:
                run.shoot("combat-speech-offered")
                before = run.mark(row)
                if run.arm(route):
                    time.sleep(1.5)
                    if not run.state()["battle_active"] or run.mark(run.battle()) != before:
                        FIGHT["speech"] = route
                        run.shoot("combat-speech")
                        return "speaks: %s" % route
        if 5 not in run.seen:
            blocked_cast(run, row)
        if "tile" not in FIGHT and FIGHT.get("casts", 0) < 14:
            did = cast_at_enemy(run, row)
            if did:
                return did
        if "defining" not in FIGHT:
            did = defining_strike(run, row)
            if did:
                return did
        if "height" not in FIGHT:
            did = climb(run, row)
            if did:
                return did
        for ident in (["stabilize"] if abs(row["balance"]) > 20 else []) + ["guard"]:
            before = run.mark(row)
            if ready_command(row, ident) and run.arm(ident) and run.mark(run.battle()) != before:
                return ident
        run.end_turn()
        return "waits"
    return plan


def bloodbellow(run):
    approach(run, "MusteredDead")
    run.fight("bloodbellow", bloodbellow_plan(run))
    FIGHT["balances"] = sorted(FIGHT.get("balances", []))
    outcome = run.state()["flags"]["muster"]
    run.note("the Bloodbellow ended: %s; seen in the fights: %s" % (outcome, FIGHT))
    needed = {"ct": "CT", "facing": "facing", "height": "elevation", "defining": "Defining Strike",
              "weather": "weather", "speech": "combat speech", "tile": "tile charge"}
    missing = [name for key, name in needed.items() if key not in FIGHT]
    if missing:
        run.note("ITEM 4 incomplete: no %s" % ", ".join(missing))
    else:
        run.item(4, "; ".join("%s: %s" % (needed[k], FIGHT[k]) for k in needed))


def read_back(run):
    run.take_exit("ReturnToDom", TOWN)
    run.use_door("TownHallEntrance", HALL)
    _, lines = run.talk("hadrik-vale", ["How is the restored witness recorded?"], "hadrik-readback")
    heard = next((line for line in lines if "WITNESS" in line), "")
    if not heard:
        raise Stuck("Hadrik's read-back line never showed: %s" % lines)
    run.item(3, "restore-the-entry, read back: %s" % heard)
    run.leave_interior()


def save_and_load(run):
    keys = ("scene", "party", "gp", "soul", "renown", "rennen", "flags", "objective")
    before = run.state()
    run.shoot("before-save")
    run.x.key("Escape")
    run.click_name("ManualSaveSlot1")
    time.sleep(0.8)
    run.shoot("saved")
    run.click_text("Main Menu")
    run.wait(lambda: run.state()["scene"] == "main_menu.tscn", 60, "Main Menu never reached the title")
    time.sleep(1.5)
    run.click_text("Load Game")
    run.need(15, name="LoadSlot1")
    run.shoot("load-screen")
    run.click_name("LoadSlot1")
    run.arrive(before["scene"])
    after = run.state()
    run.shoot("after-load")
    changed = [k for k in keys if before[k] != after[k]]
    apart = math.dist(before["player"], after["player"])
    if changed or apart > 40:
        raise Stuck("the load differs in %s (player %.0f px apart)" % (changed, apart))
    run.item(6, "slot 1; %s match, player %.0f px apart" % (", ".join(keys), apart))


def chapter_end(run):
    line = {"named": "I spoke its stolen muster-name", "released": "I held the Gauge at center",
            "slain": "I destroyed the Bloodbellow"}[run.state()["flags"]["muster"]]
    run.talk("MarshalCoiljaw", [line, "How will the roll record the muster?",
                                "The demons are the immediate threat"], "coiljaw-report")
    run.wait(lambda: "chapter_complete.tscn" in run.state()["screens"], 30, "no chapter-complete screen")
    time.sleep(1.0)
    run.shoot("chapter-complete")


def mock_ng_plus(run):
    run.click_name("BeginMockNgPlus")
    run.wait(lambda: run.state()["scene"] == "main_menu.tscn", 60, "the rollover never reached the title")
    time.sleep(1.5)
    notice = next((t for t in run.ask("ui")["labels"] if "NG+" in t), "")
    run.note("title: %s" % notice)
    run.shoot("title-ng-plus")
    new_game(run)
    trial_hall(run)
    picked, _ = run.talk("MarshalCoiljaw", ["You gave me this commission once before"], "coiljaw-echo")
    run.item(7, "%s; Coiljaw: %s" % (notice, picked[0]))


STEPS = [
    ("A", "New game: character creation and intro (setup)", new_game),
    ("B", "Lower Trial Hall: visible skill check, trial, out to Dom (item 2)", trial_hall),
    ("C", "Dom: the Four Arms, form the company (item 1)", company),
    ("D", "Side thread: Rain in the Register, taken and ruled (item 3, first half)", side_thread),
    ("E", "Coiljaw's commission and the North Road", commission),
    ("F", "Tactical encounter: the vanguard (items 4 and 5)", vanguard),
    ("G", "Tactical encounter: the Bloodbellow and combat speech (item 4)", bloodbellow),
    ("H", "Home to Dom, Hadrik's read-back (item 3, second half)", read_back),
    ("I", "Save, quit to title, load (item 6)", save_and_load),
    ("J", "Report to Coiljaw, chapter-complete screen", chapter_end),
    ("K", "Mock NG+ rollover and carry-over (item 7)", mock_ng_plus),
]
