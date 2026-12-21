extends TurnScheduler
## FR-102a charge-time implementation. No consumer names this type; creation goes through
## TurnScheduler.create_default().
##
## Rules (amendment §1): each tick every living participant gains CT equal to its Speed; a
## participant acts at CT 100; moving costs 20, actions 30-60, waiting refunds. 16 ticks make a
## measure.
##
## DETERMINISM. There is no RNG here at all. Ordering is fully decided by (charge desc, seat
## asc), seats are assigned at setup in participant order, and both are serialized. Same inputs
## always produce the same order — which is what lets replay, the forecast preview, and AI
## evaluation share one code path (amendment §5 criterion 9).
##
## OVERFLOW IS PRESERVED for actions. A participant that reaches 112 CT keeps the extra 12 after
## spending. Waiting is the deliberate exception: its overflow is discarded before the flat
## half-readiness refund is applied.
##
## INTERRUPT CONTRACT (amendment §4 requires an explicit answer to each):
##   1. Does CT freeze while a dialogue balloon is open?
##      Yes. interrupt() sets a paused flag; advance() refuses to tick while paused.
##   2. Is the acting unit's committed action voided or completed?
##      Neither implicitly. The committed action survives the interrupt in COMMITTED phase; the
##      controller decides, calling release() to complete it or cancel_committed() to void it.
##      Silence is not a policy, so the scheduler will not guess.
##   3. What about participants already past READY_AT?
##      They keep their banked CT and their seat. Resuming does not re-roll or reset anyone.
##   4. How is the queue rebuilt on a split?
##      remove_participant() drops one entry and touches nobody else's charge or seat, so a
##      split never reorders the survivors.

var _rules: CombatRules
## Loop passes `peek_order()` may spend (one per idle tick and one per projected turn).
const PEEK_GUARD := 10000

var _seats: Array[BattleActor] = []
var _charge: Dictionary = {}          # combat_id -> int
var _speed: Dictionary = {}           # combat_id -> int
var _seat_of: Dictionary = {}         # combat_id -> int
var _consecutive_waits: Dictionary = {} # combat_id -> int
var _committed_actor: BattleActor = null
var _committed_cost: int = 0
var _phase: Phase = Phase.IDLE
var _paused := false
var _interrupt_reason: StringName = &""
var _ticks: int = 0
## Monotonic seat allocator. Seats are never renumbered or reused, so an actor admitted after a
## removal cannot inherit a departed combatant's tie-break position.
var _next_seat: int = 0
## Owner item 59 (a), 2026-12-11: the actor whose walk-in order keeps its turn through the walk,
## so the action after it is still theirs although the walk took them under READY_AT. Set by
## `hold_turn()`, spent by that actor's next non-move commit, and never saved: the order runs
## inside one controller call (`CombatController.submit_approach`).
var _held: StringName = &""


func configure(rules: CombatRules) -> void:
	_rules = rules


func setup(participants: Array[BattleActor]) -> void:
	_seats.clear()
	_charge.clear()
	_speed.clear()
	_seat_of.clear()
	_consecutive_waits.clear()
	_committed_actor = null
	_committed_cost = 0
	_phase = Phase.IDLE
	_paused = false
	_interrupt_reason = &""
	_ticks = 0
	_held = &""
	for actor in participants:
		if actor == null:
			continue
		var key := _key(actor)
		if _seat_of.has(key):
			push_error("TurnScheduler: duplicate combat_id %s; seats must be unique." % key)
			continue
		_seat_of[key] = _seats.size()
		_seats.append(actor)
		# Grave-Patient (owner 2026-12-21, character-build §2) starts a party member behind.
		_charge[key] = BuildEffects.opening_charge(BuildEffects.member_of(actor))
		_speed[key] = _rules.charge_speed_for(actor) if _rules != null else 1
		_consecutive_waits[key] = 0
	_next_seat = _seats.size()


# ---- reads ----


func quote(_actor: BattleActor, action: CombatAction) -> int:
	if _rules == null:
		return 0
	return _rules.charge_cost_for(action)


func can_act(actor: BattleActor) -> Dictionary:
	if actor == null or not _seat_of.has(_key(actor)):
		return _blocked(&"not_participating", "That combatant is not in this battle.", {})
	if _paused:
		return _blocked(
			&"interrupted",
			"The measure is held — %s." % String(_interrupt_reason),
			{"resume": "resolve the interruption"},
		)
	if not actor.is_alive():
		return _blocked(&"defeated", "%s cannot act." % actor.display_name, {})
	if _phase == Phase.COMMITTED and _committed_actor != actor:
		return _blocked(
			&"awaiting_resolution",
			"Another action is still resolving.",
			{"resolve": "let the committed action finish"},
		)
	var charge := int(_charge.get(_key(actor), 0))
	if charge < READY_AT and _key(actor) != _held:
		var speed: int = maxi(1, int(_speed.get(_key(actor), 1)))
		var deficit := READY_AT - charge
		var ticks := int(ceil(float(deficit) / float(speed)))
		return _blocked(
			&"ct_not_ready",
			"%s is not ready — %d charge of %d." % [actor.display_name, charge, READY_AT],
			{"ticks": ticks, "charge_needed": deficit},
		)
	return _allowed({"charge": charge})


func active_actor() -> BattleActor:
	if _paused:
		return null
	if _phase == Phase.COMMITTED:
		return _committed_actor
	if _held != &"":
		for seated in _seats:
			if _key(seated) == _held and seated.is_alive():
				return seated
	var best: BattleActor = null
	var best_charge := -1
	var best_seat := -1
	for actor in _seats:
		if not actor.is_alive():
			continue
		var charge := int(_charge.get(_key(actor), 0))
		if charge < READY_AT:
			continue
		var seat := int(_seat_of.get(_key(actor), 0))
		# Tie-break: higher charge first, then lower seat. Both are serialized, so this
		# ordering is identical after a save/load round trip.
		if charge > best_charge or (charge == best_charge and seat < best_seat):
			best = actor
			best_charge = charge
			best_seat = seat
	return best


func charge_of(actor: BattleActor) -> int:
	return int(_charge.get(_key(actor), 0))


## A party member's per-turn move budget is its banked charge, overflow included (owner ruling
## 2026-10-10, #281 G6a). The controller bounds the move-range flood fill with this number and
## `can_afford()` refuses a longer path at commit, so the range shown and the move allowed agree.
func move_ct_budget(actor: BattleActor) -> int:
	return maxi(0, charge_of(actor))


## Whether `actor` can pay for `action` now. Same gate as can_act(), plus the banked-charge
## budget for a move: a path priced above the actor's current charge is refused, so a move can
## never drive charge negative. Other verbs are left to can_act() (their 30-60 CT price is always
## covered by a ready actor's 100+). Enemy moves commit directly and keep their own cap.
func can_afford(actor: BattleActor, action: CombatAction) -> Dictionary:
	var gate := can_act(actor)
	if not bool(gate.get("allowed", false)):
		return gate
	if action == null or action.kind != CombatAction.Kind.MOVE:
		return gate
	var cost := quote(actor, action)
	var budget := move_ct_budget(actor)
	if cost > budget:
		return _blocked(
			&"ct_budget",
			"That path costs %d charge; %s has %d." % [cost, actor.display_name, budget],
			{"type": &"ct_budget", "maximum": budget, "delta": cost - budget},
		)
	return gate


func peek_order(depth: int) -> Array[Dictionary]:
	var projected: Array[Dictionary] = []
	if depth <= 0:
		return projected
	# Projected from the same arithmetic advance() uses — FR-102a: the timeline must never lie.
	# Packed arrays and skipped idle ticks: the snapshot calls this on every combat event, and
	# with 100 hostiles a tick-by-tick walk over dictionaries cost ~2.6 ms per event (#282).
	var actors: Array[BattleActor] = []
	var charge := PackedInt64Array()
	var speed := PackedInt64Array()
	var seat := PackedInt64Array()
	for actor in _seats:
		if actor.is_alive():
			var key := _key(actor)
			actors.append(actor)
			charge.append(int(_charge.get(key, 0)))
			speed.append(maxi(1, int(_speed.get(key, 1))))
			seat.append(int(_seat_of.get(key, 0)))
	var count := actors.size()
	if count == 0:
		return projected
	# Assume a median action so the projection past the first entry stays honest about
	# being an estimate of intent, not a promise about a choice not yet made.
	var assumed: int = _rules.minimum_action_ct_cost if _rules != null else 30
	var ticks := 0
	var guard := 0
	while projected.size() < depth and guard < PEEK_GUARD:
		# The ready actor with the most charge, then the lowest seat (the advance() order).
		var best := -1
		for index: int in count:
			if charge[index] >= READY_AT and (
				best < 0 or charge[index] > charge[best]
				or (charge[index] == charge[best] and seat[index] < seat[best])
			):
				best = index
		if best < 0:
			# Every idle tick adds each actor's speed, so jump straight to the first tick at
			# which anyone is ready. One loop pass per idle tick is what the guard counts.
			var wait: int = PEEK_GUARD
			for index: int in count:
				wait = mini(wait, ceili(float(READY_AT - charge[index]) / float(speed[index])))
			if guard + wait >= PEEK_GUARD:
				break
			for index: int in count:
				charge[index] += wait * speed[index]
			ticks += wait
			guard += wait
			continue
		guard += 1
		projected.append({
			"actor": actors[best], "charge": charge[best], "ticks_until": ticks, "seat": seat[best],
		})
		charge[best] -= assumed
	return projected


func tick_count() -> int:
	return _ticks


func measure_index() -> int:
	return _ticks / TICKS_PER_MEASURE


func phase() -> Phase:
	return _phase


# ---- writes ----


func advance() -> Dictionary:
	if _paused:
		return _blocked(
			&"interrupted", "The measure is held — %s." % String(_interrupt_reason), {}
		)
	if _phase == Phase.COMMITTED:
		return _blocked(
			&"awaiting_resolution", "An action is still resolving.", {"resolve": "release()"}
		)
	var start_measure := measure_index()
	var ticks_elapsed := 0
	var ready := active_actor()
	var guard := 0
	while ready == null and guard < 10000:
		guard += 1
		var living := false
		for actor in _seats:
			if not actor.is_alive():
				continue
			living = true
			var key := _key(actor)
			_charge[key] = int(_charge[key]) + maxi(1, int(_speed.get(key, 1)))
		if not living:
			return _blocked(&"no_participants", "No living combatants remain.", {})
		_ticks += 1
		ticks_elapsed += 1
		ready = active_actor()
	if ready == null:
		return _blocked(&"no_participants", "No combatant became ready.", {})
	return _allowed({
		"actor": ready,
		"ticks_elapsed": ticks_elapsed,
		"measures_crossed": measure_index() - start_measure,
		"charge": charge_of(ready),
	})


func commit(actor: BattleActor, action: CombatAction) -> Dictionary:
	var gate := can_act(actor)
	if not bool(gate.get("allowed", false)):
		return gate
	var cost := quote(actor, action)
	# A free pass spends no charge, so a ready actor stays ready and advance() seats it again
	# at once: a boxed-in enemy's forced pass looped forever. The AP scheduler marks a passing
	# enemy as acted; here the pass is refused, and the caller falls back to the ratified wait
	# (yield_turn) or a forfeit (force_advance).
	# An Ancestry Signature authored at 0 is the exception (owner item 53: "0 AP as a
	# reaction"): it is once a battle, so the actor keeps the turn and it cannot loop.
	if (
		action != null and action.kind == CombatAction.Kind.PASS and cost <= 0
		and action.ancestry_signature.is_empty()
	):
		return _blocked(
			&"free_pass",
			"%s must wait or act; a pass costs no charge." % actor.display_name,
			{"wait": "yield_turn"},
		)
	var key := _key(actor)
	if key == _held and (action == null or action.kind != CombatAction.Kind.MOVE):
		_held = &""
	# Overflow above READY_AT is preserved — being fast should stay an advantage.
	_charge[key] = int(_charge[key]) - cost
	# Any real action breaks a wait streak. This happens in the shared scheduler path, so player
	# and AI-controlled actors use identical enforcement.
	_consecutive_waits[key] = 0
	_committed_actor = actor
	_committed_cost = cost
	_phase = Phase.COMMITTED
	return _allowed({"actor": actor, "ct_spent": cost, "charge": int(_charge[key])})


func release(actor: BattleActor) -> void:
	if _committed_actor != actor:
		push_error("TurnScheduler.release(): %s has no committed action." % _key(actor))
		return
	_committed_actor = null
	_committed_cost = 0
	_phase = Phase.RESOLVED


## FR-102a ratified wait semantics: discard overflow, then set CT to a flat floor(READY_AT / 2)
## refund. A unit may wait twice consecutively; the third attempt is refused until it commits a
## non-wait action. The counter is keyed by combat identity and serialized with scheduler state.
func yield_turn(actor: BattleActor) -> Dictionary:
	var gate := can_act(actor)
	if not bool(gate.get("allowed", false)):
		return gate
	var key := _key(actor)
	var consecutive_waits := int(_consecutive_waits.get(key, 0))
	if consecutive_waits >= 2:
		return _blocked(
			&"consecutive_wait_cap",
			"%s must act after waiting twice." % actor.display_name,
			{"must_act": true, "consecutive_waits": consecutive_waits},
		)
	if key == _held:
		_held = &""
	var charge_before := int(_charge[key])
	var refund := wait_refund_ct()
	var overflow_discarded := maxi(0, charge_before - READY_AT)
	consecutive_waits += 1
	_charge[key] = refund
	_consecutive_waits[key] = consecutive_waits
	_phase = Phase.IDLE
	return _allowed({
		"actor": actor,
		"ct_spent": READY_AT - refund,
		"ct_refunded": refund,
		"overflow_discarded": overflow_discarded,
		"consecutive_waits": consecutive_waits,
		"charge": refund,
	})


func force_advance(actor: BattleActor) -> Dictionary:
	var key := _key(actor)
	if actor == null or not _seat_of.has(key):
		return _blocked(&"not_participating", "That combatant is not in this battle.", {})
	var forfeited := maxi(0, int(_charge.get(key, 0)))
	_charge[key] = 0
	if key == _held:
		_held = &""
	if _committed_actor == actor:
		_committed_actor = null
		_committed_cost = 0
	_phase = Phase.IDLE
	return _allowed({"actor": actor, "ct_spent": forfeited, "ct_refunded": 0, "charge": 0})


## Owner item 59 (a): keeps `actor`'s turn through a walk so the action after it is still
## theirs. The walk-in order checks first that the banked charge covers both prices.
func hold_turn(actor: BattleActor) -> void:
	if actor != null and _seat_of.has(_key(actor)):
		_held = _key(actor)


## Ends a hold the order did not spend (its action was refused or the walk was cut short).
func release_hold(actor: BattleActor) -> void:
	if actor != null and _key(actor) == _held:
		_held = &""


func grant_extra_turn(actor: BattleActor) -> void:
	var key := _key(actor)
	if actor != null and _seat_of.has(key):
		_charge[key] = maxi(int(_charge.get(key, 0)), READY_AT)


static func wait_refund_ct(ready_at: int = READY_AT) -> int:
	return int(floor(float(ready_at) * 0.5))


func cancel_committed(actor: BattleActor, refund: bool) -> Dictionary:
	if _committed_actor != actor or _phase != Phase.COMMITTED:
		return _blocked(&"nothing_committed", "That combatant has no committed action.", {})
	var returned := 0
	if refund:
		var ratio: float = _rules.cancel_refund_ratio if _rules != null else 1.0
		returned = int(round(float(_committed_cost) * ratio))
		var key := _key(actor)
		_charge[key] = int(_charge[key]) + returned
	_committed_actor = null
	_committed_cost = 0
	_phase = Phase.CANCELLED
	return _allowed({"actor": actor, "ct_refunded": returned})


func interrupt(reason: StringName) -> Dictionary:
	if _paused:
		return _blocked(&"already_interrupted", "The measure is already held.", {})
	_paused = true
	_interrupt_reason = reason
	# The committed action is left standing in COMMITTED. The controller chooses release() or
	# cancel_committed() — the scheduler will not guess whether a speech voided the swing.
	if _phase != Phase.COMMITTED:
		_phase = Phase.INTERRUPTED
	return _allowed({
		"reason": reason,
		"committed_actor": _committed_actor,
		"held_at_tick": _ticks,
	})


func resume() -> void:
	_paused = false
	_interrupt_reason = &""
	if _phase == Phase.INTERRUPTED:
		_phase = Phase.IDLE


## Seats a newcomer at `-delay_ct` charge, i.e. `delay_ct` CT further from ready than a fresh
## combatant. Nobody else's charge, seat, or the tick clock moves: weather and deferred class
## resources are due at absolute `tick_count()` values, so nudging `_ticks` here would drift the
## two 16-tick measures apart.
func admit(actor: BattleActor, delay_ct: int = 0) -> Dictionary:
	if actor == null:
		return _blocked(&"not_participating", "There is no combatant to admit.", {})
	var key := _key(actor)
	if _seat_of.has(key):
		return _blocked(
			&"already_seated", "%s is already in this battle." % actor.display_name, {}
		)
	# Charge is written BEFORE the seat exists: advance() indexes `_charge[key]` raw for every
	# seat it walks, so a seat with no charge entry would crash on the very next tick.
	_charge[key] = -maxi(0, delay_ct)
	_speed[key] = _rules.charge_speed_for(actor) if _rules != null else 1
	_consecutive_waits[key] = 0
	_seat_of[key] = _next_seat
	_next_seat += 1
	_seats.append(actor)
	return _allowed({"charge": int(_charge[key]), "seat": int(_seat_of[key])})


func delay(actor: BattleActor, ct: int) -> Dictionary:
	var key := _key(actor) if actor != null else &""
	if actor == null or not _seat_of.has(key):
		return _blocked(&"not_participating", "There is no seated combatant to delay.", {})
	if ct <= 0:
		return _blocked(&"no_delay", "A delay must be positive.", {})
	_charge[key] = int(_charge[key]) - ct
	return _allowed({"charge": int(_charge[key])})


func can_hasten(actor: BattleActor) -> Dictionary:
	if actor == null or not _seat_of.has(_key(actor)):
		return _blocked(&"not_participating", "There is no seated combatant to hasten.", {})
	return _allowed({"charge": int(_charge[_key(actor)])})


func hasten(actor: BattleActor, ct: int) -> Dictionary:
	var gate := can_hasten(actor)
	if not bool(gate.get("allowed", false)):
		return gate
	if ct <= 0:
		return _blocked(&"no_hasten", "A hasten must be positive.", {})
	var key := _key(actor)
	_charge[key] = int(_charge[key]) + ct
	return _allowed({"charge": int(_charge[key])})


func remove_participant(actor: BattleActor) -> void:
	var key := _key(actor)
	if not _seat_of.has(key):
		return
	if _committed_actor == actor:
		_committed_actor = null
		_committed_cost = 0
		_phase = Phase.IDLE
	var index := _seats.find(actor)
	if index >= 0:
		_seats.remove_at(index)
	_charge.erase(key)
	_speed.erase(key)
	_consecutive_waits.erase(key)
	if key == _held:
		_held = &""
	# The seat ENTRY goes with the participant — a stale one makes can_act() answer
	# "ct_not_ready" for a combatant that has left the battle instead of "not_participating",
	# and lets force_advance() resurrect a charge entry for an unseated actor. Surviving seats
	# are NOT renumbered: renumbering would silently reorder every tie-break behind this one,
	# which is exactly the kind of drift a split must not cause.
	_seat_of.erase(key)


# ---- persistence ----


func to_dict() -> Dictionary:
	var charges: Dictionary = {}
	for key in _charge:
		charges[String(key)] = int(_charge[key])
	var seats: Dictionary = {}
	for key in _seat_of:
		seats[String(key)] = int(_seat_of[key])
	var consecutive_waits: Dictionary = {}
	for key in _consecutive_waits:
		consecutive_waits[String(key)] = clampi(int(_consecutive_waits[key]), 0, 2)
	return {
		"ticks": _ticks,
		"phase": int(_phase),
		"paused": _paused,
		"interrupt_reason": String(_interrupt_reason),
		"committed_id": String(_key(_committed_actor)) if _committed_actor != null else "",
		"committed_cost": _committed_cost,
		"charge": charges,
		"seats": seats,
		"consecutive_waits": consecutive_waits,
	}


func from_dict(data: Dictionary) -> void:
	_held = &""
	_ticks = int(data.get("ticks", 0))
	_phase = int(data.get("phase", Phase.IDLE)) as Phase
	_paused = bool(data.get("paused", false))
	_interrupt_reason = StringName(str(data.get("interrupt_reason", "")))
	_committed_cost = int(data.get("committed_cost", 0))
	var charges: Dictionary = data.get("charge", {})
	for key in charges:
		_charge[StringName(key)] = int(charges[key])
	var seats: Dictionary = data.get("seats", {})
	for key in seats:
		_seat_of[StringName(key)] = int(seats[key])
		_next_seat = maxi(_next_seat, int(seats[key]) + 1)
	var consecutive_waits: Dictionary = data.get("consecutive_waits", {})
	for key in consecutive_waits:
		_consecutive_waits[StringName(key)] = clampi(int(consecutive_waits[key]), 0, 2)
	var committed_id := str(data.get("committed_id", ""))
	_committed_actor = null
	if committed_id != "":
		for actor in _seats:
			if String(_key(actor)) == committed_id:
				_committed_actor = actor
				break


static func _key(actor: BattleActor) -> StringName:
	if actor == null:
		return &""
	return actor.combat_id
