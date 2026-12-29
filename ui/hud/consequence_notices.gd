class_name ConsequenceNotices
extends Control

signal notice_shown(text: String)

const MAX_VISIBLE_NOTICES: int = 3
const SLIDE_DISTANCE: float = 32.0

@export_range(0.0, 2.0, 0.01) var slide_seconds: float = 0.2
@export_range(0.0, 10.0, 0.1) var hold_seconds: float = 3.0
@export_range(0.0, 2.0, 0.01) var fade_seconds: float = 0.35

@onready var _notice_stack: VBoxContainer = %NoticeStack

var _pending_texts: Array[String] = []
## Parallel to `_pending_texts`: each notice's ledger key, "" when it has none. A key a
## conversation already showed on its ledger strip is skipped at flush (DialogueLedgerEcho).
var _pending_keys: Array[String] = []
var _seen_events: Dictionary = {}
var _notice_sequence: int = 0


func _ready() -> void:
	var reputation_handler := Callable(self, "_on_reputation_changed")
	if not Reputation.reputation_changed.is_connected(reputation_handler):
		Reputation.reputation_changed.connect(reputation_handler)
	var renown_handler := Callable(self, "_on_renown_changed")
	if not Renown.renown_changed.is_connected(renown_handler):
		Renown.renown_changed.connect(renown_handler)
	var hollowing_handler := Callable(self, "_on_hollowing_state_changed")
	if not GameState.hollowing_state_changed.is_connected(hollowing_handler):
		GameState.hollowing_state_changed.connect(hollowing_handler)
	var xp_handler := Callable(self, "_on_xp_awarded")
	if not GameState.xp_awarded.is_connected(xp_handler):
		GameState.xp_awarded.connect(xp_handler)
	var milestone_handler := Callable(self, "_on_milestone_level_granted")
	if not GameState.milestone_level_granted.is_connected(milestone_handler):
		GameState.milestone_level_granted.connect(milestone_handler)
	var taken_up_handler := Callable(self, "_on_quest_taken_up")
	if not QuestRegistry.quest_taken_up.is_connected(taken_up_handler):
		QuestRegistry.quest_taken_up.connect(taken_up_handler)
	var step_handler := Callable(self, "_on_quest_step_reached")
	if not QuestRegistry.quest_step_reached.is_connected(step_handler):
		QuestRegistry.quest_step_reached.connect(step_handler)
	_flush_pending()


func _exit_tree() -> void:
	var reputation_handler := Callable(self, "_on_reputation_changed")
	if Reputation.reputation_changed.is_connected(reputation_handler):
		Reputation.reputation_changed.disconnect(reputation_handler)
	var renown_handler := Callable(self, "_on_renown_changed")
	if Renown.renown_changed.is_connected(renown_handler):
		Renown.renown_changed.disconnect(renown_handler)
	var hollowing_handler := Callable(self, "_on_hollowing_state_changed")
	if GameState.hollowing_state_changed.is_connected(hollowing_handler):
		GameState.hollowing_state_changed.disconnect(hollowing_handler)
	var xp_handler := Callable(self, "_on_xp_awarded")
	if GameState.xp_awarded.is_connected(xp_handler):
		GameState.xp_awarded.disconnect(xp_handler)
	var milestone_handler := Callable(self, "_on_milestone_level_granted")
	if GameState.milestone_level_granted.is_connected(milestone_handler):
		GameState.milestone_level_granted.disconnect(milestone_handler)
	var taken_up_handler := Callable(self, "_on_quest_taken_up")
	if QuestRegistry.quest_taken_up.is_connected(taken_up_handler):
		QuestRegistry.quest_taken_up.disconnect(taken_up_handler)
	var step_handler := Callable(self, "_on_quest_step_reached")
	if QuestRegistry.quest_step_reached.is_connected(step_handler):
		QuestRegistry.quest_step_reached.disconnect(step_handler)


func _notification(what: int) -> void:
	if what == NOTIFICATION_UNPAUSED and is_node_ready():
		_flush_pending()


func visible_notice_texts() -> Array[String]:
	var texts: Array[String] = []
	if not is_instance_valid(_notice_stack):
		return texts
	for child: Node in _notice_stack.get_children():
		var label: Label = child.get_node_or_null("Label") as Label
		if label != null:
			texts.append(label.text)
	return texts


func pending_notice_count() -> int:
	return _pending_texts.size()


## Keep the stack's authored height while following the HUD's animated bottom inset.
func set_bar_clearance(clearance: float) -> void:
	var height := offset_bottom - offset_top
	offset_bottom = -clearance
	offset_top = offset_bottom - height


func _on_reputation_changed(
	faction: String, _standing: float, event: ReputationEvent
) -> void:
	if not _remember_event(event):
		return
	_enqueue("%s WILL REMEMBER — %s" % [
		_faction_display_name(faction).to_upper(), event.cause.strip_edges()
	], DialogueLedgerEcho.key_for(event))


func _on_renown_changed(
	_kind: StringName, _total: float, event: RenownEvent
) -> void:
	if not _remember_event(event):
		return
	_enqueue(
		"WORD OF YOU SPREADS — %s" % event.cause.strip_edges(), DialogueLedgerEcho.key_for(event)
	)


## #286: the hollowed protagonist has stopped volunteering, so a companion
## reports the transition instead. Exactly one speaks — see CompanionBarks for
## why a chorus would be wrong, and why an unwitnessed hollowing says nothing.
##
## Unlike the ledger handlers above this needs no dedup key: the signal only
## fires on an actual transition, and re-entering the state is a new event that
## SHOULD be spoken again.
func _on_hollowing_state_changed(active: bool) -> void:
	var speaker: Dictionary = CompanionBarks.speaker(
		GameState.companions(), CompanionBarks.occasion_for(active)
	)
	if speaker.is_empty():
		return
	_enqueue('%s — "%s"' % [
		str(speaker["display_name"]).to_upper(), str(speaker["line"])
	])


## Ruling 9 progression read-back. XP lands silently otherwise: the sheet is the only place
## a level or a perk shows, and nothing told the player to open it. A perk level says so
## because the pick is manual (`PerkCatalog.pick()` from the sheet).
func _on_xp_awarded(_amount: int, _cause: String, levels_gained: Dictionary) -> void:
	for member_id: Variant in levels_gained:
		_enqueue(level_text(_member_name(str(member_id)), int(levels_gained[member_id])))


## Owner item 73d (2026-12-11): a story milestone levels the party through `Advancement`
## directly, so `xp_awarded` never fires for it and the level arrived unannounced. It reads
## back with the same line as any other level (DRAFT: the owner may give milestones their own).
## Only the active party is told; a bench recruit's level shows on the tavern sheet.
func _on_milestone_level_granted(_milestone_id: StringName, new_levels: Dictionary) -> void:
	for member: PartyMember in GameState.party:
		if new_levels.has(member.id):
			_enqueue(level_text(member.display_name, int(new_levels[member.id])))


static func level_text(member_name: String, level: int) -> String:
	var hint := (
		"a perk awaits on the sheet" if PerkCatalog.PICK_LEVELS.has(level) else "skill points to spend"
	)
	return "%s REACHES LEVEL %d — %s" % [member_name.to_upper(), level, hint]


## Q2 (docs/design/quest-system-sprint-2026-11-26.md): taking up a quest, and each step it moves
## to, used to change only a line in the journal. Neither carries a number. A conversation pauses
## the tree, so news from one waits here and shows when it closes.
func _on_quest_taken_up(quest: Quest) -> void:
	_enqueue(quest_taken_up_text(quest))


func _on_quest_step_reached(quest: Quest, objective: String) -> void:
	_enqueue(quest_step_text(quest, objective))


static func quest_taken_up_text(quest: Quest) -> String:
	return "NEW QUEST — %s" % quest.quest_name


static func quest_step_text(quest: Quest, objective: String) -> String:
	return "%s — %s" % [quest.quest_name.to_upper(), objective.strip_edges()]


## SR7: where the party comes to after a lost ambient fight, and what it cost. GameFlow calls
## this once the wake destination has loaded.
func announce_wake(place_name: String, coin_lost: int) -> void:
	_enqueue(wake_text(place_name, coin_lost))


## Owner item 54, answered B on 2026-12-28.
static func wake_text(place_name: String, coin_lost: int) -> String:
	if coin_lost <= 0:
		return "You wake in %s, sore." % place_name
	return "You wake in %s, sore and lighter by %d gp." % [place_name, coin_lost]


func _member_name(member_id: String) -> String:
	for member: PartyMember in GameState.party:
		if member.id == member_id:
			return member.display_name
	return member_id


## Deduplicates by the event's LEDGER IDENTITY, not by object identity.
##
## This used to key on the event object itself, which quietly assumed the ledger
## would hand out the same instance forever. It no longer does: the ledgers now
## emit and return copies, so that a signal observer cannot write back into the
## append-only log through the reference it was handed. Object identity therefore
## stops meaning "the same consequence", and the same event arriving twice would
## be announced twice. `order` is monotonic WITHIN one ledger, so the stable key
## is the ledger paired with the order — never `order` alone, since Reputation
## and Renown number their events independently.
func _remember_event(event: RefCounted) -> bool:
	if event == null:
		return false
	var key: String = DialogueLedgerEcho.key_for(event)
	if _seen_events.has(key):
		return false
	_seen_events[key] = true
	return true


func _enqueue(text: String, ledger_key: String = "") -> void:
	_pending_texts.append(text)
	_pending_keys.append(ledger_key)
	_flush_pending()


func _flush_pending() -> void:
	if not is_node_ready() or get_tree().paused:
		return
	while (
		_notice_stack.get_child_count() < MAX_VISIBLE_NOTICES
		and not _pending_texts.is_empty()
	):
		var text: String = _pending_texts.pop_front()
		var ledger_key: String = _pending_keys.pop_front() if not _pending_keys.is_empty() else ""
		if DialogueLedgerEcho.consume(ledger_key):
			continue
		_show_notice(text)


func _show_notice(text: String) -> void:
	var panel := PanelContainer.new()
	panel.name = "Notice_%d" % _notice_sequence
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	panel.theme_type_variation = &"ConsequenceNoticePanel"
	_notice_sequence += 1

	var label := Label.new()
	label.name = "Label"
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.theme_type_variation = &"ConsequenceNoticeLabel"
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.text = text
	panel.add_child(label)
	_notice_stack.add_child(panel)

	panel.modulate.a = 0.0
	panel.position.x += SLIDE_DISTANCE
	var tween := panel.create_tween()
	tween.set_pause_mode(Tween.TWEEN_PAUSE_STOP)
	tween.set_trans(Tween.TRANS_QUAD)
	tween.set_ease(Tween.EASE_OUT)
	tween.set_parallel(true)
	tween.tween_property(panel, "position:x", panel.position.x - SLIDE_DISTANCE, slide_seconds)
	tween.tween_property(panel, "modulate:a", 1.0, slide_seconds)
	tween.set_parallel(false)
	tween.tween_interval(hold_seconds)
	tween.tween_property(panel, "modulate:a", 0.0, fade_seconds)
	tween.tween_callback(_finish_notice.bind(panel))
	notice_shown.emit(text)


func _finish_notice(panel: PanelContainer) -> void:
	if is_instance_valid(panel):
		panel.queue_free()
		await panel.tree_exited
	_flush_pending()


static func _faction_display_name(faction: String) -> String:
	return DialogueChoiceInfo.faction_label(faction)
