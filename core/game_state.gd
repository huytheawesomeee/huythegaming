extends RefCounted
## Pure game state: currency, owned generators, and the production simulation.
##
## Has no scene or UI references, so everything here can be unit-tested.
## Advance time with advance(seconds). Production runs in fixed TICK_SECONDS
## steps, so the result does not depend on the frame rate.

const BigNumber = preload("res://core/big_number.gd")

const TICK_SECONDS := 0.1
## Offline progress is capped so a long absence does not trivialise the game.
const MAX_OFFLINE_SECONDS := 8.0 * 3600.0

var currency: RefCounted = BigNumber.new(0.0)
var total_earned: RefCounted = BigNumber.new(0.0)
## Generator id -> number owned.
var owned: Dictionary = {}
## Generator definitions, as loaded from data/generators.json.
var generators: Array = []

var _tick_accumulator := 0.0


func _init(definitions: Array = []) -> void:
	generators = definitions
	for def in generators:
		owned[def["id"]] = 0


func owned_count(generator_id: String) -> int:
	return int(owned.get(generator_id, 0))


## Cost of the next purchase: base_cost * cost_growth^owned.
func cost_of(generator_id: String) -> RefCounted:
	var def := _definition(generator_id)
	if def.is_empty():
		return BigNumber.new(0.0)
	var steps := owned_count(generator_id)
	var log_scale := steps * log(float(def["cost_growth"])) / log(10.0)
	var whole := int(floor(log_scale))
	var scale: RefCounted = BigNumber.new(pow(10.0, log_scale - whole), whole)
	return BigNumber.new(float(def["base_cost"])).mul(scale)


func can_buy(generator_id: String) -> bool:
	if _definition(generator_id).is_empty():
		return false
	return currency.cmp(cost_of(generator_id)) >= 0


## Buys one more of the generator. Returns false if it is unknown or unaffordable.
func buy(generator_id: String) -> bool:
	if not can_buy(generator_id):
		return false
	currency = currency.sub(cost_of(generator_id))
	owned[generator_id] = owned_count(generator_id) + 1
	return true


## Total currency per second from all owned generators.
func production_per_second() -> RefCounted:
	var total: RefCounted = BigNumber.new(0.0)
	for def in generators:
		var count := owned_count(def["id"])
		if count > 0:
			total = total.add(BigNumber.new(float(def["base_production"])).mul_float(count))
	return total


## Advances the simulation by real seconds, in whole ticks.
func advance(seconds: float) -> void:
	_tick_accumulator += seconds
	# The epsilon stops 0.1-second ticks from being lost to float rounding.
	while _tick_accumulator >= TICK_SECONDS - 0.000001:
		_tick_accumulator -= TICK_SECONDS
		_earn(production_per_second().mul_float(TICK_SECONDS))


## Adds production for time spent away. Returns the amount gained.
func apply_offline_progress(elapsed_seconds: float) -> RefCounted:
	var capped := clampf(elapsed_seconds, 0.0, MAX_OFFLINE_SECONDS)
	if capped <= 0.0:
		return BigNumber.new(0.0)
	var gained: RefCounted = production_per_second().mul_float(capped)
	_earn(gained)
	return gained


func _earn(amount: RefCounted) -> void:
	currency = currency.add(amount)
	total_earned = total_earned.add(amount)


func _definition(generator_id: String) -> Dictionary:
	for def in generators:
		if def["id"] == generator_id:
			return def
	return {}
