class_name EnemyIntentPlanner
extends RefCounted
## #605 (Roadmap P3.3): what each enemy means to do on its next turn, the production form of the
## P3.1 cached variant (#603, `tools/planner_spike/planner.gd`).
##
## Owner rulings, 2026-12-15 (`docs/owner-decisions.md` §5); every number is PROVISIONAL and
## lives in `CombatRules`:
## - Intent kinds: strike, hold, flank, guard-ally, call, flee. Every enemy keeps strike and
##   advances when its target is out of reach; `enemy_intent_sets` adds the rest per archetype.
## - Threat score: the target is the party member in reach with the lowest HP, then a caster,
##   then an isolated one, then one this enemy flanks, then party order.
## - Call: spend the turn so every idle hostile within `enemy_call_radius_scale` × chain radius
##   is alerted now (ambient sessions only). Guard-ally: stand by the most threatened friend and
##   Guard. Flee: below `enemy_flee_hp_fraction` HP (#612, owner 2026-12-21: it surrenders; see
##   below).
##
## Two tiers, as the spike measured them. The coarse plan (kind, target, friend) is cheap,
## computed for every living enemy and cached until the next combat event: it is what the SR5
## icon shows, so the icon and the turn read the same function. Detail (aim, destination, odds)
## is computed only at decision time and for an intent Sacred Clarity revealed.
##
## The plan reads observable state only: positions, facing, HP, who has been seen casting this
## fight. No dice, no charge, nothing the player cannot see.
##
## #606 (Roadmap P3.4), owner rulings 2026-12-21, all PROVISIONAL: an archetype's special move
## (`CombatRules.enemy_abilities`) rides on the strike kind and keeps the strike icon. The
## breach-hound's Hamstring Lunge also reaches a target `enemy_lunge_reach` steps away when an
## open step beside it lets the hound leap in, so a lunge in reach plans as a strike, not an
## advance. An enemy holding a stolen item (Snatch) flees whatever its HP.
##
## #606 part 2 (owner rulings 2026-12-21, all PROVISIONAL). The boar's Gore Charge reaches like
## the lunge, down a clear straight line (`leap_cell`). The Bloodbellow's War Bellow is its own
## kind, `bellow`, shown with the call icon (a roar), chosen after a call and before a strike
## while the controller says a roar would rouse enough fellows (`CombatController.can_bellow`).
## The Jawbrace's Hold the Line rides on guard-ally and the bog wight's Grave Grip on the strike;
## both are the controller's to carry out.
##
## #612 (Roadmap P3.11, owner rulings 2026-12-21, numbers PROVISIONAL): flee becomes surrender.
## An archetype with "flee" in its set (only living, thinking foes; for now the Rift-Scavenger
## alone: the Mustered Bloodbellow is dead and never yields, owner 2026-12-21 item 88 (a)) plans
## `surrender` below the flee line: on its turn it drops its weapon and kneels
## in place (`CombatController.surrender`). It shows the flee icon; the read names the surrender.
## A thief carrying stolen loot never surrenders: it keeps running for its escape (`flee`).

const STRIKE := "strike"
## A strike whose target is out of reach this turn: the enemy walks toward it. It shows the
## strike icon, since closing in is how a strike begins.
const ADVANCE := "advance"
const HOLD := "hold"
const FLANK := "flank"
const GUARD_ALLY := "guard-ally"
const CALL := "call"
const FLEE := "flee"
## #606 part 2: the Bloodbellow's War Bellow. Not a seventh icon: it shows the call icon.
const BELLOW := "bellow"
## #612: a thinking foe's flee without stolen loot: it kneels where it stands. It shows the flee
## icon; the read says "surrender".
const SURRENDER := "surrender"
## The six SR5 icon kinds, in the order #630 drew them.
const COARSE_KINDS: Array[String] = [STRIKE, HOLD, FLANK, GUARD_ALLY, CALL, FLEE]
## #606 special-move handlers, named by an enemy action's `effect_payload.enemy_move`
## (`CombatRules.enemy_abilities`).
const MOVE_HAMSTRING_LUNGE := &"hamstring_lunge"
const MOVE_SNATCH := &"snatch"
const MOVE_HOLD_THE_LINE := &"hold_the_line"
const MOVE_WAR_BELLOW := &"war_bellow"
const MOVE_GRAVE_GRIP := &"grave_grip"
const MOVE_GORE_CHARGE := &"gore_charge"
## The anatomy location a Hamstring Lunge bites.
const LUNGE_LOCATION := "leg"

## Gate T-2 only (owner, 2026-12-15): its harness pins enemies to the AI the gate was ratified
## against, the first living party member. Never set in play; `reset()` leaves it alone.
var first_member_targeting := false
var _controller: CombatController
var _revision := 0
## combat_id -> {"revision": int, "plan": Dictionary}
var _cache: Dictionary = {}
## combat_id -> true for every combatant seen resolving a cast this fight (the "caster" term).
var _seen_casting: Dictionary = {}
## combat_id -> true for every enemy that has called: one call per enemy per fight.
var _called: Dictionary = {}
## The battlefield's `board_revision()` when the cache was last keyed. A board write that emits
## no combat event (a scripted displacement, a fixture) still dirties every plan.
var _board_write := -1
## Per-revision board facts shared by every enemy's plan.
var _board_revision := -1
var _cells: Dictionary = {}  ## combat_id -> Vector2i, for every living combatant on cells
var _threatened: Array[BattleActor] = []
## Plans computed and plans served from the cache since `reset_counters()` (benchmark seam).
var computed := 0
var cache_hits := 0


func configure(controller: CombatController) -> void:
	_controller = controller
	reset()


## A new fight: nobody has cast or called yet.
func reset() -> void:
	_revision += 1
	_cache.clear()
	_seen_casting.clear()
	_called.clear()


func reset_counters() -> void:
	computed = 0
	cache_hits = 0


## Any change to the board dirties every cached plan; the controller calls this before each
## event's snapshot, so a snapshot never shows a plan older than the state it describes.
func invalidate() -> void:
	_revision += 1


## The controller's resolved actions, read for the one fact a plan cannot see on the board:
## who has cast. Called before the event's snapshot is taken.
func observe(event: CombatEvent) -> void:
	if event.type != &"action_resolved" or event.actor_id.is_empty():
		return
	if int(event.data.get("verb", -1)) == CombatAction.Verb.CAST:
		_seen_casting[event.actor_id] = true


func mark_called(enemy: BattleActor) -> void:
	_called[enemy.combat_id] = true
	invalidate()


func has_called(enemy: BattleActor) -> bool:
	return _called.has(enemy.combat_id)


func seen_casting(actor: BattleActor) -> bool:
	return actor != null and _seen_casting.has(actor.combat_id)


## The icon kind for one enemy now: `""` when it has no plan.
func coarse_kind(enemy: BattleActor, locked: Dictionary = {}) -> String:
	return coarse_of(cached_plan(enemy, locked))


static func coarse_of(plan: Dictionary) -> String:
	var kind := str(plan.get("kind", ""))
	if kind == BELLOW:
		return CALL
	if kind == SURRENDER:
		return FLEE
	return STRIKE if kind == ADVANCE else kind


## The coarse plan, served from the cache while no event and no board write has changed it.
func cached_plan(enemy: BattleActor, locked: Dictionary = {}) -> Dictionary:
	if enemy == null:
		return {}
	_sync_board()
	var entry: Dictionary = _cache.get(enemy.combat_id, {})
	if int(entry.get("revision", -1)) == _revision:
		cache_hits += 1
		return entry["plan"]
	var plan := plan(enemy, locked)
	_cache[enemy.combat_id] = {"revision": _revision, "plan": plan}
	return plan


## A cached kind from another planner (a class-kit enemy's KitAI step), under the same
## invalidation as every other plan: `compute` takes the enemy and returns its kind.
func cached_value(enemy: BattleActor, compute: Callable) -> String:
	_sync_board()
	var entry: Dictionary = _cache.get(enemy.combat_id, {})
	if int(entry.get("revision", -1)) == _revision:
		cache_hits += 1
		return str(entry["plan"].get("kind", ""))
	computed += 1
	var kind := str(compute.call(enemy))
	_cache[enemy.combat_id] = {"revision": _revision, "plan": {"kind": kind}}
	return kind


## A fresh coarse plan: `{kind, target_id}`, plus `friend_id` for guard-ally. `locked` is a
## Sacred Clarity read; its kind holds while it stays possible (ruling 2, 2026-10-29).
func plan(enemy: BattleActor, locked: Dictionary = {}) -> Dictionary:
	computed += 1
	_sync_board()
	if enemy == null or not enemy.is_alive() or _controller == null:
		return {}
	var party := _living(_controller.allies)
	if party.is_empty() or _controller.action_by_id(&"enemy-strike") == null:
		return {}
	_read_board()
	var has_cells := bool(_controller.battlefield.capabilities().get("cells", false))
	if not locked.is_empty():
		var kept := _keep_locked(enemy, locked, party, has_cells)
		if not kept.is_empty():
			return kept
	var intents := intents_of(enemy)
	if has_cells and _controller.holds_loot(enemy):
		return {"kind": FLEE, "target_id": _id(_nearest(enemy, party))}
	if has_cells and surrenders(enemy):
		return {"kind": SURRENDER, "target_id": ""}
	if intents.has(CALL) and not has_called(enemy) and _controller.can_call(enemy):
		return {"kind": CALL, "target_id": ""}
	if has_cells and _controller.can_bellow(enemy):
		return {"kind": BELLOW, "target_id": ""}
	var target := best_target(enemy, party)
	if in_reach(enemy, target) or not has_cells:
		# Zone fights keep their attack-or-pass behaviour: there is nowhere to move.
		return {"kind": STRIKE, "target_id": _id(target)}
	if leap_cell(enemy, target) != null:
		return {"kind": STRIKE, "target_id": _id(target)}
	if intents.has(GUARD_ALLY):
		var friend := threatened_friend(enemy)
		if friend != null:
			return {"kind": GUARD_ALLY, "target_id": _id(_nearest(friend, party)), "friend_id": _id(friend)}
	if intents.has(HOLD) and beyond_reach(enemy, target):
		return {"kind": HOLD, "target_id": _id(target)}
	if intents.has(FLANK):
		return {"kind": FLANK, "target_id": _id(target)}
	return {"kind": ADVANCE, "target_id": _id(target)}


## A revealed intent keeps its kind until it becomes impossible. A strike's approach still
## follows the board, as it always has: in reach it strikes, out of reach it walks.
func _keep_locked(enemy: BattleActor, locked: Dictionary, party: Array[BattleActor], has_cells: bool) -> Dictionary:
	var kind := str(locked.get("kind", ""))
	var target := _controller.actor_by_id(StringName(str(locked.get("target_id", ""))))
	var target_held := target != null and target.is_alive() and _controller.allies.has(target)
	match kind:
		STRIKE, ADVANCE:
			if not target_held:
				return {}
			var strikes := in_reach(enemy, target) or not has_cells or leap_cell(enemy, target) != null
			return {"kind": STRIKE if strikes else ADVANCE, "target_id": _id(target)}
		FLANK, HOLD:
			return {"kind": kind, "target_id": _id(target)} if target_held and has_cells else {}
		GUARD_ALLY:
			var friend := _controller.actor_by_id(StringName(str(locked.get("friend_id", ""))))
			if friend == null or not friend.is_alive() or not _controller.enemies.has(friend) or not has_cells:
				return {}
			return {"kind": GUARD_ALLY, "target_id": _id(_nearest(friend, party)), "friend_id": _id(friend)}
		CALL:
			return {"kind": CALL, "target_id": ""} if not has_called(enemy) and _controller.can_call(enemy) else {}
		BELLOW:
			return {"kind": BELLOW, "target_id": ""} if has_cells and _controller.can_bellow(enemy) else {}
		FLEE:
			# #612: only a thief holding loot still runs.
			if not has_cells or not _controller.holds_loot(enemy):
				return {}
			return {"kind": FLEE, "target_id": _id(_nearest(enemy, party))}
		SURRENDER:
			return {"kind": SURRENDER, "target_id": ""} if has_cells and surrenders(enemy) else {}
	return {}


## #612: whether `enemy` would surrender now: "flee" is in its set, it is below the flee line, and
## it carries no stolen loot (a thief with loot keeps running).
func surrenders(enemy: BattleActor) -> bool:
	return (
		enemy != null and intents_of(enemy).has(FLEE) and below_flee_line(enemy)
		and not _controller.holds_loot(enemy)
	)


## #606: the archetype's special move, or null when it has none (or its action is not in play).
func ability_of(enemy: BattleActor) -> CombatAction:
	var rules := _controller.rules if _controller != null else null
	if rules == null or enemy == null or enemy.archetype_id.is_empty():
		return null
	var action_id := str(rules.enemy_abilities.get(String(enemy.archetype_id), ""))
	if action_id.is_empty():
		return null
	return _controller.action_by_id(StringName(action_id))


## The handler a special-move action names (`effect_payload.enemy_move`), `&""` for none.
static func move_of(action: CombatAction) -> StringName:
	return StringName(str(action.effect_payload.get("enemy_move", ""))) if action != null else &""


## #606 Hamstring Lunge: the open step beside `target` the enemy leaps to, when the target stands
## beyond reach but within `enemy_lunge_reach` steps and still has an unhurt leg to bite. Null
## when the move does not apply. Board reads only (cells, occupancy, anatomy, injuries); whether
## the bite's aim is legal from that step is the controller's detail plan.
func lunge_cell(enemy: BattleActor, target: BattleActor) -> Variant:
	var action := ability_of(enemy)
	if move_of(action) != MOVE_HAMSTRING_LUNGE or not lunge_bites(target):
		return null
	if not _cells.has(enemy.combat_id) or not _cells.has(target.combat_id):
		return null
	var board := _controller.battlefield
	if not board.has_method("cell_query"):
		return null
	var origin: Vector2i = _cells[enemy.combat_id]
	var aim: Vector2i = _cells[target.combat_id]
	var reach := _controller.rules.enemy_lunge_reach if _controller.rules != null else 0
	var distance := GridMetric.distance(origin, aim)
	if distance <= 1 or distance > reach:
		return null
	var best: Variant = null
	var best_steps := 0
	for cell: Vector2i in GridMetric.ring(aim, 1):
		var steps := GridMetric.distance(origin, cell)
		if steps < 1 or steps > reach - 1:
			continue
		var query: Dictionary = board.call("cell_query", cell)
		if not bool(query.get("allowed", false)) or not bool(query.get("passable", false)):
			continue
		if not StringName(str(query.get("occupant_id", ""))).is_empty():
			continue
		if best == null or steps < best_steps:
			best = cell
			best_steps = steps
	return best


## #606: the step a leaping special move (Hamstring Lunge, Gore Charge) lands on to strike
## `target` this turn from beyond reach, or null when the enemy has no such move or it does not
## apply on this board.
func leap_cell(enemy: BattleActor, target: BattleActor) -> Variant:
	match move_of(ability_of(enemy)):
		MOVE_HAMSTRING_LUNGE:
			return lunge_cell(enemy, target)
		MOVE_GORE_CHARGE:
			return gore_cell(enemy, target)
	return null


## #606 part 2 Gore Charge: the step just short of `target` on a straight line from the boar,
## when the target stands 2 to `enemy_gore_reach` steps away on one of the grid's straight lines
## and every step up to it is open ground. Null otherwise: adjacent is a plain strike, and a
## crooked or cluttered line is no charge.
func gore_cell(enemy: BattleActor, target: BattleActor) -> Variant:
	if move_of(ability_of(enemy)) != MOVE_GORE_CHARGE or target == null or not target.is_alive():
		return null
	if not _cells.has(enemy.combat_id) or not _cells.has(target.combat_id):
		return null
	var board := _controller.battlefield
	if not board.has_method("cell_query"):
		return null
	var origin: Vector2i = _cells[enemy.combat_id]
	var aim: Vector2i = _cells[target.combat_id]
	var reach := _controller.rules.enemy_gore_reach if _controller.rules != null else 0
	var distance := GridMetric.distance(origin, aim)
	if distance < 2 or distance > reach:
		return null
	var step := GridMetric.straight_step(origin, aim)
	if step == Vector2i.ZERO:
		return null
	for passed: int in range(1, distance):
		var query: Dictionary = board.call("cell_query", origin + step * passed)
		if not bool(query.get("allowed", false)) or not bool(query.get("passable", false)):
			return null
		if not StringName(str(query.get("occupant_id", ""))).is_empty():
			return null
	return aim - step


## Whether `target` has a leg a Hamstring Lunge can still hurt: authored, and not injured yet.
static func lunge_bites(target: BattleActor) -> bool:
	return (
		target != null and target.is_alive() and target.anatomy.has(LUNGE_LOCATION)
		and not target.injuries.has(LUNGE_LOCATION)
	)


## The archetype's intents beyond strike (`CombatRules.enemy_intent_sets`).
func intents_of(enemy: BattleActor) -> PackedStringArray:
	var rules := _controller.rules
	if rules == null or enemy.archetype_id.is_empty():
		return PackedStringArray()
	return PackedStringArray(rules.enemy_intent_sets.get(String(enemy.archetype_id), []))


func below_flee_line(enemy: BattleActor) -> bool:
	var fraction := _controller.rules.enemy_flee_hp_fraction if _controller.rules != null else 0.0
	return float(enemy.hp) < float(enemy.max_hp) * fraction


## The threat score: in reach, then lowest HP, then a caster, then isolated, then flanked by
## this enemy, then party order. Deterministic: ties end on the party's own order.
func best_target(enemy: BattleActor, party: Array[BattleActor]) -> BattleActor:
	if first_member_targeting:
		return party[0] if not party.is_empty() else null
	var best: BattleActor = null
	var best_key: Array = []
	for index: int in party.size():
		var member := party[index]
		var key := [
			0 if in_reach(enemy, member) else 1,
			member.hp,
			0 if seen_casting(member) else 1,
			0 if _isolated(member, party) else 1,
			0 if _flanks(enemy, member) else 1,
			index,
		]
		if best == null or key < best_key:
			best = member
			best_key = key
	return best


## Whether `enemy` could strike `target` from where it stands, by the strike's own targeting.
## Distance rules a melee strike out before the full query runs.
func in_reach(enemy: BattleActor, target: BattleActor) -> bool:
	if target == null:
		return false
	var action := _controller.action_by_id(&"enemy-strike")
	if action == null:
		return false
	if action.target_profile == &"melee" and _cells.has(enemy.combat_id) and _cells.has(target.combat_id):
		if GridMetric.distance(_cells[enemy.combat_id], _cells[target.combat_id]) > 1:
			return false
	return bool(_controller.battlefield.target_query(enemy, target, action.target_profile).get("allowed", false))


## No move and strike can reach `target` this turn: farther than the walk plus one step.
func beyond_reach(enemy: BattleActor, target: BattleActor) -> bool:
	if not _cells.has(enemy.combat_id) or not _cells.has(target.combat_id):
		return false
	return GridMetric.distance(_cells[enemy.combat_id], _cells[target.combat_id]) > move_cells(enemy) + 1


func move_cells(enemy: BattleActor) -> int:
	var rules := _controller.rules
	var per_cell := maxi(1, rules.move_ct_cost if rules != null else 1)
	return int(_controller.enemy_move_budget(enemy) / per_cell)


## Guard-ally's friend: a living fellow enemy within `enemy_guard_ally_radius` that a party
## member stands within `enemy_threat_distance` of. Lowest HP first, then a caster, then the
## nearest, then roster order.
func threatened_friend(enemy: BattleActor) -> BattleActor:
	if not _cells.has(enemy.combat_id):
		return null
	var origin: Vector2i = _cells[enemy.combat_id]
	var radius := _controller.rules.enemy_guard_ally_radius if _controller.rules != null else 0
	var best: BattleActor = null
	var best_key: Array = []
	for friend: BattleActor in _threatened:
		if friend == enemy:
			continue
		var distance := GridMetric.distance(origin, _cells[friend.combat_id])
		if distance > radius:
			continue
		var key := [friend.hp, 0 if seen_casting(friend) else 1, distance, _controller.enemies.find(friend)]
		if best == null or key < best_key:
			best = friend
			best_key = key
	return best


## Positions, and which enemies a party member presses, read once per revision.
## A board write since the cache was keyed dirties it, as an event does.
func _sync_board() -> void:
	if _controller == null or _controller.battlefield == null:
		return
	var write := _controller.battlefield.board_revision()
	if write != _board_write:
		_board_write = write
		_revision += 1


func _read_board() -> void:
	if _board_revision == _revision:
		return
	_board_revision = _revision
	_cells.clear()
	_threatened.clear()
	var board := _controller.battlefield
	if not bool(board.capabilities().get("cells", false)):
		return
	for actor: BattleActor in _controller.allies + _controller.enemies:
		if not actor.is_alive():
			continue
		var described: Dictionary = board.describe_position(board.position_of(actor))
		if described.has("cell"):
			_cells[actor.combat_id] = described["cell"]
	var threat := _controller.rules.enemy_threat_distance if _controller.rules != null else 0
	for friend: BattleActor in _controller.enemies:
		if not _cells.has(friend.combat_id):
			continue
		for member: BattleActor in _controller.allies:
			if _cells.has(member.combat_id) and GridMetric.distance(
				_cells[friend.combat_id], _cells[member.combat_id]
			) <= threat:
				_threatened.append(friend)
				break


func _isolated(member: BattleActor, party: Array[BattleActor]) -> bool:
	if not _cells.has(member.combat_id):
		return false
	var spacing := _controller.rules.enemy_isolation_distance if _controller.rules != null else 0
	for other: BattleActor in party:
		if other != member and _cells.has(other.combat_id) and GridMetric.distance(
			_cells[member.combat_id], _cells[other.combat_id]
		) <= spacing:
			return false
	return true


## Whether `enemy`, where it stands, is off `target`'s front: the grid's flank rule.
func _flanks(enemy: BattleActor, target: BattleActor) -> bool:
	return _controller.battlefield.flank_bonus(enemy, target) > 0


func _nearest(origin: BattleActor, group: Array[BattleActor]) -> BattleActor:
	if not _cells.has(origin.combat_id):
		return group[0] if not group.is_empty() else null
	var best: BattleActor = null
	var best_distance := 0
	for member: BattleActor in group:
		if not _cells.has(member.combat_id):
			continue
		var distance := GridMetric.distance(_cells[origin.combat_id], _cells[member.combat_id])
		if best == null or distance < best_distance:
			best = member
			best_distance = distance
	return best if best != null else group[0]


static func _living(group: Array[BattleActor]) -> Array[BattleActor]:
	var result: Array[BattleActor] = []
	for actor: BattleActor in group:
		if actor != null and actor.is_alive():
			result.append(actor)
	return result


static func _id(actor: BattleActor) -> String:
	return String(actor.combat_id) if actor != null else ""
