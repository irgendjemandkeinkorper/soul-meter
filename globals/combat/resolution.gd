class_name Resolution
extends RefCounted

## Deterministic combat resolution shared by forecast, replay, AI, and execution.
##
## This object never applies its returned writes. Callers may show them as a forecast or apply
## them later; both consumers receive the result of this one function. All inputs and outputs are
## plain dictionaries so they can be copied into saves and action logs without scene-tree state.

## PROVISIONAL FR-105a BALANCE VALUES (amendment §1.1).
## Keep the complete positional damage/hit table here so the required sweep review can retune it
## without searching through the resolver or battlefield consumers.
const PROVISIONAL_HEIGHT_DAMAGE_PER_STEP := 0.10
const PROVISIONAL_FACING_RULES := {
	&"front": {"damage_multiplier": 1.00, "hit_bonus": 0},
	&"side": {"damage_multiplier": 1.10, "hit_bonus": 8},
	&"back": {"damage_multiplier": 1.25, "hit_bonus": 15},
}
## PROVISIONAL to-hit curve (#169 owner ruling 2026-08-24, sweep candidate B — see
## tools/to_hit_sweep.gd and docs/gate-t2-evidence.md). Applies ONLY when the caller opts in
## via `to_hit_enabled` (grid combat provides positional context; legacy zone combat stays
## auto-hit). hit% = clamp(base + facing hit_bonus + height_mod_per_step * signed steps, lo, hi).
const PROVISIONAL_TO_HIT := {
	"base": 70,
	"height_mod_per_step": 4,
	# owner 2026-08-24: + (attacker Edge - defender Edge) x 2%. The stat kept the
	# ruling's magnitude and lost its name: DRAMGID calls it Alacrity (#283).
	"alacrity_mod_per_point": 2,
	# F3c §4.1 (docs/architecture-chargen-dramgid.md), built in calling and measures S3: a weapon
	# attack adds (ARMS % − 40) / 2, rounded down. 40 is the implicit baseline every fight played
	# at before, so a unit without a Kit skill (enemies, authored companions) adds nothing.
	"arms_baseline_percent": 40,
	"arms_percent_per_point": 2,
	"clamp_lo": 5,
	"clamp_hi": 95,
	# PROVISIONAL physical visibility terms (called-shots design, 2026-09-19). Applied only when
	# the controller marks the shot applicable (ranged, non-spell attack); never for Blinded,
	# whose accepted behavior is the facing restriction, not a second percentage term.
	"visibility_dim_pp": -10,
	"visibility_obscured_pp": -25,
}

## PROVISIONAL critical hits (owner 2026-11-02, item 33: "add a provisional crit"). A landed
## to-hit roll in the lowest tenth of the hit chance is a critical, and the target takes 1.5x
## the damage it would otherwise take (applied after mitigation, by `critical_damage()`). Only
## rolled hits can crit: an auto-hit, a forced hit or an on-hit preview cannot. Balance pending.
const PROVISIONAL_CRITICAL := {
	"chance_fraction": 0.1,
	"damage_multiplier": 1.5,
}


## The highest hit roll that is still a critical for `hit_chance` (never below 1).
static func critical_threshold(hit_chance: int) -> int:
	return maxi(1, int(floor(float(hit_chance) * float(PROVISIONAL_CRITICAL["chance_fraction"]))))


## The damage a target takes from a hit after mitigation: 1.5x (rounded) when it is a critical.
static func critical_damage(mitigated: int, critical: bool) -> int:
	if not critical or mitigated <= 0:
		return mitigated
	return roundi(float(mitigated) * float(PROVISIONAL_CRITICAL["damage_multiplier"]))


## Data-only explanation of the existing curve. Values are percentage points,
## not damage multipliers; constructing this record never rolls or mutates state.
## The weapon-skill term of a weapon attack's hit chance (F3c §4.1): 0 at the 40% baseline.
static func arms_bonus(arms_percent: float) -> int:
	return floori(
		(arms_percent - float(PROVISIONAL_TO_HIT["arms_baseline_percent"]))
		/ float(PROVISIONAL_TO_HIT["arms_percent_per_point"])
	)


static func accuracy_breakdown(context: Dictionary) -> Dictionary:
	var enabled := bool(context.get("to_hit_enabled", false))
	var unit := _dictionary(context.get("unit", {}))
	var target := _dictionary(context.get("target", {}))
	var facing := _dictionary(context.get("facing", {}))
	var positioning := positional_modifiers(
		int(context.get("height_advantage_steps", 0)), StringName(facing.get("id", &"front"))
	)
	var base := int(PROVISIONAL_TO_HIT["base"]) if enabled else 100
	var modifiers: Array[Dictionary] = []
	if enabled:
		modifiers = [
			{"id": "alacrity", "label": "Alacrity", "percentage_points":
				(int(unit.get("alacrity", 0)) - int(target.get("alacrity", 0)))
				* int(PROVISIONAL_TO_HIT["alacrity_mod_per_point"])},
			{"id": "facing", "label": "Facing", "percentage_points": int(positioning["hit_bonus"])},
			{"id": "height", "label": "Height", "percentage_points":
				int(context.get("height_advantage_steps", 0)) * int(PROVISIONAL_TO_HIT["height_mod_per_step"])},
		]
		# The Kit's ARMS skill, on weapon attacks only; a unit without one carries no key.
		if unit.has("arms_percent") and not bool(_dictionary(context.get("ability", {})).get("is_spell", false)):
			modifiers.append({"id": "arms", "label": str(unit.get("arms_label", "Arms")),
				"percentage_points": arms_bonus(float(unit["arms_percent"]))})
		var visibility := _dictionary(context.get("visibility", {}))
		var level := StringName(str(visibility.get("level", "clear")))
		if bool(visibility.get("applies", false)) and level != &"clear":
			modifiers.append({"id": "visibility", "label": "Visibility: %s" % level,
				"percentage_points": int(PROVISIONAL_TO_HIT.get("visibility_%s_pp" % level, 0))})
		var aim := _aim(context)
		if not aim.is_empty() and bool(aim.get("allowed", false)):
			modifiers.append({"id": "aim", "label": "Aim: %s" % str(aim.get("display_name", "")),
				"percentage_points": -int(aim.get("accuracy_penalty", 0))})
		# Discipline footing (S4, DisciplineProfile): the controller lists it only for this height.
		for footing_term: Variant in context.get("discipline_accuracy_modifiers", []):
			if footing_term is Dictionary:
				modifiers.append((footing_term as Dictionary).duplicate())
		# Attacker injuries: action-specific terms the controller lists only for eligible attacks.
		for injury_term: Variant in context.get("attacker_injury_modifiers", []):
			if injury_term is Dictionary:
				modifiers.append({"id": "injury", "label": str((injury_term as Dictionary).get("label", "Injury")),
					"percentage_points": int((injury_term as Dictionary).get("percentage_points", 0))})
		# Ancestry Signature terms the controller lists (Greed for Truth, owner item 53).
		for signature_term: Variant in context.get("signature_modifiers", []):
			if signature_term is Dictionary:
				var term := signature_term as Dictionary
				modifiers.append({"id": str(term.get("id", "signature")), "label": str(term.get("label", "Signature")),
					"percentage_points": int(term.get("percentage_points", 0))})
	var raw := base
	for modifier: Dictionary in modifiers:
		raw += int(modifier["percentage_points"])
	var chance := clampi(raw, int(PROVISIONAL_TO_HIT["clamp_lo"]), int(PROVISIONAL_TO_HIT["clamp_hi"])) if enabled else 100
	var guaranteed := not enabled or bool(unit.get("hit", false))
	return {
		"enabled": enabled, "base": base, "modifiers": modifiers,
		"unclamped_chance": raw, "hit_chance": chance,
		"clamp_adjustment": chance - raw,
		"minimum": int(PROVISIONAL_TO_HIT["clamp_lo"]) if enabled else 100,
		"maximum": int(PROVISIONAL_TO_HIT["clamp_hi"]) if enabled else 100,
		"guaranteed": guaranteed,
		"effective_hit_chance": 100 if guaranteed else chance,
	}


## Hypothetical landed damage for presentation. The caller's accuracy and cast
## risks still come from resolve(context); this copy never changes committed rolls.
static func preview_on_hit(context: Dictionary) -> Dictionary:
	var preview := context.duplicate(true)
	var unit := _dictionary(preview.get("unit", {})).duplicate(true)
	unit["hit"] = true
	preview["unit"] = unit
	preview["fizzle_percent_override"] = 0.0
	return resolve(preview)


## The Soul an overreach of `amount` costs after the context's `overreach_discount` (Ghorr's
## Scar-Banked, 0.25): rounded down, never below 1. Unchanged with no discount.
static func discounted_overreach(amount: int, context: Dictionary) -> int:
	var discount := clampf(float(context.get("overreach_discount", 0.0)), 0.0, 1.0)
	if amount <= 0 or discount <= 0.0:
		return amount
	return maxi(floori(amount * (1.0 - discount)), 1)


static func resolve(context: Dictionary) -> Dictionary:
	var aim := _aim(context)
	if not aim.is_empty() and not bool(aim.get("allowed", false)):
		return aim.duplicate(true)
	var unit: Dictionary = _dictionary(context.get("unit", {}))
	var ability: Dictionary = _dictionary(context.get("ability", {}))
	var target: Dictionary = _dictionary(context.get("target", {}))
	if ability.is_empty():
		return _blocked(&"ability", "Unknown combat ability.", {"type": "known_ability"})

	var ability_id := str(ability.get("id", ""))
	var element_id := ElementWheel.normalize(ability.get("element_id", ""))
	if ElementsData.element(element_id).id.is_empty():
		return _blocked(
			&"unknown_element",
			"Ability %s has an element that is not on the Wheel." % ability_id,
			{"type": "known_element", "element_id": String(element_id)}
		)

	var elements := _ability_elements(ability, element_id)
	var magnitude := ElementWheel.normalize(ability.get("magnitude", &"note"))
	# Composition is resolved without caster state so it cannot fall back to an autoload. The
	# casting gate is then queried explicitly with the caller-provided, data-only context.
	var composition := CompositionResolver.resolve(elements, magnitude)
	if not composition.is_resolved():
		return _blocked(
			composition.failure_id,
			"Ability %s has an invalid element composition." % ability_id,
			{"type": "valid_composition"}
		)

	var caster_context: Dictionary = _dictionary(context.get("caster_context", {})).duplicate(true)
	var harmony := int(unit.get("harmony", caster_context.get("harmony", 0)))
	var casting_gate := CastingGate.query(composition, harmony, caster_context)
	if not bool(casting_gate.get("allowed", false)):
		return _blocked(
			StringName(casting_gate.get("blocked_by", &"casting_gate")),
			str(casting_gate.get("message", "The ability cannot be cast.")),
			_dictionary(casting_gate.get("nearest_unblock", {}))
		)

	var target_element := ElementWheel.normalize(target.get("element_id", ""))
	var is_spell := bool(ability.get("is_spell", false))
	# Owner item 74 (a), 2026-12-11: a weapon attack (no spell, no authored element) neither
	# reads, charges nor detonates tile charge (`docs/ideas/martial-combat-rules.md`). The
	# controller's neutral element fallback is an implementation detail, not Sul membership.
	var mundane := bool(ability.get("mundane", false)) and not is_spell
	# Composition already identifies the damage-bearing components. Utility spells
	# retain their effects and costs; a mundane weapon is not made harmless by its label.
	var direct_damage_enabled := (
		(not is_spell or not composition.damage_components.is_empty())
		and not bool(ability.get("no_damage", false))
	)
	var fizzle_percent := 0.0
	var fizzle_roll := 0
	var fizzled := false
	var fizzle_overridden := false
	var fizzle_tone_relief := 0.0
	var fizzle_resonance := 0.0
	# Owner item 51 (d): a caster standing in a Hushwarden's field pays its tax — more fizzle, and
	# more Soul on a cast that already costs Soul. The controller names the tax per caster cell.
	var hush_tax: Dictionary = _dictionary(context.get("hush_tax", {}))
	var hush_fizzle_tax := maxf(float(hush_tax.get("fizzle_pp", 0.0)), 0.0) if is_spell else 0.0
	var hush_soul_tax := maxi(int(hush_tax.get("soul", 0)), 0) if is_spell else 0
	if is_spell:
		fizzle_percent = _fizzle_percent(context, composition, magnitude)
		fizzle_tone_relief = maxf(
			_fizzle_percent(context, composition, magnitude, false) - fizzle_percent, 0.0
		)
		# Deep Breath (owner 2026-12-21): a flat fizzle cost the caster's trait carries.
		var build_fizzle := maxf(float(_dictionary(context.get("fizzle", {})).get("build_fizzle", 0.0)), 0.0)
		fizzle_percent = clampf(fizzle_percent + hush_fizzle_tax + build_fizzle, 0.0, 100.0)
		# §4.3: the forecast names the held Tone as "Resonance N%". An Untrained Tone reads
		# intuition × 8; the learned part (tone_bonus) sits on top of it.
		var fizzle_inputs: Dictionary = _dictionary(context.get("fizzle", {}))
		fizzle_resonance = (
			float(int(fizzle_inputs.get("pitch", 2)) * 8) + float(fizzle_inputs.get("tone_bonus", 0.0))
		)
		# Seam v2: a class resource may pin the fizzle chance (Flamebinder's banked failure spends
		# for a guaranteed cast = 0). Same context at forecast and commit, so both see the pin.
		if context.has("fizzle_percent_override"):
			fizzle_percent = clampf(float(context.get("fizzle_percent_override", fizzle_percent)), 0.0, 100.0)
			fizzle_overridden = true
			fizzle_tone_relief = 0.0
			hush_fizzle_tax = 0.0
		fizzle_roll = _deterministic_fizzle_roll(context, ability_id, unit, target)
		fizzled = fizzle_roll <= fizzle_percent
	# Nole's Tense (owner item 53): a readied Vael rolls one failed roll again and keeps the new
	# one. The fizzle comes first; a working that no longer fizzles can still reroll nothing else.
	var rerolled: Dictionary = {}
	var reroll_failure := bool(context.get("reroll_failure", false))
	if fizzled and reroll_failure and not fizzle_overridden:
		var first_fizzle := fizzle_roll
		fizzle_roll = _deterministic_reroll(context, "fizzle", ability_id, unit, target)
		fizzled = fizzle_roll <= fizzle_percent
		rerolled = {"roll": "fizzle", "first": first_fizzle, "second": fizzle_roll}
	# Second Casting (#285 slice 4): the resource offers to turn THIS fizzle into a success after
	# the fact. Same context at forecast and commit, so both read the conversion.
	var second_cast := false
	if fizzled and bool(context.get("second_casting", false)):
		fizzled = false
		second_cast = true

	var breath_cost := maxi(int(ability.get("breath_cost", ability.get("mp_cost", 0))), 0)
	var breath_before := maxi(int(unit.get("breath", 0)), 0)
	var breath_spent := mini(breath_cost, breath_before) if is_spell else 0
	var soul_overreach := maxi(breath_cost - breath_spent, 0) if is_spell else 0
	# Vaerin's The Fading (owner item 53): a Shelved Year pays the overreach in place of Soul.
	var fading_year := soul_overreach > 0 and bool(context.get("fading_year", false))
	if fading_year:
		soul_overreach = 0
	# Ghorr's Scar-Banked (owner item 53): the first overreach each battle costs less Soul.
	var overreach_discounted := soul_overreach > 0 and float(context.get("overreach_discount", 0.0)) > 0.0
	soul_overreach = discounted_overreach(soul_overreach, context)
	var soul_before := maxf(float(context.get("soul_meter", 0.0)), 0.0)
	var soul_required := soul_overreach + (hush_soul_tax if soul_overreach > 0 else 0)
	if is_spell and soul_before < float(soul_required):
		return _blocked(
			&"soul",
			"Requires %d Soul after Breath." % soul_required,
			{
				"type": &"soul",
				"minimum": soul_required,
				"delta": float(soul_required) - soul_before,
			}
		)

	var weather := Weather.from_dict(_dictionary(context.get("weather", {})))
	var source_tile_data: Dictionary = _dictionary(context.get("source_tile", {}))
	var target_tile_data: Dictionary = _dictionary(context.get("target_tile", {}))
	var source_tile := TileState.from_dict(source_tile_data)
	var target_tile := TileState.from_dict(target_tile_data)
	if weather.weather_hush:
		# Weather owns global Hush; TileState owns the actual suppression rules. Applying Hush to
		# these private clones reuses those rules without mutating or reimplementing either object.
		source_tile.hush = true
		target_tile.hush = true

	var wheel_distance := ElementWheel.distance(element_id, target_element)
	var relation := ElementMatrix.relation(element_id, target_element)
	var matrix_multiplier := float(
		ability.get("matrix_multiplier", ElementMatrix.damage_multiplier(element_id, target_element))
	)
	var facing: Dictionary = _dictionary(context.get("facing", {}))
	var positioning := positional_modifiers(
		int(context.get("height_advantage_steps", 0)),
		StringName(facing.get("id", &"front")),
	)
	var height_multiplier := float(positioning["height_multiplier"])
	var facing_multiplier := float(positioning["facing_multiplier"])
	var hit_bonus := int(positioning["hit_bonus"])
	var tile_multiplier := 1.0 if mundane else source_tile.action_multiplier(element_id)
	var to_hit_enabled := bool(context.get("to_hit_enabled", false))
	var accuracy := accuracy_breakdown(context)
	var hit_chance := int(accuracy["hit_chance"])
	var hit_roll := 0
	var hit := true
	if to_hit_enabled:
		if bool(unit.get("hit", false)):
			hit = true
		else:
			hit_roll = _deterministic_hit_roll(context, ability_id, unit, target)
			hit = hit_roll <= hit_chance
			if not hit and reroll_failure and rerolled.is_empty():
				var first_hit := hit_roll
				hit_roll = _deterministic_reroll(context, "hit", ability_id, unit, target)
				hit = hit_roll <= hit_chance
				rerolled = {"roll": "hit", "first": first_hit, "second": hit_roll}
	var critical := (
		to_hit_enabled and hit and not fizzled and hit_roll > 0
		and hit_roll <= critical_threshold(hit_chance)
	)
	var power := maxi(int(ability.get("power", 0)), 0)
	if not direct_damage_enabled:
		power = 0
	var attack_scale := maxf(float(unit.get("attack_scale", 1.0)), 0.0)
	var target_aftertones := _aftertones(target.get("aftertones", []))
	var tempo_before := int(unit.get("tempo", 0))
	var tempo_after := tempo_before
	var target_tempo_before := int(target.get("tempo", 0))
	var target_tempo_after := target_tempo_before
	var consumed_aftertone := false
	var consumed_note: Dictionary = {}
	var target_aftertones_before := target_aftertones.duplicate(true)
	var has_tham_bend := composition.rule_bends.has(&"creates_cover_anchors_aftertones")
	var has_khash_bend := composition.rule_bends.has(&"consumes_aftertone_for_burst")
	var has_zhem_bend := composition.rule_bends.has(&"cancels_and_zeroes_tempo")
	var has_khor_bend := composition.rule_bends.has(&"extends_durations_holds_notes") or composition.elements.has(&"khor")
	# PROVISIONAL R1: every successful elemental cast lays one centre-element Aftertone on the
	# target. The legacy ability keys remain optional overrides for authored exceptions only.
	var lays_aftertone := is_spell and not fizzled
	if ability.has("aftertone") or ability.has("aftertone_element"):
		lays_aftertone = bool(ability.get("aftertone", true)) and not fizzled
	# PROVISIONAL R3: the interim producer tracks the previous successful cast element.
	var previous_element := ElementWheel.normalize(unit.get("last_cast_element", ""))
	if is_spell:
		tempo_after = tempo_before + 1 if not fizzled and previous_element == element_id and previous_element != &"" else 0
	if direct_damage_enabled and not fizzled and has_khash_bend:
		for index: int in target_aftertones.size():
			if not bool(target_aftertones[index].get("anchored", false)):
				consumed_note = target_aftertones[index].duplicate(true)
				target_aftertones.remove_at(index)
				consumed_aftertone = true
				power += 1 # PROVISIONAL: absent vault burst magnitude, use +1.
				break
	if not fizzled and composition.triad_effect_id == &"everything_burns_at_once":
		var clearable := _aftertones(unit.get("aftertones", [])).size() + target_aftertones.size()
		power += clearable
	if not fizzled and has_zhem_bend:
		target_aftertones.clear()
		target_tempo_after = 0
	if lays_aftertone:
		var aftertone_element := ElementWheel.normalize(ability.get("aftertone_element", composition.center_element if composition.center_element != &"" else element_id))
		var aftertone_rounds := maxi(int(ability.get("aftertone_rounds", 2)), 1)
		target_aftertones.append({
			"owner_id": str(unit.get("id", "")),
			"element": aftertone_element,
			"remaining_rounds": aftertone_rounds,
			"held": false,
			"anchored": false,
		})
	if not fizzled and has_tham_bend:
		for aftertone: Dictionary in target_aftertones:
			aftertone["anchored"] = true
	var held_caster_aftertones := _aftertones(unit.get("aftertones", []))
	if not fizzled and has_khor_bend and not held_caster_aftertones.is_empty():
		# PROVISIONAL R2: Khor is caster-side and holds only the caster's most recent laying.
		held_caster_aftertones[held_caster_aftertones.size() - 1]["held"] = true

	var breakdown: Array[Dictionary] = [
		_step("power", "Power", float(power)),
		_step("attack_scale", "Attack scale", attack_scale),
		_step("element_matrix", "Element matrix: %s" % String(relation), matrix_multiplier),
		_step("height", "Height advantage", height_multiplier),
		_step("facing", "Facing: %s" % str(positioning["facing"]), facing_multiplier),
		_step("tile_charge", "Source tile charge", tile_multiplier),
	]
	if not fizzled and composition.triad_effect_id == &"everything_burns_at_once":
		var cinderfall_count := _aftertones(unit.get("aftertones", [])).size() + _aftertones(target.get("aftertones", [])).size()
		if cinderfall_count > 0:
			breakdown.append(_step("cinderfall_burst", "Cinderfall cleared Aftertones", float(cinderfall_count), "add"))
	if consumed_aftertone:
		breakdown.append(_step("aftertone_burst", "Khash Aftertone burst", 1.0, "add"))
	var scaled_damage := float(power) * attack_scale * matrix_multiplier
	scaled_damage *= height_multiplier
	scaled_damage *= facing_multiplier
	scaled_damage *= tile_multiplier

	var target_strike: Dictionary = {"allowed": true, "bonus_damage": 0}
	if not fizzled and hit and not target_tile.hush and not mundane:
		target_strike = target_tile.strike(element_id)
		if not bool(target_strike.get("allowed", false)):
			return _blocked(
				StringName(target_strike.get("blocked_by", &"tile_state")),
				str(target_strike.get("message", "The target tile rejects this strike.")),
				_dictionary(target_strike.get("nearest_unblock", {}))
			)
	var detonation_bonus := int(target_strike.get("bonus_damage", 0))
	if detonation_bonus != 0:
		breakdown.append(_step("detonation", "Target tile detonation", float(detonation_bonus), "add"))
	if to_hit_enabled:
		breakdown.append(_step(
			"to_hit", "To-hit: %d%% (rolled %d)" % [hit_chance, hit_roll],
			1.0 if hit else 0.0,
		))
	# Seam v2 hidden draw (Stormbearer Attribution): the resource hands over a table and a seed
	# key; the row is drawn from the same deterministic source as the fizzle/hit rolls, so the
	# forecast and the commit draw the same row. The FORECAST PANEL hides it ("?") unless
	# `reveal` is set; the calculation itself is identical either way.
	var hidden_draw := _dictionary(context.get("hidden_draw", {}))
	var draw_result: Dictionary = {}
	var draw_bonus := 0
	if direct_damage_enabled and not hidden_draw.is_empty() and not fizzled and hit:
		var rows: Array = hidden_draw.get("rows", []) if hidden_draw.get("rows") is Array else []
		if not rows.is_empty():
			var draw_roll := _deterministic_draw_roll(
				context, ability_id, unit, target, str(hidden_draw.get("seed_key", ""))
			)
			var row := _dictionary(rows[(draw_roll - 1) % rows.size()])
			# Named Storm (#285 slice 3): a second draw from a derived key; the higher row stands.
			var storm_row_id := ""
			if bool(hidden_draw.get("draw_twice_keep_higher", false)):
				var storm_roll := _deterministic_draw_roll(
					context, ability_id, unit, target, str(hidden_draw.get("seed_key", "")) + "|storm"
				)
				var storm_row := _dictionary(rows[(storm_roll - 1) % rows.size()])
				storm_row_id = str(storm_row.get("id", ""))
				if int(storm_row.get("bonus_damage", 0)) > int(row.get("bonus_damage", 0)):
					row = storm_row
					draw_roll = storm_roll
			# Steadier Hand (#285 slice 2): a lowest-row result draws once more from a derived
			# key, still deterministic, so forecast and commit agree. The second draw stands.
			var first_row_id := ""
			if bool(hidden_draw.get("redraw_lowest", false)) and _is_lowest_row(row, rows):
				first_row_id = str(row.get("id", ""))
				draw_roll = _deterministic_draw_roll(
					context, ability_id, unit, target, str(hidden_draw.get("seed_key", "")) + "|redraw"
				)
				row = _dictionary(rows[(draw_roll - 1) % rows.size()])
			# Grounded (#285 slice 3): a lowest row reads as the next one up.
			var grounded_from := ""
			if bool(hidden_draw.get("floor_lowest", false)) and _is_lowest_row(row, rows):
				var next_up := _next_row_up(row, rows)
				if not next_up.is_empty():
					grounded_from = str(row.get("id", ""))
					row = next_up
			draw_bonus = int(row.get("bonus_damage", 0))
			# Tuned Thunder (#285 slice 4): the storm's top row is its critical; it chains a second
			# draw from a derived key and adds that row's bonus too.
			var chained_row_id := ""
			if bool(hidden_draw.get("chain_top", false)) and _is_highest_row(row, rows):
				var chain_roll := _deterministic_draw_roll(
					context, ability_id, unit, target, str(hidden_draw.get("seed_key", "")) + "|thunder"
				)
				var chained := _dictionary(rows[(chain_roll - 1) % rows.size()])
				chained_row_id = str(chained.get("id", ""))
				draw_bonus += int(chained.get("bonus_damage", 0))
			draw_result = {
				"table_id": str(hidden_draw.get("table_id", "")),
				"seed_key": str(hidden_draw.get("seed_key", "")),
				"roll": draw_roll,
				"row_id": str(row.get("id", "")),
				"row": row.duplicate(true),
			}
			if not first_row_id.is_empty():
				draw_result["redrawn"] = true
				draw_result["first_row_id"] = first_row_id
			if not storm_row_id.is_empty():
				draw_result["storm_row_id"] = storm_row_id
			if not grounded_from.is_empty():
				draw_result["grounded_from"] = grounded_from
			if not chained_row_id.is_empty():
				draw_result["chained_row_id"] = chained_row_id
			breakdown.append(_step("hidden_draw", "Hidden draw: %s" % str(row.get("id", "?")), float(draw_bonus), "add"))
	# Debt of Arms (#285 slice 4): a flat bonus a class resource adds to one landed attack.
	var paid_bonus := 0
	if not fizzled and hit and direct_damage_enabled:
		paid_bonus = int(context.get("bonus_damage", 0))
		if paid_bonus != 0:
			breakdown.append(_step("bonus_damage", "Debt of Arms", float(paid_bonus), "add"))
	# Character build (owner 2026-12-21): Heavy Hand and Company Brat on a landed weapon hit.
	var trait_bonus := 0
	if not is_spell and not fizzled and hit and direct_damage_enabled:
		trait_bonus = maxi(int(ability.get("trait_damage", 0)), 0)
		if trait_bonus != 0:
			breakdown.append(_step("trait_damage", "Traits", float(trait_bonus), "add"))
	# Owner item 51 (e): Decorum's Consonance adds flat power to a landed spell (PROVISIONAL).
	var consonance_bonus := 0
	if is_spell and not fizzled and hit and direct_damage_enabled:
		consonance_bonus = maxi(int(ability.get("consonance_bonus", 0)), 0)
		if consonance_bonus != 0:
			breakdown.append(_step("consonance", "Consonance (Decorum)", float(consonance_bonus), "add"))
	var damage := maxi(
		roundi(scaled_damage) + detonation_bonus + draw_bonus + paid_bonus + trait_bonus + consonance_bonus, 0
	)
	if fizzled:
		hit = false
		critical = false
		damage = 0
	elif not hit:
		# A miss still pays CT and still leaves source residue (the cast happened), but deals
		# no damage and does not detonate the target tile.
		damage = 0

	var writes: Array[Dictionary] = []
	var hp_before := maxi(int(target.get("hp", 0)), 0)
	var hp_after := maxi(hp_before - damage, 0)
	writes.append({
		"kind": "hp",
		"target_id": str(target.get("id", "")),
		"before": hp_before,
		"after": hp_after,
		"delta": hp_after - hp_before,
	})

	if not source_tile_data.is_empty() and not source_tile.hush and not mundane:
		var source_before := source_tile_data.duplicate(true)
		var working_element := (
			composition.center_element if composition.center_element != &"" else element_id
		)
		# PROVISIONAL (#215): fizzle leaves the same +1 charge as a landed cast, but in the
		# Wheel-opposite element. The owner has not ratified a different residue amount.
		var residue_element := ElementWheel.opposite(working_element) if fizzled else working_element
		var residue := source_tile.apply_residue(residue_element)
		if not bool(residue.get("allowed", false)):
			return _blocked(
				StringName(residue.get("blocked_by", &"tile_state")),
				str(residue.get("message", "The source tile rejects residue.")),
				_dictionary(residue.get("nearest_unblock", {}))
			)
		var source_after := source_tile.to_dict()
		if source_before != source_after:
			writes.append(_tile_write("residue", source_before, source_after))

	if hit and not target_tile_data.is_empty() and not target_tile.hush and not mundane:
		var target_after := target_tile.to_dict()
		if target_tile_data != target_after:
			writes.append(_tile_write("detonation", target_tile_data, target_after))

	# TODO(#193): Wait-action CT cost is an owner decision. Only an explicit authored cost is used;
	# absent data is the conservative no-op.
	var ct_cost := maxi(int(ability.get("ct_cost", 0)), 0)
	if unit.has("ct") and ct_cost > 0:
		var ct_before := int(unit.get("ct", 0))
		writes.append({
			"kind": "ct",
			"target_id": str(unit.get("id", "")),
			"before": ct_before,
			"after": maxi(ct_before - ct_cost, 0),
			"delta": -mini(ct_cost, maxi(ct_before, 0)),
		})

	if is_spell and breath_cost > 0:
		writes.append({
			"kind": "breath",
			"target_id": str(unit.get("id", "")),
			"before": breath_before,
			"after": breath_before - breath_spent,
			"delta": -breath_spent,
		})
	if target_aftertones != target_aftertones_before:
		writes.append({
			"kind": "aftertones",
			"target_id": str(target.get("id", "")),
			"before": _aftertones(target.get("aftertones", [])),
			"after": target_aftertones.duplicate(true),
		})
	if consumed_aftertone:
		writes.append({"kind": "aftertone_spent", "target_id": str(target.get("id", "")), "count": 1, "consumed": consumed_note})
	if has_khor_bend and held_caster_aftertones != _aftertones(unit.get("aftertones", [])):
		writes.append({
			"kind": "aftertones",
			"target_id": str(unit.get("id", "")),
			"before": _aftertones(unit.get("aftertones", [])),
			"after": held_caster_aftertones,
		})
	if is_spell and (tempo_after != tempo_before or fizzled):
		writes.append({
			"kind": "tempo",
			"target_id": str(unit.get("id", "")),
			"before": int(unit.get("tempo", 0)),
			"after": tempo_after,
			"delta": tempo_after - int(unit.get("tempo", 0)),
		})
	if is_spell and not fizzled:
		writes.append({
			"kind": "last_cast_element",
			"target_id": str(unit.get("id", "")),
			"before": String(unit.get("last_cast_element", "")),
			"after": String(element_id),
		})
	if has_zhem_bend and target_tempo_after != target_tempo_before:
		writes.append({
			"kind": "tempo",
			"target_id": str(target.get("id", "")),
			"before": target_tempo_before,
			"after": target_tempo_after,
			"delta": target_tempo_after - target_tempo_before,
		})
	if ability.has("tempo_delta") and not has_zhem_bend:
		var tempo_delta := int(ability.get("tempo_delta", 0))
		writes.append({
			"kind": "tempo",
			"target_id": str(unit.get("id", "")),
			"before": int(unit.get("tempo", 0)),
			"after": int(unit.get("tempo", 0)) + tempo_delta,
			"delta": tempo_delta,
		})
	if not fizzled and composition.triad_effect_id != &"":
		writes.append({
			"kind": "triad_effect",
			"target_id": str(unit.get("id", "")),
			"effect_id": String(composition.triad_effect_id),
			"parameters": composition.unique_effect_parameters.duplicate(true),
		})
	var soul_failure_cost := (
		ElementMatrix.soul_on_failure(element_id, target_element) if fizzled else 0
	)
	var hush_soul_paid := hush_soul_tax if soul_overreach + soul_failure_cost > 0 else 0
	var total_soul_cost := float(soul_overreach + soul_failure_cost + hush_soul_paid)
	if is_spell and total_soul_cost > 0.0:
		var soul_after := maxf(soul_before - total_soul_cost, 0.0)
		writes.append({
			"kind": "soul_meter",
			"target_id": "soul_meter",
			"before": soul_before,
			"after": soul_after,
			"delta": soul_after - soul_before,
		})

	# TODO(#195): Flag semantics are unanswered; flags are carried by neither calculations nor writes.
	# TODO(#189): Reroll persistence is unanswered; resolution is deterministic and performs no rerolls.
	# TODO(#132): Discipline effects are unanswered; they conservatively contribute no modifier.
	var result := {
		"allowed": true,
		"direct_damage_enabled": direct_damage_enabled,
		"blocked_by": "",
		"nearest_unblock": {},
		"message": "",
		"battle_id": str(context.get("battle_id", "")),
		"tick": int(context.get("tick", 0)),
		"seed": int(context.get("seed", 0)),
		"ability_id": ability_id,
		"damage": damage,
		"fizzled": fizzled,
		"fizzle_percent": fizzle_percent,
		# SR9: how much the caster's held Tone took off the applied chance (0 off-tone).
		"fizzle_tone_relief": fizzle_tone_relief,
		# Owner item 51 (d): the Hushwarden field's share of the chance and of the Soul paid.
		"hush_fizzle_tax": hush_fizzle_tax,
		"hush_soul_tax": hush_soul_paid,
		"fizzle_resonance": fizzle_resonance,
		"fizzle_roll": fizzle_roll,
		"hit": hit,
		"hit_chance": hit_chance,
		"accuracy_breakdown": accuracy,
		"hit_roll": hit_roll,
		"critical": critical,
		"critical_threshold": critical_threshold(hit_chance) if to_hit_enabled else 0,
		"hit_bonus": hit_bonus,
		"positioning": positioning.duplicate(true),
		"breakdown": breakdown,
		"element_relationship": {
			"attack_element": String(element_id),
			"defend_element": String(target_element),
			"distance": wheel_distance,
			"relation": String(relation),
		},
		"composition": composition.to_dict(),
		"casting_gate": casting_gate.duplicate(true),
		"writes": writes,
		"fizzle_overridden": fizzle_overridden,
		"rerolled": rerolled,
		"fading_year": fading_year,
		"overreach_discounted": overreach_discounted,
		"hidden_draw": draw_result,
		"second_cast": second_cast,
		"reveal": bool(context.get("reveal", false)),
	}
	var injury_profile := _dictionary(context.get("injury", {}))
	if not injury_profile.is_empty() and to_hit_enabled:
		# Conditional injury roll on its OWN deterministic channel, so adding it never shifts the
		# existing hit/fizzle sequences. Eligibility against mitigated damage is finalized by
		# the controller; this records the roll and the three chances the forecast must label.
		var chance_on_hit := clampi(int(injury_profile.get("chance_on_hit", 0)), 0, 100)
		var injury_roll := _deterministic_injury_roll(context, ability_id, unit, target)
		result["injury"] = {
			"id": str(injury_profile.get("id", "")),
			"location_id": str(injury_profile.get("location_id", "")),
			"severity": str(injury_profile.get("severity", "minor")),
			"effects": _dictionary(injury_profile.get("effects", {})).duplicate(true),
			"chance_on_hit": chance_on_hit,
			"min_damage": maxi(int(injury_profile.get("min_damage", 1)), 0),
			"roll": injury_roll,
			"rolled": injury_roll <= chance_on_hit,
			"applies": false,
		}
		if injury_profile.has("serious"):
			result["injury"]["serious"] = _dictionary(injury_profile.get("serious", {})).duplicate(true)
		result["injury_chance"] = {
			"hit": int(accuracy["effective_hit_chance"]),
			"on_hit": chance_on_hit,
			"overall": int(floor(float(int(accuracy["effective_hit_chance"]) * chance_on_hit) / 100.0)),
		}
	if bool(context.get("reveal", false)):
		# Seam v2 reveal channel (Lensbearer Clarity, Triad Dayspring): what the panel may show
		# beyond the public forecast. Presence of this key is the panel's cue; the numbers are
		# the same ones the calculation above used.
		result["revealed"] = {
			"fizzle_percent": fizzle_percent,
			"target_element": String(target_element),
			"relation": String(relation),
			"attunements": _dictionary(target.get("attunements", {})).duplicate(true),
			"hidden_draw_row_id": str(draw_result.get("row_id", "")),
		}
	if context.has("weakness_id"):
		result["weakness_id"] = StringName(context.get("weakness_id", ""))
		result["weakness"] = _dictionary(context.get("weakness", {})).duplicate(true)
	result["action_log"] = {
		"battle_id": result["battle_id"],
		"tick": result["tick"],
		"seed": result["seed"],
		"deltas": writes.duplicate(true),
	}
	if not aim.is_empty():
		result["aim"] = aim.duplicate(true)
		result["action_log"]["aim"] = aim.duplicate(true)
	return result


## Compatibility with issue #142's four-argument API. It only adapts data into [method resolve];
## no second forecast/resolution implementation exists.
static func resolve_action(
	battle_unit: Dictionary, ability: Dictionary, target_tile: Dictionary, seed: int
) -> Dictionary:
	var context := {
		"battle_id": str(battle_unit.get("battle_id", target_tile.get("battle_id", ""))),
		"tick": int(battle_unit.get("tick", 0)),
		"seed": seed,
		"fight_seed": int(battle_unit.get("fight_seed", 0)),
		"unit": battle_unit,
		"ability": ability,
		"target": _dictionary(target_tile.get("target", target_tile.get("unit", {}))),
		"source_tile": _dictionary(battle_unit.get("tile_state", {})),
		"target_tile": _dictionary(target_tile.get("tile_state", target_tile)),
		"weather": _dictionary(battle_unit.get("weather", {})),
		"facing": _dictionary(target_tile.get("facing", {})),
		"height_advantage_steps": int(target_tile.get("height_advantage_steps", 0)),
		"to_hit_enabled": bool(battle_unit.get("to_hit_enabled", false)),
		"caster_context": _dictionary(battle_unit.get("caster_context", {})),
	}
	if battle_unit.has("weakness_id"):
		context["weakness_id"] = battle_unit.get("weakness_id", "")
		context["weakness"] = _dictionary(battle_unit.get("weakness", {})).duplicate(true)
	return resolve(context)


static func positional_modifiers(
	height_advantage_steps: int, facing_id: StringName
) -> Dictionary:
	var normalized_facing := facing_id if PROVISIONAL_FACING_RULES.has(facing_id) else &"front"
	var facing_rule: Dictionary = PROVISIONAL_FACING_RULES[normalized_facing]
	var favorable_steps := maxi(height_advantage_steps, 0)
	return {
		"height_advantage_steps": favorable_steps,
		"height_multiplier": 1.0 + float(favorable_steps) * PROVISIONAL_HEIGHT_DAMAGE_PER_STEP,
		"facing": normalized_facing,
		"facing_multiplier": float(facing_rule["damage_multiplier"]),
		"hit_bonus": int(facing_rule["hit_bonus"]),
	}


## Every fight's dice (owner 2026-11-02, item 33: "every fight"): a fight seed drawn when the
## fight opens salts each roll key, so the same moves roll differently from fight to fight while
## forecast and commit, which share the context, still agree. Seed 0 (tests, `SOUL_METER_FIXED_DICE`)
## keeps the historical keys byte for byte.
static func _fight_key(context: Dictionary, key: String) -> String:
	var fight_seed := int(context.get("fight_seed", 0))
	return key if fight_seed == 0 else "fight%d|%s" % [fight_seed, key]


## Deterministic 1..100 roll. Pure function of the identifying context so that repeated
## resolution of the same action (forecast, replay, the 64x determinism test) always returns
## the same result, while distinct ticks/actors/seeds decorrelate.
static func _deterministic_hit_roll(
	context: Dictionary, ability_id: String, unit: Dictionary, target: Dictionary
) -> int:
	var key := "%d|%d|%s|%s|%s|%s" % [
		int(context.get("seed", 0)),
		int(context.get("tick", 0)),
		str(context.get("battle_id", "")),
		ability_id,
		str(unit.get("id", "")),
		str(target.get("id", "")),
	]
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(_fight_key(context, key))
	return rng.randi_range(1, 100)


static func _deterministic_injury_roll(
	context: Dictionary, ability_id: String, unit: Dictionary, target: Dictionary
) -> int:
	var key := "injury|%d|%d|%s|%s|%s|%s" % [
		int(context.get("seed", 0)),
		int(context.get("tick", 0)),
		str(context.get("battle_id", "")),
		ability_id,
		str(unit.get("id", "")),
		str(target.get("id", "")),
	]
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(_fight_key(context, key))
	return rng.randi_range(1, 100)


## Nole's Tense: the second roll of a failed `roll` ("hit" or "fizzle"), keyed apart from the
## first so forecast and commit agree on it.
static func _deterministic_reroll(
	context: Dictionary, roll: String, ability_id: String, unit: Dictionary, target: Dictionary
) -> int:
	var key := "nole|%s|%d|%d|%s|%s|%s|%s" % [
		roll,
		int(context.get("seed", 0)),
		int(context.get("tick", 0)),
		str(context.get("battle_id", "")),
		ability_id,
		str(unit.get("id", "")),
		str(target.get("id", "")),
	]
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(_fight_key(context, key))
	return rng.randi_range(1, 100)


static func _deterministic_fizzle_roll(
	context: Dictionary, ability_id: String, unit: Dictionary, target: Dictionary
) -> int:
	var key := "fizzle|%d|%d|%s|%s|%s|%s" % [
		int(context.get("seed", 0)),
		int(context.get("tick", 0)),
		str(context.get("battle_id", "")),
		ability_id,
		str(unit.get("id", "")),
		str(target.get("id", "")),
	]
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(_fight_key(context, key))
	return rng.randi_range(1, 100)


## Seam v2: hidden-draw roll, keyed like the fizzle roll plus the resource's `seed_key` so two
## resources drawing on the same cast decorrelate while forecast and commit agree.
static func _deterministic_draw_roll(
	context: Dictionary, ability_id: String, unit: Dictionary, target: Dictionary, seed_key: String
) -> int:
	var key := "draw|%s|%d|%d|%s|%s|%s|%s" % [
		seed_key,
		int(context.get("seed", 0)),
		int(context.get("tick", 0)),
		str(context.get("battle_id", "")),
		ability_id,
		str(unit.get("id", "")),
		str(target.get("id", "")),
	]
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(_fight_key(context, key))
	return rng.randi_range(1, 100)


static func _is_lowest_row(row: Dictionary, rows: Array) -> bool:
	var bonus := int(row.get("bonus_damage", 0))
	for other: Variant in rows:
		if other is Dictionary and int((other as Dictionary).get("bonus_damage", 0)) < bonus:
			return false
	return true


static func _is_highest_row(row: Dictionary, rows: Array) -> bool:
	var bonus := int(row.get("bonus_damage", 0))
	for other: Variant in rows:
		if other is Dictionary and int((other as Dictionary).get("bonus_damage", 0)) > bonus:
			return false
	return true


## The row with the smallest bonus above `row`'s, or {} when `row` is already the highest.
static func _next_row_up(row: Dictionary, rows: Array) -> Dictionary:
	var bonus := int(row.get("bonus_damage", 0))
	var best: Dictionary = {}
	for other: Variant in rows:
		if not other is Dictionary:
			continue
		var other_bonus := int((other as Dictionary).get("bonus_damage", 0))
		if other_bonus > bonus and (best.is_empty() or other_bonus < int(best.get("bonus_damage", 0))):
			best = (other as Dictionary).duplicate(true)
	return best


## `with_tone` false drops the caster's held-Tone relief (SR9), so the forecast can show what
## the tone actually took off the applied chance.
static func _fizzle_percent(
	context: Dictionary, composition: CompositionResult, magnitude: StringName, with_tone := true
) -> float:
	var inputs: Dictionary = _dictionary(context.get("fizzle", {}))
	var breadth := String(inputs.get("breadth", _composition_breadth(composition)))
	var default_strain := (
		composition.distance_steps
		if composition.kind == CompositionResult.Kind.STRAINED_CHORD
		else 0
	)
	var strain := int(inputs.get("strain", inputs.get("strain_steps", default_strain)))
	var service := SkillCheckService.new()
	var percent := service.fizzle_percent(
		# Harmonic Accord is Agreement Integrity renamed (#329). The old key stays readable
		# for one wave so authored contexts and in-flight forecasts keep resolving.
		float(inputs.get("harmonic_accord", inputs.get("agreement_integrity", 100.0))),
		breadth,
		strain,
		str(inputs.get("magnitude", magnitude)),
		int(inputs.get("pitch", 2)),
		bool(inputs.get("mastery", false)),
		str(inputs.get("patron", "")),
		float(inputs.get("tone_bonus", 0.0)) if with_tone else 0.0,
		float(inputs.get("ancestry_relief", 0.0)),
	)
	service.free()
	return percent


static func _composition_breadth(composition: CompositionResult) -> StringName:
	match composition.kind:
		CompositionResult.Kind.TONE:
			return &"tone"
		CompositionResult.Kind.CHORD, CompositionResult.Kind.STRAINED_CHORD:
			return &"chord"
		CompositionResult.Kind.TRIAD:
			return &"triad"
	return &""


static func _ability_elements(ability: Dictionary, fallback: StringName) -> Array[StringName]:
	var result: Array[StringName] = []
	var authored: Variant = ability.get("elements", [])
	if authored is Array:
		for element: Variant in authored:
			result.append(ElementWheel.normalize(element))
	if result.is_empty():
		result.append(fallback)
	return result


static func _aftertones(value: Variant) -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	if value is Array:
		for entry: Variant in value as Array:
			if entry is Dictionary:
				result.append((entry as Dictionary).duplicate(true))
	return result


static func _step(id: String, label: String, value: float, operation: String = "multiply") -> Dictionary:
	return {"id": id, "label": label, "operation": operation, "value": value}


static func _tile_write(operation: String, before: Dictionary, after: Dictionary) -> Dictionary:
	return {
		"kind": "tile_state",
		"operation": operation,
		"battle_id": str(after.get("battle_id", before.get("battle_id", ""))),
		"x": int(after.get("x", before.get("x", 0))),
		"y": int(after.get("y", before.get("y", 0))),
		"before": before.duplicate(true),
		"after": after.duplicate(true),
	}


static func _dictionary(value: Variant) -> Dictionary:
	return value if value is Dictionary else {}


## The aim quote is authored in integers. A context that went through JSON comes back
## with floats, so a replay normalizes them before logging or the logged aim diverges.
static func _aim(context: Dictionary) -> Dictionary:
	var aim := _dictionary(context.get("aim", {})).duplicate(true)
	for key: String in ["accuracy_penalty", "ap_surcharge", "ct_surcharge"]:
		if aim.has(key) and (aim[key] is float or aim[key] is int):
			aim[key] = int(aim[key])
	if aim.get("injury") is Dictionary:
		var injury: Dictionary = aim["injury"]
		for key: String in ["chance_on_hit", "min_damage"]:
			if injury.has(key) and (injury[key] is float or injury[key] is int):
				injury[key] = int(injury[key])
		if injury.get("effects") is Dictionary:
			for effect_key: Variant in (injury["effects"] as Dictionary).keys():
				var value: Variant = injury["effects"][effect_key]
				if value is float:
					injury["effects"][effect_key] = int(value)
	return aim


static func _blocked(
	blocked_by: StringName, message: String, nearest_unblock: Dictionary
) -> Dictionary:
	return {
		"allowed": false,
		"blocked_by": String(blocked_by),
		"nearest_unblock": nearest_unblock.duplicate(true),
		"message": message,
	}
