extends RefCounted
## Pure game state: currency, generators, upgrades, milestones, prestige and
## achievements.
##
## Has no scene or UI references, so everything here can be unit-tested.
## Advance time with advance(seconds). Production runs in fixed TICK_SECONDS
## steps, so the result does not depend on the frame rate.
##
## Multipliers stack like this:
##   production = sum(base_production * owned * upgrade_mult * milestone_mult)
##                * (1 + dark_matter_bonus * dark_matter)

const BigNumber = preload("res://core/big_number.gd")

const TICK_SECONDS := 0.1
## Offline progress is capped so a long absence does not trivialise the game.
const MAX_OFFLINE_SECONDS := 8.0 * 3600.0
## Upgrade target that applies to every generator.
const ALL_GENERATORS := "all"
## Upper bound for one bulk purchase, so "Max" stays bounded at absurd balances.
const MAX_BULK := 100000

## Stardust earned in the current run (since the last prestige).
var run_earned: RefCounted = BigNumber.new(0.0)
var currency: RefCounted = BigNumber.new(0.0)
var total_earned: RefCounted = BigNumber.new(0.0)
var dark_matter: float = 0.0
var prestige_count: int = 0
## Generator id -> number owned.
var owned: Dictionary = {}
## Upgrade ids bought in the current run. Cleared by prestige.
var purchased_upgrades: Array = []
## Milestone ids reached. Permanent across prestige.
var achieved_milestones: Array = []
## Achievement ids unlocked. Permanent. Ids double as future Steam API names.
var achieved_achievements: Array = []

var generators: Array = []
var upgrades: Array = []
var milestones: Array = []
var achievements: Array = []
## Stardust needed for the first collapse. Each collapse multiplies it by
## prestige_threshold_growth, so later runs take about as long as earlier ones.
var prestige_threshold := 1e8
var prestige_threshold_growth := 1.0
var dark_matter_bonus := 0.25
## Stardust a new run starts with. Without it, the first generator could never be bought.
var starting_stardust := 10.0

var _tick_accumulator := 0.0
var _new_milestones: Array = []
var _new_achievements: Array = []


## content is the Dictionary from Content.load_all().
func _init(content: Dictionary = {}) -> void:
	generators = content.get("generators", [])
	upgrades = content.get("upgrades", [])
	milestones = content.get("milestones", [])
	achievements = content.get("achievements", [])
	var config: Dictionary = content.get("config", {})
	prestige_threshold = float(config.get("prestige_threshold", prestige_threshold))
	prestige_threshold_growth = float(config.get("prestige_threshold_growth", prestige_threshold_growth))
	dark_matter_bonus = float(config.get("dark_matter_bonus", dark_matter_bonus))
	starting_stardust = float(config.get("starting_stardust", starting_stardust))
	for def in generators:
		owned[def["id"]] = 0
	currency = BigNumber.new(starting_stardust)


# --- Generators -------------------------------------------------------------

func generator_def(generator_id: String) -> Dictionary:
	return _find(generators, generator_id)


func owned_count(generator_id: String) -> int:
	return int(owned.get(generator_id, 0))


## Cost of the next purchase: base_cost * cost_growth^owned.
func cost_of(generator_id: String) -> RefCounted:
	var def := generator_def(generator_id)
	if def.is_empty():
		return BigNumber.new(0.0)
	var steps := owned_count(generator_id)
	var log_scale := steps * log(float(def["cost_growth"])) / log(10.0)
	var whole := int(floor(log_scale))
	var scale: RefCounted = BigNumber.new(pow(10.0, log_scale - whole), whole)
	return BigNumber.new(float(def["base_cost"])).mul(scale)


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


# --- Upgrades ---------------------------------------------------------------

func upgrade_def(upgrade_id: String) -> Dictionary:
	return _find(upgrades, upgrade_id)


func upgrade_cost(upgrade_id: String) -> RefCounted:
	var def := upgrade_def(upgrade_id)
	if def.is_empty():
		return BigNumber.new(0.0)
	return BigNumber.new(float(def["cost"]))


func is_upgrade_purchased(upgrade_id: String) -> bool:
	return purchased_upgrades.has(upgrade_id)


## True when the upgrade's prerequisite (if any) is met.
func is_upgrade_unlocked(upgrade_id: String) -> bool:
	var def := upgrade_def(upgrade_id)
	if def.is_empty():
		return false
	if def.has("requires_generator"):
		return owned_count(def["requires_generator"]) >= int(def["requires_owned"])
	return true


func can_buy_upgrade(upgrade_id: String) -> bool:
	if upgrade_def(upgrade_id).is_empty() or is_upgrade_purchased(upgrade_id):
		return false
	if not is_upgrade_unlocked(upgrade_id):
		return false
	return currency.cmp(upgrade_cost(upgrade_id)) >= 0


func buy_upgrade(upgrade_id: String) -> bool:
	if not can_buy_upgrade(upgrade_id):
		return false
	currency = currency.sub(upgrade_cost(upgrade_id))
	purchased_upgrades.append(upgrade_id)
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


# --- Achievements -----------------------------------------------------------
# No gameplay reward, so they never change the balance.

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
			return float(purchased_upgrades.size())
		"milestones":
			return float(achieved_milestones.size())
		"collapses":
			return float(prestige_count)
		"dark_matter":
			return dark_matter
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


## Returns and clears the achievements unlocked since the last call.
func take_new_achievements() -> Array:
	var result := _new_achievements.duplicate()
	_new_achievements.clear()
	return result


# --- Production -------------------------------------------------------------

## Product of every upgrade and milestone multiplier that applies to this generator.
func generator_multiplier(generator_id: String) -> float:
	var factor := 1.0
	for def in upgrades:
		if not is_upgrade_purchased(def["id"]):
			continue
		if def["target"] == generator_id or def["target"] == ALL_GENERATORS:
			factor *= float(def["multiplier"])
	for def in milestones:
		if is_milestone_achieved(def["id"]) and def["generator"] == generator_id:
			factor *= float(def["multiplier"])
	return factor


func global_multiplier() -> float:
	return 1.0 + dark_matter_bonus * dark_matter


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


## Adds production for time spent away. Returns the amount gained.
func apply_offline_progress(elapsed_seconds: float) -> RefCounted:
	var capped := clampf(elapsed_seconds, 0.0, MAX_OFFLINE_SECONDS)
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


## Collapses into a black hole. Keeps dark matter, milestones and achievements. Resets
## currency, generators, upgrades and the run total. Returns the gain.
func prestige() -> float:
	if not can_prestige():
		return 0.0
	var gain := prestige_gain()
	dark_matter += gain
	prestige_count += 1
	currency = BigNumber.new(starting_stardust)
	run_earned = BigNumber.new(0.0)
	for def in generators:
		owned[def["id"]] = 0
	purchased_upgrades.clear()
	_tick_accumulator = 0.0
	check_achievements()
	return gain


# --- Internal ---------------------------------------------------------------

func _earn(amount: RefCounted) -> void:
	currency = currency.add(amount)
	total_earned = total_earned.add(amount)
	run_earned = run_earned.add(amount)


func _find(defs: Array, id: String) -> Dictionary:
	for def in defs:
		if def["id"] == id:
			return def
	return {}
