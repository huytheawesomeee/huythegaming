extends RefCounted
## The step-by-step guide for new players: one hint at a time, each finished by
## something the player does. No UI here; scenes/main.gd shows the hint.
## GameState.guide_step is the index of the current step.

const STEPS := [
	{"id": "buy_miner", "text": "Buy an Asteroid Miner. It drills asteroids for stardust every second."},
	{"id": "ten_miners", "text": "Stardust now comes in by itself. Buy 10 Asteroid Miners (try the x10 button)."},
	{"id": "first_upgrade", "text": "Open the Upgrades tab and buy Sharper Drills: it doubles your miners."},
	{"id": "probe", "text": "Buy an Orbital Probe. Each new kind of generator earns much more."},
	{"id": "milestone", "text": "Own 25 of one generator to reach a milestone: it doubles that generator for good."},
	{"id": "collapse", "text": "When the Collapse button lights up, press it. You start over, but Dark Matter boosts everything."},
	{"id": "perk", "text": "Spend Dark Matter on a perk in the Dark Matter tab."},
	{"id": "goal", "text": "Your goal: own 5 Quasar Wells and buy The Big Bang to finish the game."},
]


static func is_done(state, step_id: String) -> bool:
	match step_id:
		"buy_miner":
			return state.owned_count("asteroid_miner") >= 1
		"ten_miners":
			return state.owned_count("asteroid_miner") >= 10
		"first_upgrade":
			return not state.purchased_upgrades.is_empty()
		"probe":
			return state.owned_count("orbital_probe") >= 1
		"milestone":
			return not state.achieved_milestones.is_empty()
		"collapse":
			return state.prestige_count >= 1
		"perk":
			return not state.purchased_perks.is_empty()
		"goal":
			return state.finished
	return true


## The current hint, or "" once the guide is finished or hidden.
static func current_text(state) -> String:
	if state.guide_step >= STEPS.size():
		return ""
	return STEPS[state.guide_step]["text"]


static func current_id(state) -> String:
	if state.guide_step >= STEPS.size():
		return ""
	return STEPS[state.guide_step]["id"]
