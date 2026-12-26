class_name TacticBot
extends RefCounted
## How the test bots use the player's special actions when they are told to (SKILLS=1 for the *_games.gd scripts),
## the way a careful player would: bundled grenades only where they do real harm, the night's raid only where it
## finishes off what an ordinary attack would not, holding to the death only where no trench can be dug and the enemy
## presses from two sides. Without SKILLS the bots never call these.


## ONLY=storm (or raid, stand) lets the bots use just that one, to see what each one is worth.
static func _may(k: String) -> bool:
	return OS.get_environment("ONLY") in ["", k]


## Instead of the bot's own attack. True if something was done.
static func act(s: BattleState, u: BattleUnit, foe: BattleUnit) -> bool:
	if _may("storm") and s.tactic_why(u, "storm") == "" and u.strength >= 6:
		var best: BattleUnit = null
		var top := 0
		for o in s.storm_targets(u):
			var least: int = s.storm_forecast(u, o)["hit"][0]
			if least >= mini(3, o.strength) and least > top:
				top = least
				best = o
		if best:
			return not s.storm(u, best).is_empty()
	if foe and foe.on_map() and foe in s.targets(u) and _may("raid") and s.tactic_why(u, "raid") == "":
		var raid := s.raid_forecast(u, foe)
		var plain := s.forecast(u, foe)
		if raid["hit"][0] >= foe.strength and plain["hit"][0] < foe.strength:
			return not s.raid(u, foe).is_empty()
	return false


## When the bot would not attack: hold where no trench can be dug any more and two enemies are beside it.
static func dig(s: BattleState, u: BattleUnit) -> bool:
	if not _may("stand") or s.tactic_why(u, "stand") != "" or s.can_build(u):
		return false
	if s is CreekState and not s is RetreatState and s.turn >= int(s._rules["field"]["withdraw_from"]) - 1:
		return false             # the way out must stay open
	var foes := 0
	for n in s.map.neighbors(u.cell):
		var o := s.unit_at(n)
		if o and o.side != u.side:
			foes += 1
	return foes >= 2 and not s.stand(u).is_empty()
