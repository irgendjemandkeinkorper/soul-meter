class_name CompanionRestTalk
extends RefCounted
## What a companion says when the party next rests (#613, owner rulings 2026-12-21).
##
## Serai-Lun watches what the leader does with an enemy who has knelt (#612). She says nothing at
## the time. Once a pattern has formed she speaks at the next rest, once per playthrough:
## [br]- TALLY: everyone was spared, so sparing may be score-keeping. She names it.
## [br]- FINISHED: someone who had knelt was killed.
##
## The outcomes are read from `GameState.surrender_outcomes`; nothing is counted twice here. Her
## dialogue writes which reaction was spoken and the reply into GameState flags as it plays, so
## both survive a save and a talk that never opened is still owed. She never leaves over it.
##
## Every kind of rest calls `pending()` after it has healed: the inn and
## the road rest (#732), both through `GameFlow.open_companion_rest_talk()`.

const SERAI_LUN := "serai-lun"
const DIALOGUE_PATH := "res://dialogue/companions/serai_lun.dialogue"

## Holds TALLY or FINISHED once she has spoken.
const REACTION_FLAG := "serai_mercy_reaction"
const TALLY := "tally"
const FINISHED := "finished"

## PROVISIONAL (#613): how many resolved surrenders make a pattern.
const PATTERN_COUNT := 3

const TITLES: Dictionary[String, String] = {
	TALLY: "rest_tally",
	FINISHED: "rest_finished",
}


## The dialogue title a companion wants to open at this rest, or "" when no one has anything to say.
static func pending() -> String:
	if not str(GameState.get_flag(REACTION_FLAG, "")).is_empty() or not _travels_with(SERAI_LUN):
		return ""
	return TITLES.get(_mercy_pattern(), "")


static func _mercy_pattern() -> String:
	var finished := GameState.surrender_count("finished")
	if finished + GameState.surrender_count("spared") < PATTERN_COUNT:
		return ""
	return TALLY if finished == 0 else FINISHED


static func _travels_with(companion_id: String) -> bool:
	return GameState.companions().any(
		func(member: PartyMember) -> bool: return member.id == companion_id
	)
