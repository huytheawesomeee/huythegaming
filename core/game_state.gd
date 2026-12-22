extends RefCounted
## Pure game state: currency, generators, upgrades, milestones, prestige,
## Dark Matter perks and achievements.
##
## Has no scene or UI references, so everything here can be unit-tested.
## Advance time with advance(seconds). Production runs in fixed TICK_SECONDS
## steps, so the result does not depend on the frame rate.
##
## Multipliers stack like this:
##   production = sum(base_production * owned * upgrade_mult * milestone_mult)
##                * (1 + (dark_matter_bonus + perk bonus) * dark_matter)
##
## dark_matter is the lifetime total, so spending it on perks never lowers
## production. What can still be spent is dark_matter - dark_matter_spent.

const BigNumber = preload("res://core/big_number.gd")
const Guide = preload("res://core/guide.gd")
const Requests = preload("res://core/requests.gd")

const TICK_SECONDS := 0.1
## Offline progress is capped so a long absence does not trivialise the game.
## The Long Sleep perk raises it; see offline_cap_seconds().
const MAX_OFFLINE_SECONDS := 8.0 * 3600.0
## Upgrade target that applies to every generator.
const ALL_GENERATORS := "all"
## Boost target that changes what generators cost instead of what they make.
const GENERATOR_COST := "generator_cost"
## Upper bound for one bulk purchase, so "Max" stays bounded at absurd balances.
const MAX_BULK := 100000

## Stardust earned in the current run (since the last prestige).
var run_earned: RefCounted = BigNumber.new(0.0)
var currency: RefCounted = BigNumber.new(0.0)
var total_earned: RefCounted = BigNumber.new(0.0)
var dark_matter: float = 0.0
## Dark Matter spent on perks. Never more than dark_matter.
var dark_matter_spent: float = 0.0
var prestige_count: int = 0
## Generator id -> number owned.
var owned: Dictionary = {}
## Upgrade ids bought in the current run. Cleared by prestige.
var purchased_upgrades: Array = []
## Milestone ids reached. Permanent across prestige.
var achieved_milestones: Array = []
## Perk ids bought with Dark Matter. Permanent across prestige.
var purchased_perks: Array = []
## True once The Big Bang (the "finale" upgrade) is bought. Permanent.
var finished := false
## Seconds the game has been open and running. Offline time is not counted.
var play_seconds := 0.0
## Index into Guide.STEPS. Only moves forward; past the end means finished or hidden.
var guide_step := 0
## Achievement ids unlocked. Permanent. Ids double as future Steam API names.
var achieved_achievements: Array = []
## Star Shards: earned from comets, milestones, achievements and collapses; opens capsules. Permanent.
var star_shards := 0
## Companion id -> level (1 to companion_max_level). Permanent.
var companions: Dictionary = {}
## Companion id -> Array of variant ids found (shiny recolours). Permanent.
var companion_variant_ids: Dictionary = {}
## Capsules opened so far; every capsule_pity-th one is Rare or better.
var capsules_opened := 0
## Lifetime counters for Pip's requests: "stars" caught, "powers" used.
var stats: Dictionary = {}
## Pip's open requests (see core/requests.gd).
var requests: Array = []
## Companion id -> seconds until its power can be used again.
var power_cooldowns: Dictionary = {}
## Arcade game id -> seconds until it pays shards again.
var game_cooldowns: Dictionary = {}
var minigame_cooldown := 600.0
## Shards an arcade game pays for 0, 1, 2 and 3 stars.
var minigame_shards: Array = [0, 1, 1, 2]
## Timed multipliers from friend powers and events, not saved:
## {"name", "target" (generator id or "all"), "multiplier", "seconds_left"}.
var boosts: Array = []
## Challenge whose rule applies to this run, or "".
var active_challenge := ""
## Challenge that starts with the next collapse, or "".
var next_challenge := ""
## Challenges finished; each adds its reward to all production for good.
var completed_challenges: Array = []
## Universe this run is in, or "" for the first one, which has no rule.
var universe := ""
## Universe ids to choose from after a collapse. Empty once one is chosen.
var universe_offer: Array = []
var rng := RandomNumberGenerator.new()

var generators: Array = []
var upgrades: Array = []
var milestones: Array = []
var achievements: Array = []
var perks: Array = []
var companion_defs: Array = []
var capsule_defs: Array = []
var challenge_defs: Array = []
var outfit_defs: Array = []
var note_defs: Array = []
## Outfit ids bought for the planet, and the ones it wears (one per slot).
var outfits_owned: Array = []
var outfits_worn: Array = []
var universe_defs: Array = []
## Lifetime stardust that relights almost all of the sky; see relight().
var relight_goal := 1e13
var variant_defs: Array = [{"id": "classic", "name": "Classic", "weight": 1, "boost": 1.0}]
## Stardust needed for the first collapse. Each collapse multiplies it by
## prestige_threshold_growth, so later runs take about as long as earlier ones.
var prestige_threshold := 1e8
var prestige_threshold_growth := 1.0
var dark_matter_bonus := 0.25
## Stardust a new run starts with. Without it, the first generator could never be bought.
var starting_stardust := 10.0
var capsule_cost := 5
var capsule_pity := 10
var companion_max_level := 5
var rarity_weights: Dictionary = {"common": 60, "rare": 28, "epic": 9, "legendary": 3}
var shard_rewards: Dictionary = {"comet": 1, "milestone": 2, "achievement": 1, "collapse": 3}

var _upgrades_by_id := {}
var _tick_accumulator := 0.0
var _new_milestones: Array = []
var _new_achievements: Array = []
var _new_requests: Array = []


## content is the Dictionary from Content.load_all().
func _init(content: Dictionary = {}) -> void:
	generators = content.get("generators", [])
	upgrades = content.get("upgrades", [])
	for def in upgrades:
		_upgrades_by_id[def["id"]] = def
	milestones = content.get("milestones", [])
	achievements = content.get("achievements", [])
	perks = content.get("perks", [])
	companion_defs = content.get("companions", [])
	capsule_defs = content.get("capsules", [{"id": "star", "name": "Star Capsule", "cost": 5}])
	challenge_defs = content.get("challenges", [])
	universe_defs = content.get("universes", [])
	outfit_defs = content.get("outfits", [])
	note_defs = content.get("notes", [])
	rng.randomize()
	if not content.get("variants", []).is_empty():
		variant_defs = content["variants"]
	var config: Dictionary = content.get("config", {})
	prestige_threshold = float(config.get("prestige_threshold", prestige_threshold))
	prestige_threshold_growth = float(config.get("prestige_threshold_growth", prestige_threshold_growth))
	dark_matter_bonus = float(config.get("dark_matter_bonus", dark_matter_bonus))
	starting_stardust = float(config.get("starting_stardust", starting_stardust))
	capsule_cost = int(config.get("capsule_cost", capsule_cost))
	capsule_pity = int(config.get("capsule_pity", capsule_pity))
	companion_max_level = int(config.get("companion_max_level", companion_max_level))
	rarity_weights = config.get("rarity_weights", rarity_weights)
	shard_rewards = config.get("shard_rewards", shard_rewards)
	minigame_shards = config.get("minigame_shards", minigame_shards)
	relight_goal = float(config.get("relight_goal", relight_goal))
	minigame_cooldown = float(config.get("minigame_cooldown", minigame_cooldown))
	for def in generators:
		owned[def["id"]] = 0
	currency = BigNumber.new(run_start_stardust())
	fill_requests()


# --- Generators -------------------------------------------------------------

func generator_def(generator_id: String) -> Dictionary:
	return find_def(generators, generator_id)


func owned_count(generator_id: String) -> int:
	return int(owned.get(generator_id, 0))


## Cost of the next purchase: base_cost * cost_growth^owned, times any perk discount.
func cost_of(generator_id: String) -> RefCounted:
	var def := generator_def(generator_id)
	if def.is_empty():
		return BigNumber.new(0.0)
	var steps := owned_count(generator_id)
	var log_scale := steps * log(float(def["cost_growth"])) / log(10.0)
	var whole := int(floor(log_scale))
	var scale: RefCounted = BigNumber.new(pow(10.0, log_scale - whole), whole)
	var base := float(def["base_cost"]) * _perk_product("generator_cost") * universe_value("generator_cost") * _boost_product(GENERATOR_COST)
	if has_rule("triple_cost"):
		base *= 3.0
	return BigNumber.new(base).mul(scale)


## Total cost of the next `count` purchases: cost_of * (g^count - 1) / (g - 1).
func bulk_cost(generator_id: String, count: int) -> RefCounted:
	var def := generator_def(generator_id)
	if def.is_empty() or count <= 0:
		return BigNumber.new(0.0)
	var first: RefCounted = cost_of(generator_id)
	var growth := float(def["cost_growth"])
	if count == 1:
		return first
	if is_equal_approx(growth, 1.0):
		return first.mul_float(count)
	var log_scale := count * log(growth) / log(10.0)
	var whole := int(floor(log_scale))
	var growth_pow: RefCounted = BigNumber.new(pow(10.0, log_scale - whole), whole)
	return first.mul(growth_pow.sub(BigNumber.new(1.0))).mul_float(1.0 / (growth - 1.0))


## The most of this generator the current stardust can buy (0 if not even one).
func max_affordable(generator_id: String) -> int:
	var def := generator_def(generator_id)
	if def.is_empty():
		return 0
	var first: RefCounted = cost_of(generator_id)
	if currency.cmp(first) < 0:
		return 0
	var growth := float(def["cost_growth"])
	# Solve (g^n - 1) / (g - 1) <= currency / first in the log domain, which
	# works far beyond float range.
	var log_ratio: float = currency.log10_value() - first.log10_value()
	var count: int
	if is_equal_approx(growth, 1.0):
		count = int(floor(pow(10.0, minf(log_ratio, 6.0))))
	elif log_ratio > 300.0:
		count = int(floor((log_ratio * log(10.0) + log(growth - 1.0)) / log(growth)))
	else:
		count = int(floor(log(1.0 + pow(10.0, log_ratio) * (growth - 1.0)) / log(growth)))
	count = clampi(count, 1, MAX_BULK)
	# Float rounding can be off by one either way, so settle it exactly.
	while count > 1 and currency.cmp(bulk_cost(generator_id, count)) < 0:
		count -= 1
	while count < MAX_BULK and currency.cmp(bulk_cost(generator_id, count + 1)) >= 0:
		count += 1
	return count


func can_buy_many(generator_id: String, count: int) -> bool:
	if generator_def(generator_id).is_empty() or count <= 0:
		return false
	if owned_count(generator_id) == 0 and not can_own_new_kind():
		return false
	return currency.cmp(bulk_cost(generator_id, count)) >= 0


func can_buy(generator_id: String) -> bool:
	return can_buy_many(generator_id, 1)


## Buys `count` more of the generator. Returns false if unknown or unaffordable.
func buy_many(generator_id: String, count: int) -> bool:
	if not can_buy_many(generator_id, count):
		return false
	currency = currency.sub(bulk_cost(generator_id, count))
	owned[generator_id] = owned_count(generator_id) + count
	_check_milestones()
	check_achievements()
	return true


## Buys one more of the generator.
func buy(generator_id: String) -> bool:
	return buy_many(generator_id, 1)


## What Desk Mode's Buy button does next: every affordable upgrade, else as many
## as possible of the best affordable generator. Never the finale.
## With nothing affordable, "can_buy" is false and it names the cheapest generator.
func next_purchase() -> Dictionary:
	var ids: Array = []
	var total := BigNumber.new(0.0)
	for id in buyable_upgrades():
		var with_this: RefCounted = total.add(upgrade_cost(id))
		if is_finale(id) or has_rule("no_upgrades") or currency.cmp(with_this) < 0:
			continue
		ids.append(id)
		total = with_this
	if not ids.is_empty():
		var label: String = upgrade_def(ids[0])["name"] if ids.size() == 1 else "%d upgrades" % ids.size()
		return {"can_buy": true, "upgrades": ids, "label": label, "cost": total}
	var cheapest: Dictionary = generators[0]
	for i in range(generators.size() - 1, -1, -1):
		var def: Dictionary = generators[i]
		var amount := max_affordable(def["id"])
		if amount > 0 and can_buy_many(def["id"], amount):
			return {"can_buy": true, "generator": def["id"], "amount": amount,
				"label": "%d %s" % [amount, def["name"]], "cost": bulk_cost(def["id"], amount)}
		if cost_of(def["id"]).cmp(cost_of(cheapest["id"])) < 0:
			cheapest = def
	return {"can_buy": false, "generator": cheapest["id"], "label": cheapest["name"], "cost": cost_of(cheapest["id"])}


## Buys exactly what next_purchase() describes. Returns it, or {} if nothing was affordable.
func buy_next() -> Dictionary:
	var purchase := next_purchase()
	if not purchase["can_buy"]:
		return {}
	for id in purchase.get("upgrades", []):
		buy_upgrade(id)
	if purchase.has("generator"):
		buy_many(purchase["generator"], purchase["amount"])
	return purchase


# --- Upgrades ---------------------------------------------------------------

func upgrade_def(upgrade_id: String) -> Dictionary:
	return _upgrades_by_id.get(upgrade_id, {})


func upgrade_cost(upgrade_id: String) -> RefCounted:
	var def := upgrade_def(upgrade_id)
	if def.is_empty():
		return BigNumber.new(0.0)
	# The finale costs the same in every universe, so a pick never puts the ending further away.
	var factor := 1.0 if is_finale(upgrade_id) else universe_value("upgrade_cost")
	return BigNumber.new(float(def["cost"]) * _perk_product("upgrade_cost") * factor)


func is_upgrade_purchased(upgrade_id: String) -> bool:
	if purchased_upgrades.has(upgrade_id):
		return true
	# The finale stays bought after a collapse, so the ending only happens once.
	return finished and is_finale(upgrade_id)


func is_finale(upgrade_id: String) -> bool:
	return upgrade_def(upgrade_id).get("type", "") == "finale"


## True when every prerequisite of the upgrade is met:
##   requires_generator + requires_owned: own that many of one generator
##   requires_source_owned: own that many of the synergy's source generator
##   requires_types_owned: own at least one of that many generator types
func is_upgrade_unlocked(upgrade_id: String) -> bool:
	var def := upgrade_def(upgrade_id)
	if def.is_empty():
		return false
	if def.has("requires_generator") and owned_count(def["requires_generator"]) < int(def["requires_owned"]):
		return false
	if def.has("requires_source_owned") and owned_count(def["source"]) < int(def["requires_source_owned"]):
		return false
	if def.has("requires_types_owned") and types_owned() < int(def["requires_types_owned"]):
		return false
	return true


## False in the Small Sky challenge once 3 kinds are owned.
func can_own_new_kind() -> bool:
	return not has_rule("three_kinds") or types_owned() < 3


## Number of generator types with at least one owned.
func types_owned() -> int:
	var count := 0
	for def in generators:
		if owned_count(def["id"]) > 0:
			count += 1
	return count


## Ids of upgrades that are unlocked and not yet bought, cheapest first.
func buyable_upgrades() -> Array:
	var ids: Array = []
	for def in upgrades:
		var id: String = def["id"]
		if not is_upgrade_purchased(id) and is_upgrade_unlocked(id):
			ids.append(id)
	sort_by_cost(ids)
	return ids


## Sorts upgrade ids cheapest first, working each cost out once.
func sort_by_cost(ids: Array) -> void:
	var prices := {}
	for id in ids:
		prices[id] = upgrade_cost(id).log10_value()
	ids.sort_custom(func(a: String, b: String) -> bool: return prices[a] < prices[b])


## Buys every affordable upgrade, cheapest first. Returns how many were bought.
## Never buys the finale: ending the game should be a deliberate click.
func buy_all_affordable_upgrades() -> int:
	var bought := 0
	for id in buyable_upgrades():
		if not is_finale(id) and buy_upgrade(id):
			bought += 1
	return bought


func can_buy_upgrade(upgrade_id: String) -> bool:
	if upgrade_def(upgrade_id).is_empty() or is_upgrade_purchased(upgrade_id):
		return false
	if has_rule("no_upgrades") or not is_upgrade_unlocked(upgrade_id):
		return false
	return currency.cmp(upgrade_cost(upgrade_id)) >= 0


func buy_upgrade(upgrade_id: String) -> bool:
	if not can_buy_upgrade(upgrade_id):
		return false
	currency = currency.sub(upgrade_cost(upgrade_id))
	purchased_upgrades.append(upgrade_id)
	if is_finale(upgrade_id):
		finished = true
	check_achievements()
	return true


# --- Milestones -------------------------------------------------------------

func is_milestone_achieved(milestone_id: String) -> bool:
	return achieved_milestones.has(milestone_id)


## Returns and clears the milestones reached since the last call.
func take_new_milestones() -> Array:
	var result := _new_milestones.duplicate()
	_new_milestones.clear()
	return result


func _check_milestones() -> void:
	for def in milestones:
		var id: String = def["id"]
		if is_milestone_achieved(id):
			continue
		if owned_count(def["generator"]) >= int(def["owned"]):
			achieved_milestones.append(id)
			_new_milestones.append(id)
			star_shards += int(shard_rewards.get("milestone", 0))


# --- Achievements -----------------------------------------------------------
# Their only reward is Star Shards.

func is_achievement_unlocked(achievement_id: String) -> bool:
	return achieved_achievements.has(achievement_id)


## Current value of whatever the achievement measures, as a float for display.
func achievement_progress(def: Dictionary) -> float:
	match def["type"]:
		"total_earned":
			return total_earned.to_float()
		"owned":
			return float(owned_count(def["generator"]))
		"upgrades_bought":
			var count := 0
			for id in purchased_upgrades:
				if not is_finale(id):
					count += 1
			return float(count)
		"finished":
			return 1.0 if finished else 0.0
		"milestones":
			return float(achieved_milestones.size())
		"collapses":
			return float(prestige_count)
		"dark_matter":
			return dark_matter
		"companion":
			return 1.0 if companion_level(def["companion"]) > 0 else 0.0
		"games":
			return float(stats.get("games", 0))
		"companions_met":
			return float(companions.size())
		"outfits":
			return float(outfits_owned.size())
		"slots_worn":
			return float(outfits_worn.size())
		"challenges":
			return float(completed_challenges.size())
		"challenge":
			return 1.0 if completed_challenges.has(def["challenge"]) else 0.0
		"owned_exactly":
			return float(def["amount"]) if owned.values().has(int(def["amount"])) else 0.0
		"award":
			return 1.0 if is_achievement_unlocked(def["award"]) else 0.0
		"seen":
			return float(stats.get("seen_" + def["seen"], 0))
		"visited":
			return 1.0 if universe == def["universe"] or stats.has("visited_" + def["universe"]) else 0.0
		"notes":
			return float(found_notes().size())
		"note":
			return 1.0 if found_notes().has(def["note"]) else 0.0
	# "secret" achievements are only unlocked by unlock_secret().
	return 0.0


## Unlocks every achievement whose goal is met. Called after purchases, after a
## collapse and on every advance(), so callers rarely need it directly.
func check_achievements() -> void:
	for def in achievements:
		var id: String = def["id"]
		if is_achievement_unlocked(id):
			continue
		var reached: bool
		if def["type"] == "total_earned":
			reached = total_earned.cmp(BigNumber.new(float(def["amount"]))) >= 0
		else:
			reached = achievement_progress(def) >= float(def["amount"])
		if reached:
			achieved_achievements.append(id)
			_new_achievements.append(id)
			star_shards += int(shard_rewards.get("achievement", 0))
	_check_requests()
	advance_guide()


## Unlocks a "secret" achievement the UI detected (a poke, a nap, a golden star).
## Returns false if it is unknown, not a secret, or already unlocked.
func unlock_secret(achievement_id: String) -> bool:
	var def := find_def(achievements, achievement_id)
	if def.get("type", "") != "secret" or is_achievement_unlocked(achievement_id):
		return false
	achieved_achievements.append(achievement_id)
	_new_achievements.append(achievement_id)
	star_shards += int(shard_rewards.get("achievement", 0))
	return true


## Moves past every guide step already done. Checked with achievements, so it
## runs after purchases, collapses, perks, advance() and loading.
func advance_guide() -> void:
	while guide_step < Guide.STEPS.size() and Guide.is_done(self, Guide.STEPS[guide_step]["id"]):
		guide_step += 1


func hide_guide() -> void:
	guide_step = Guide.STEPS.size()


## Returns and clears the achievements unlocked since the last call.
func take_new_achievements() -> Array:
	var result := _new_achievements.duplicate()
	_new_achievements.clear()
	return result


# --- Production -------------------------------------------------------------

## Product of every upgrade and milestone multiplier that applies to this generator.
## A synergy upgrade adds bonus_per_source for each of its source generator owned.
func generator_multiplier(generator_id: String) -> float:
	var factor := 1.0
	for def in upgrades:
		if not is_upgrade_purchased(def["id"]):
			continue
		var target: String = def.get("target", "")
		if target != generator_id and target != ALL_GENERATORS:
			continue
		if def.get("type", "multiplier") == "synergy":
			factor *= 1.0 + float(def["bonus_per_source"]) * owned_count(def["source"])
		else:
			factor *= float(def["multiplier"])
	for def in milestones:
		if not has_rule("no_milestones") and is_milestone_achieved(def["id"]) and def["generator"] == generator_id:
			factor *= float(def["multiplier"])
	if not has_rule("no_friends"):
		for def in companion_defs:
			var level := companion_level(def["id"])
			if level > 0 and (def["target"] == generator_id or def["target"] == ALL_GENERATORS):
				factor *= 1.0 + float(def["bonus"]) * level * float(best_variant(def["id"]).get("boost", 1.0))
	var universe_rule := universe_def()
	if universe_rule.has("small_kinds"):
		var is_small := generators.find(generator_def(generator_id)) < int(universe_rule["small_kinds"])
		factor *= float(universe_rule["small_production" if is_small else "big_production"])
	return factor * _boost_product(generator_id)


func global_multiplier() -> float:
	var factor := (1.0 + dark_matter_bonus_per_unit() * dark_matter) * (1.0 + challenge_bonus()) * _boost_product(ALL_GENERATORS) * universe_value("production")
	return factor * 0.5 if has_rule("half_speed") else factor


func _boost_product(target: String) -> float:
	var product := 1.0
	for boost in boosts:
		if boost["target"] == target:
			product *= float(boost["multiplier"])
	return product


## Production bonus per Dark Matter, including perks.
func dark_matter_bonus_per_unit() -> float:
	return dark_matter_bonus + _perk_sum("dark_matter_bonus")


## Total currency per second from all owned generators, with every multiplier.
func production_per_second() -> RefCounted:
	var total: RefCounted = BigNumber.new(0.0)
	for def in generators:
		var id: String = def["id"]
		var count := owned_count(id)
		if count > 0:
			var base := float(def["base_production"]) * count * generator_multiplier(id)
			total = total.add(BigNumber.new(base))
	return total.mul_float(global_multiplier())


## Advances the simulation by real seconds, in whole ticks.
func advance(seconds: float) -> void:
	play_seconds += maxf(seconds, 0.0)
	_run_timers(seconds)
	_tick_accumulator += seconds
	# Production cannot change inside advance(), so every whole tick is earned in
	# one step. This keeps a long frame (minimized window, debugger pause) from
	# looping thousands of times. The epsilon stops 0.1 s ticks being lost to rounding.
	var ticks := int(floor((_tick_accumulator + 0.000001) / TICK_SECONDS))
	if ticks <= 0:
		return
	_tick_accumulator -= ticks * TICK_SECONDS
	_earn(production_per_second().mul_float(TICK_SECONDS * ticks))
	check_achievements()


func offline_cap_seconds() -> float:
	return MAX_OFFLINE_SECONDS + _perk_sum("offline_hours") * 3600.0


## Adds production for time spent away. Returns the amount gained.
func apply_offline_progress(elapsed_seconds: float) -> RefCounted:
	_run_timers(maxf(elapsed_seconds, 0.0))
	boosts.clear()
	var capped := clampf(elapsed_seconds, 0.0, offline_cap_seconds())
	if capped <= 0.0:
		return BigNumber.new(0.0)
	var gained: RefCounted = production_per_second().mul_float(capped)
	_earn(gained)
	check_achievements()
	return gained


# --- Prestige ---------------------------------------------------------------

## Stardust this run must reach for the next collapse.
func current_prestige_threshold() -> float:
	return prestige_threshold * pow(prestige_threshold_growth, prestige_count)


## Dark Matter gained by collapsing now: floor(sqrt(run_earned / current threshold)).
## Reaching the threshold gives 1, four times the threshold gives 2, and so on.
func prestige_gain() -> float:
	var ratio: float = run_earned.to_float() / current_prestige_threshold()
	return floor(sqrt(ratio))


## Run stardust needed for one more Dark Matter than collapsing now would give.
func next_dark_matter_target() -> RefCounted:
	var next := prestige_gain() + 1.0
	return BigNumber.new(current_prestige_threshold() * next * next)


func can_prestige() -> bool:
	return prestige_gain() >= 1.0


## Collapses into a black hole. Keeps dark matter, perks, milestones and achievements. Resets
## currency, generators, upgrades and the run total. Returns the gain.
func prestige() -> float:
	if not can_prestige():
		return 0.0
	var gain := prestige_gain()
	dark_matter += gain
	prestige_count += 1
	currency = BigNumber.new(run_start_stardust())
	run_earned = BigNumber.new(0.0)
	for def in generators:
		owned[def["id"]] = 0
	purchased_upgrades.clear()
	if active_challenge != "" and not completed_challenges.has(active_challenge):
		completed_challenges.append(active_challenge)
	active_challenge = next_challenge
	next_challenge = ""
	_offer_universes()
	boosts.clear()
	_tick_accumulator = 0.0
	star_shards += int(shard_rewards.get("collapse", 0))
	fill_requests()
	check_achievements()
	return gain


# --- Star Capsules and companions -------------------------------------------

const RARITIES := ["common", "rare", "epic", "legendary"]


func companion_def(companion_id: String) -> Dictionary:
	return find_def(companion_defs, companion_id)


func capsule_def(capsule_id: String) -> Dictionary:
	return find_def(capsule_defs, capsule_id)


func variant_def(variant_id: String) -> Dictionary:
	return find_def(variant_defs, variant_id)


func companion_level(companion_id: String) -> int:
	return int(companions.get(companion_id, 0))


func companion_variants(companion_id: String) -> Array:
	return companion_variant_ids.get(companion_id, [])


## The owned variant with the biggest boost, shown on the companion's portrait.
func best_variant(companion_id: String) -> Dictionary:
	var best := {}
	for id in companion_variants(companion_id):
		var def := variant_def(id)
		if best.is_empty() or float(def.get("boost", 1.0)) > float(best.get("boost", 1.0)):
			best = def
	return best


func game_cooldown(game_id: String) -> float:
	return float(game_cooldowns.get(game_id, 0.0))


## Pays minigame_shards for an arcade game's stars (0-3), unless that game is resting.
## A paid result makes it rest for minigame_cooldown seconds. Returns the shards paid.
func finish_minigame(game_id: String, stars: int) -> int:
	stars = clampi(stars, 0, 3)
	if stars == 0 or game_cooldown(game_id) > 0.0:
		return 0
	var paid := int(minigame_shards[stars])
	star_shards += paid
	game_cooldowns[game_id] = minigame_cooldown
	stats["games"] = int(stats.get("games", 0)) + 1
	return paid


func add_shards(source: String) -> int:
	var amount := int(shard_rewards.get(source, 0))
	star_shards += amount
	if source.ends_with("comet"):
		stats["stars"] = int(stats.get("stars", 0)) + 1
	return amount


func _is_complete(companion_id: String) -> bool:
	return companion_level(companion_id) >= companion_max_level and companion_variants(companion_id).size() >= variant_defs.size()


## Companions this capsule can still give: matching its kind and minimum rarity, not
## complete. A secret companion may name the one capsule it drops from, and may wait
## for the Big Bang.
func _capsule_pool(capsule: Dictionary) -> Array:
	var min_rank := RARITIES.find(capsule.get("min_rarity", "common"))
	return companion_defs.filter(func(def: Dictionary) -> bool:
		return (not capsule.has("kind") or def.get("kind", "") == capsule["kind"]) \
			and def.get("capsule", capsule["id"]) == capsule["id"] \
			and (finished or not def.get("after_finish", false)) \
			and RARITIES.find(def["rarity"]) >= min_rank and not _is_complete(def["id"]))


func can_open_capsule(capsule_id: String = "star") -> bool:
	var capsule := capsule_def(capsule_id)
	return not capsule.is_empty() and star_shards >= int(capsule["cost"]) and not _capsule_pool(capsule).is_empty()


## Spends the capsule's cost and gives one companion in one variant. A new
## companion starts at level 1; a repeat levels up to companion_max_level, and
## once there only drops variants it lacks. Each rarity's weight is shared by
## its companions; every capsule_pity-th capsule skips Common. Returns
## {"id", "level", "new", "variant", "new_variant"}, or {} if it can't open.
func open_capsule(rng: RandomNumberGenerator, capsule_id: String = "star") -> Dictionary:
	if not can_open_capsule(capsule_id):
		return {}
	var capsule := capsule_def(capsule_id)
	var pool := _capsule_pool(capsule)
	if capsule_pity > 0 and (capsules_opened + 1) % capsule_pity == 0:
		var better := pool.filter(func(def: Dictionary) -> bool: return def["rarity"] != "common")
		if not better.is_empty():
			pool = better
	# A companion with its own "weight" doesn't share its rarity's weight.
	var per_rarity := {}
	for def in pool:
		if not def.has("weight"):
			per_rarity[def["rarity"]] = int(per_rarity.get(def["rarity"], 0)) + 1
	var weights := PackedFloat32Array()
	for def in pool:
		weights.append(float(def["weight"]) if def.has("weight") else float(rarity_weights.get(def["rarity"], 1)) / per_rarity[def["rarity"]])
	var picked: Dictionary = pool[rng.rand_weighted(weights)]
	var id: String = picked["id"]

	# A maxed companion only drops variants it lacks; luck raises every non-classic weight.
	var owned_variants := companion_variants(id)
	var maxed := companion_level(id) >= companion_max_level
	var variant_choices := variant_defs.filter(func(def: Dictionary) -> bool: return not (maxed and owned_variants.has(def["id"])))
	var variant_weights := PackedFloat32Array()
	for def in variant_choices:
		var luck: float = 1.0 if def["id"] == variant_defs[0]["id"] else float(capsule.get("variant_luck", 1.0))
		variant_weights.append(float(def["weight"]) * luck)
	var variant: String = variant_choices[rng.rand_weighted(variant_weights)]["id"]

	star_shards -= int(capsule["cost"])
	capsules_opened += 1
	var level := mini(companion_level(id) + 1, companion_max_level)
	companions[id] = level
	var new_variant := not owned_variants.has(variant)
	if new_variant:
		companion_variant_ids[id] = owned_variants + [variant]
	return {"id": id, "level": level, "new": level == 1 and owned_variants.is_empty(), "variant": variant, "new_variant": new_variant}


# --- Outfits and Pip's notebook ---------------------------------------------

func can_buy_outfit(outfit_id: String) -> bool:
	var def := find_def(outfit_defs, outfit_id)
	return not def.is_empty() and not outfits_owned.has(outfit_id) and star_shards >= int(def["cost"])


## Buys the outfit and puts it on.
func buy_outfit(outfit_id: String) -> bool:
	if not can_buy_outfit(outfit_id):
		return false
	star_shards -= int(find_def(outfit_defs, outfit_id)["cost"])
	_own_outfit(outfit_id)
	return true


func _own_outfit(outfit_id: String) -> void:
	outfits_owned.append(outfit_id)
	toggle_outfit(outfit_id)


## Takes an owned outfit off, or puts it on in place of the one in its slot.
func toggle_outfit(outfit_id: String) -> void:
	if not outfits_owned.has(outfit_id):
		return
	var was_worn := outfits_worn.has(outfit_id)
	var slot: String = find_def(outfit_defs, outfit_id)["slot"]
	outfits_worn = outfits_worn.filter(func(id: String) -> bool: return find_def(outfit_defs, id)["slot"] != slot)
	if not was_worn:
		outfits_worn.append(outfit_id)
	check_achievements()


## Remembers that a cosmic event happened, for the notebook.
func mark_seen(event_name: String) -> void:
	stats["seen_" + event_name] = int(stats.get("seen_" + event_name, 0)) + 1


## The notebook page of a cosmic event.
func event_note(event_name: String) -> Dictionary:
	for def in note_defs:
		if def["type"] == "seen" and def["seen"] == event_name:
			return def
	return {}


## An event with a "when" stays away until the player does what its hint says.
## Once met, it joins the random ones.
func is_event_open(event_name: String) -> bool:
	return stats.has("seen_" + event_name) or not event_note(event_name).has("when")


## The next event whose path has just been completed, or "".
func next_path_event() -> String:
	for def in note_defs:
		if def["type"] == "seen" and not is_event_open(def["seen"]) \
				and achievement_progress(def["when"]) >= float(def["when"]["amount"]):
			return def["seen"]
	return ""


## The trader's present: sometimes an outfit you lack, else shards.
## Returns {"outfit": id} or {"shards": amount}.
func trader_gift() -> Dictionary:
	var missing := outfit_defs.filter(func(def: Dictionary) -> bool: return not outfits_owned.has(def["id"]))
	if not missing.is_empty() and rng.randf() < 0.3:
		var id: String = missing[rng.randi_range(0, missing.size() - 1)]["id"]
		_own_outfit(id)
		return {"outfit": id}
	return {"shards": add_shards("trader")}


## Ids of the notebook pages found. Worked out from things that never reset, so
## it needs no saving. The "all_notes" page needs every other one.
func found_notes() -> Array:
	var found: Array = []
	for def in note_defs:
		if def["type"] != "all_notes" and achievement_progress(def) >= float(def["amount"] if def.has("amount") else 1):
			found.append(def["id"])
	if not note_defs.is_empty() and found.size() == note_defs.size() - 1:
		for def in note_defs:
			if def["type"] == "all_notes":
				found.append(def["id"])
	return found


# --- Friend powers and boosts ----------------------------------------------

## True if any friend you have can use a power in this run.
func has_any_power() -> bool:
	if has_rule("no_friends"):
		return false
	for def in companion_defs:
		if companion_level(def["id"]) > 0 and def.has("power"):
			return true
	return false


func power_cooldown(companion_id: String) -> float:
	return float(power_cooldowns.get(companion_id, 0.0))


func can_use_power(companion_id: String) -> bool:
	return companion_level(companion_id) > 0 and companion_def(companion_id).has("power") \
		and power_cooldown(companion_id) <= 0.0 and not has_rule("no_friends")


## Uses a friend's power. Boosts start here; "instant" adds seconds of production
## at once; "stars" is left to the UI, which spawns the falling stars. Returns
## the power's definition plus "amount" for instant stardust, or {} if not ready.
func use_power(companion_id: String) -> Dictionary:
	if not can_use_power(companion_id):
		return {}
	var power: Dictionary = companion_def(companion_id)["power"].duplicate()
	power_cooldowns[companion_id] = float(power["cooldown"])
	stats["powers"] = int(stats.get("powers", 0)) + 1
	match power["effect"]:
		"boost":
			add_boost(power["name"], power["target"], float(power["multiplier"]), float(power["seconds"]))
		"instant":
			power["amount"] = grant_seconds(float(power["seconds"]))
	check_achievements()
	return power


func add_boost(boost_name: String, target: String, multiplier: float, seconds: float) -> void:
	boosts.append({"name": boost_name, "target": target, "multiplier": multiplier, "seconds_left": seconds})


## Adds this many seconds of current production at once. Returns the amount.
func grant_seconds(seconds: float) -> RefCounted:
	var amount: RefCounted = production_per_second().mul_float(seconds)
	_earn(amount)
	return amount


func _run_timers(seconds: float) -> void:
	for id in power_cooldowns.keys():
		power_cooldowns[id] = maxf(0.0, float(power_cooldowns[id]) - seconds * universe_value("power_speed"))
	for id in game_cooldowns.keys():
		game_cooldowns[id] = maxf(0.0, float(game_cooldowns[id]) - seconds)
	for boost in boosts:
		boost["seconds_left"] -= seconds
	boosts = boosts.filter(func(boost: Dictionary) -> bool: return boost["seconds_left"] > 0.0)


# --- Challenges -------------------------------------------------------------

func challenge_def(challenge_id: String) -> Dictionary:
	return find_def(challenge_defs, challenge_id)


func has_rule(rule: String) -> bool:
	return active_challenge != "" and challenge_def(active_challenge).get("rule", "") == rule


## Extra production from finished challenges, e.g. 0.25 for +25%.
func challenge_bonus() -> float:
	var total := 0.0
	for id in completed_challenges:
		total += float(challenge_def(id).get("reward", 0.0))
	return total


## Picks the challenge for the next run, or "" for none. Finished ones can't be picked.
func choose_next_challenge(challenge_id: String) -> bool:
	if challenge_id != "" and (challenge_def(challenge_id).is_empty() or completed_challenges.has(challenge_id)):
		return false
	next_challenge = challenge_id
	return true


## Ends the current challenge without its reward. The run goes on with no rule.
func give_up_challenge() -> void:
	active_challenge = ""
	fill_requests()


# --- Universes --------------------------------------------------------------

const UNIVERSE_CHOICES := 3


## The current universe's definition, or {} in the first universe.
func universe_def() -> Dictionary:
	return find_def(universe_defs, universe)


## A multiplier from the current universe, or 1 if it doesn't change that thing.
func universe_value(key: String) -> float:
	return float(universe_def().get(key, 1.0)) if universe != "" else 1.0


## Offers random universes other than the one just left, which then no longer applies.
func _offer_universes() -> void:
	var ids: Array = universe_defs.map(func(def: Dictionary) -> String: return def["id"])
	ids.erase(universe)
	universe = ""
	universe_offer = []
	while universe_offer.size() < UNIVERSE_CHOICES and not ids.is_empty():
		universe_offer.append(ids.pop_at(rng.randi_range(0, ids.size() - 1)))


func choose_universe(universe_id: String) -> bool:
	if not universe_offer.has(universe_id):
		return false
	universe = universe_id
	stats["visited_" + universe_id] = 1
	universe_offer = []
	fill_requests()
	return true


## How much of the sky is lit, from 0 to 1. Follows lifetime stardust, so it never
## goes back; the last tenth only lights with The Big Bang.
func relight() -> float:
	if finished:
		return 1.0
	if total_earned.is_zero():
		return 0.0
	var share: float = maxf(total_earned.log10_value(), 0.0) / (log(relight_goal) / log(10.0))
	return 0.9 * minf(pow(share, 1.2), 1.0)


# --- Pip's requests ---------------------------------------------------------

## Drops requests this run can't finish and tops the list up to Requests.SLOTS.
func fill_requests() -> void:
	requests = requests.filter(func(request: Dictionary) -> bool: return Requests.is_possible(self, request))
	while requests.size() < Requests.SLOTS:
		var request := Requests.make(self, rng)
		if request.is_empty():
			break
		requests.append(request)


## Returns and clears the requests finished since the last call.
func take_new_requests() -> Array:
	var result := _new_requests.duplicate()
	_new_requests.clear()
	return result


func _check_requests() -> void:
	var done := requests.filter(func(request: Dictionary) -> bool: return Requests.is_done(self, request))
	if done.is_empty():
		return
	for request in done:
		requests.erase(request)
		_new_requests.append(request)
		star_shards += int(shard_rewards.get("request", 0))
	fill_requests()


# --- Dark Matter perks ------------------------------------------------------

func perk_def(perk_id: String) -> Dictionary:
	return find_def(perks, perk_id)


func available_dark_matter() -> float:
	return dark_matter - dark_matter_spent


func is_perk_purchased(perk_id: String) -> bool:
	return purchased_perks.has(perk_id)


func can_buy_perk(perk_id: String) -> bool:
	var def := perk_def(perk_id)
	if def.is_empty() or is_perk_purchased(perk_id):
		return false
	return available_dark_matter() >= float(def["cost"])


## Spends Dark Matter on a perk. The production bonus from Dark Matter is kept.
func buy_perk(perk_id: String) -> bool:
	if not can_buy_perk(perk_id):
		return false
	var def := perk_def(perk_id)
	dark_matter_spent += float(def["cost"])
	purchased_perks.append(perk_id)
	# A head start bought mid-run applies at once, not only from the next run.
	if def["effect"] == "starting_stardust":
		currency = currency.add(BigNumber.new(float(def["value"])))
	check_achievements()
	return true


## Stardust a new run starts with, including perks.
func run_start_stardust() -> float:
	return starting_stardust + _perk_sum("starting_stardust")


## Play time as "12m" or "2h 05m".
static func duration_text(seconds: float) -> String:
	var minutes := int(seconds / 60.0)
	if minutes < 60:
		return "%dm" % minutes
	return "%dh %02dm" % [minutes / 60, minutes % 60]


# --- Internal ---------------------------------------------------------------

func _earn(amount: RefCounted) -> void:
	currency = currency.add(amount)
	total_earned = total_earned.add(amount)
	run_earned = run_earned.add(amount)


func _perk_sum(effect: String) -> float:
	var total := 0.0
	for def in perks:
		if def["effect"] == effect and is_perk_purchased(def["id"]):
			total += float(def["value"])
	return total


func _perk_product(effect: String) -> float:
	var product := 1.0
	for def in perks:
		if def["effect"] == effect and is_perk_purchased(def["id"]):
			product *= float(def["value"])
	return product


## The entry with this id in a content list, or {}.
static func find_def(defs: Array, id: String) -> Dictionary:
	for def in defs:
		if def["id"] == id:
			return def
	return {}
