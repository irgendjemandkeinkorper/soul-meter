extends RefCounted
## Test helper (2026-12-09): a suite-level snapshot of the shared game state that the leak report
## watches (`test/helpers/state_leak_hook.gd`). A suite that cannot keep its writes to itself
## captures it in `before()` and restores it in `after()`, so the next suite finds what this one
## found.


static func capture() -> Dictionary:
	return {
		"game_state": GameState.to_dict().duplicate(true),
		"party": GameState.party.duplicate(),
		"reputation": Reputation.to_dict().duplicate(true),
		"renown": Renown.to_dict().duplicate(true),
		"quests": QuestRegistry.to_dict().duplicate(true),
		"zhavar": SaveGame.zhavar.duplicate(true),
	}


static func restore(snapshot: Dictionary) -> void:
	GameState.from_dict(snapshot["game_state"])
	# The same member objects, not the rebuilt ones, as every suite's own party restore does.
	GameState.party.clear()
	for member: PartyMember in snapshot["party"]:
		GameState.party.append(member)
	Reputation.from_dict(snapshot["reputation"])
	Renown.from_dict(snapshot["renown"])
	QuestRegistry.reset()
	QuestRegistry.from_dict(snapshot["quests"])
	SaveGame.zhavar = (snapshot["zhavar"] as Dictionary).duplicate(true)
