extends Screen
## Offline playtest handoff and chapter consequence ledger.

var _summary := ""


func _build() -> void:
	_add_opaque_backdrop()
	allow_back = false
	var vbox := _make_shell_window("Chapter One Complete — The Broken Muster")
	var company := HBoxContainer.new()
	company.name = "CompanyPortraits"
	company.theme_type_variation = "MirrorPairRow"
	vbox.add_child(company)
	for member: PartyMember in GameState.party:
		var portrait := TextureRect.new()
		portrait.texture = PartyMemberVisuals.ensure_portrait(member)
		portrait.custom_minimum_size = Vector2(128, 128)
		portrait.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		portrait.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		portrait.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
		portrait.tooltip_text = member.display_name
		company.add_child(portrait)
	var verdict := Label.new()
	verdict.text = _verdict_text()
	verdict.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	verdict.theme_type_variation = "QuoteLabel"
	vbox.add_child(verdict)

	var ledger := Label.new()
	ledger.text = _ledger_text()
	ledger.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	ledger.theme_type_variation = "StatLabel"
	vbox.add_child(ledger)

	vbox.add_child(_section("Dom threads carried into the ruling"))
	var side_ledger := Label.new()
	side_ledger.name = "SideQuestLedger"
	side_ledger.text = _side_quest_ledger_text()
	side_ledger.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	side_ledger.theme_type_variation = "QuoteLabel"
	vbox.add_child(side_ledger)

	# P2.4 (#597), SR4: the chapter's whole Soul log is read here and nowhere else in play.
	vbox.add_child(_section("Soul log"))
	var soul_log := TextEdit.new()
	soul_log.name = "SoulLog"
	soul_log.text = soul_log_text()
	soul_log.editable = false
	soul_log.custom_minimum_size = Vector2(0, 150)
	soul_log.wrap_mode = TextEdit.LINE_WRAPPING_BOUNDARY
	vbox.add_child(soul_log)

	vbox.add_child(_section("Playtest handoff"))
	_summary = _playtest_summary()
	var summary_box := TextEdit.new()
	summary_box.text = _summary
	summary_box.editable = false
	summary_box.custom_minimum_size = Vector2(0, 150)
	summary_box.wrap_mode = TextEdit.LINE_WRAPPING_BOUNDARY
	vbox.add_child(summary_box)
	_menu_button(
		vbox, "Copy Playtest Summary", func() -> void: DisplayServer.clipboard_set(_summary)
	)

	var prompts := Label.new()
	prompts.text = (
		"AFTER PLAYING\n"
		+ "1. Where did the next objective become unclear?\n"
		+ "2. Which combat choice felt most meaningful, and why?\n"
		+ "3. What stopped this from feeling ready for another 20 minutes?"
	)
	prompts.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	vbox.add_child(prompts)

	var continue_button := _menu_button(vbox, "Continue Exploring — Open Loamroot", _continue)
	continue_button.theme_type_variation = "BronzeButton"
	var ng_plus_button := _menu_button(vbox, "Begin Mock NG+", begin_mock_ng_plus)
	ng_plus_button.name = "BeginMockNgPlus"
	_menu_button(vbox, "Return to Title", _return_to_title)


func _continue() -> void:
	GameState.set_flag("chapter_one_free_roam", true)
	SaveGame.request_checkpoint(SaveGame.Checkpoint.FREE_ROAM_UNLOCK)
	GameFlow.send_event("continue_exploring")


func _return_to_title() -> void:
	SaveGame.save()
	GameFlow.send_event("to_main_menu")


## #652 gap 5, owner item 48(c): a mock NG+ rollover. The FR-801 Mirror Shop is M10 work, so
## this carries only what exists today: the chapter's style points and a completion marker. The
## marker is what wakes the NG+ echo lines (`NGPlus.is_active`). This run is saved first, as
## Return to Title does; the title's New Game then starts over carrying the block.
## The pause menu offers the same rollover once the chapter is in free roam (owner, 2026-11-20),
## because Continue Exploring never brings this screen back.
static func begin_mock_ng_plus() -> void:
	SaveGame.save()
	SaveGame.arm_ng_plus(mock_ng_plus_block())
	GameFlow.send_event("to_main_menu")


static func mock_ng_plus_block() -> Dictionary:
	var block := NGPlus.normalize(SaveGame.ng_plus)
	var metadata: Dictionary = block["completion_metadata"]
	metadata["chapter_completions"] = int(metadata.get("chapter_completions", 0)) + 1
	metadata["mock"] = true
	block["completion_metadata"] = metadata
	return block


func _ledger_text() -> String:
	var companion_names: PackedStringArray = []
	for companion in GameState.companions():
		companion_names.append(companion.display_name)
	return (
		"COMPANY  %s + %s\n" % [_lead_short_name(), " + ".join(companion_names)]
		+ "BLOODBELLOW  %s\n" % _outcome_label()
		+ "RULING  %s\n" % _ruling_label()
		+ (
			"SOUL  %d / 100  ·  LOWEST %d\n"
			% [roundi(GameState.soul_meter), roundi(GameState.soul_lowest)]
		)
		+ (
			"IRON COMPANIES  %+d    IRONBRAND SENTINELS  %+d\n"
			% [
				roundi(Reputation.standing("iron-companies")),
				roundi(Reputation.standing("ironbrand-sentinels")),
			]
		)
		+ "STYLE POINTS  %d\n" % int(NGPlus.normalize(SaveGame.ng_plus)["style_points"])
		+ "ELAPSED  %s" % _format_time(SaveGame.elapsed_seconds())
	)


## Every Soul-log row this chapter, oldest first, one per line (SoulLog.chapter_lines).
static func soul_log_text() -> String:
	var lines := SoulLog.chapter_lines(GameState.soul_log_entries())
	if lines.is_empty():
		return "No Soul change was recorded this chapter."
	return "\n".join(lines)


func _verdict_text() -> String:
	return "%s %s" % [_outcome_sentence(), _ruling_sentence()]


func _side_quest_ledger_text() -> String:
	# This screen is CHAPTER ONE's ledger, not a campaign's, so both sides of the
	# ratio stay committed-only. A loaded campaign must not move the denominator,
	# and — the part that is easy to miss — it must not inflate the numerator
	# either: completed_side_quests() reports the runtime-aware universe, so
	# filtering only the denominator would render "RESOLVED 12 / 11". The committed set is
	# every resolvable side quest, Dom's ten and the field quests, so the Hollowmere stake
	# counts; the stubs stay out (see QuestRegistry.STUB_SIDE_QUESTS).
	var completed := _committed_only(QuestRegistry.completed_side_quests())
	var lines := PackedStringArray(
		[
			"RESOLVED  %d / %d"
			% [completed.size(), QuestRegistry.resolvable_side_quests().size()]
		]
	)
	if completed.is_empty():
		lines.append("No side commission was resolved before the road ruling.")
	else:
		for quest: DomSideQuest in completed:
			lines.append(
				"%s  ·  %s" % [quest.quest_name.to_upper(), QuestRegistry.side_quest_readback(quest)]
			)
	var active := _committed_only(QuestRegistry.active_side_quests())
	if not active.is_empty():
		lines.append("OPEN THREADS")
		for quest: DomSideQuest in active:
			lines.append("%s  ·  %s" % [quest.quest_name.to_upper(), QuestRegistry.objective_for(quest)])
	return "\n".join(lines)


func _outcome_label() -> String:
	match str(GameState.get_flag("dorthkor_muster_outcome", "slain")):
		"named":
			return "BINDING NAMED AND BROKEN"
		"released":
			return "BOUND SOLDIER RELEASED"
	return "DESTROYED BY FORCE"


func _outcome_sentence() -> String:
	match str(GameState.get_flag("dorthkor_muster_outcome", "slain")):
		"named":
			return "%s spoke the stolen muster-name and broke the binding." % _lead_short_name()
		"released":
			return (
				"%s held the field at equilibrium long enough to release the bound soldier."
				% _lead_short_name()
			)
	return "%s ended the Mustered Bloodbellow by force." % _lead_short_name()


func _ruling_label() -> String:
	match str(GameState.get_flag("chapter_one_resolution", "")):
		"demons-first":
			return "FORTIFY THE DEMON ROAD"
		"dead-first":
			return "SENTINELS TAKE COMMAND"
		"hold-both":
			return "HOLD BOTH LINES"
	return "UNRECORDED"


func _ruling_sentence() -> String:
	# The journal prints the same line as the quest's outcome; the registry holds it once.
	return str(
		QuestRegistry.BROKEN_MUSTER_RULING_LINES.get(
			str(GameState.get_flag("chapter_one_resolution", "")), ""
		)
	)


func _playtest_summary() -> String:
	return (
		"Soul Meter prototype complete | Company: %s | Bloodbellow: %s | Ruling: %s | Soul: %d | Time: %s"
		% [
			_ledger_company(),
			_outcome_label(),
			_ruling_label(),
			roundi(GameState.soul_meter),
			_format_time(SaveGame.elapsed_seconds()),
		]
	)


func _ledger_company() -> String:
	var names: PackedStringArray = [_lead_name()]
	for companion in GameState.companions():
		names.append(companion.display_name)
	return ", ".join(names)


func _lead_name() -> String:
	var lead := GameState.protagonist()
	return lead.display_name if lead != null else GameState.PROTAGONIST_NAME


func _lead_short_name() -> String:
	return _lead_name().get_slice(" ", 0)


func _format_time(seconds: int) -> String:
	return "%02d:%02d" % [seconds / 60, seconds % 60]


## Chapter One's own side quests, excluding any loaded campaign package.
static func _committed_only(quests: Array[DomSideQuest]) -> Array[DomSideQuest]:
	var result: Array[DomSideQuest] = []
	var committed := QuestRegistry.resolvable_side_quests()
	for quest: DomSideQuest in quests:
		if committed.has(quest):
			result.append(quest)
	return result
