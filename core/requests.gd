extends RefCounted
## Pip's requests: small goals that are always on screen, each paying Star Shards.
## No UI here; GameState keeps the open ones in `requests` and scenes/main.gd
## shows them. A request is a plain Dictionary so it saves as JSON:
##   {"kind": "own", "generator": id, "target": n}     own n of a generator
##   {"kind": "earn", "target_log": x}                  gather 10^x stardust this run
##   {"kind": "stars" | "powers" | "capsules", "start": s, "target": n}
##                                                      n more of a lifetime counter

const BigNumber = preload("res://core/big_number.gd")

const SLOTS := 3
const COUNTERS := {"stars": 2, "powers": 1, "capsules": 1}


## A new request of a kind not already open. rng picks among the kinds that fit.
static func make(state, rng: RandomNumberGenerator) -> Dictionary:
	var open_kinds: Array = state.requests.map(func(r: Dictionary) -> String: return r["kind"])
	var options: Array = []
	if not open_kinds.has("own"):
		options.append(_own(state, rng))
	if not open_kinds.has("earn"):
		options.append(_earn(state))
	for kind in COUNTERS:
		if not open_kinds.has(kind):
			options.append({"kind": kind, "start": counter(state, kind), "target": COUNTERS[kind]})
	options = options.filter(func(r: Dictionary) -> bool: return is_possible(state, r))
	return {} if options.is_empty() else options[rng.randi_range(0, options.size() - 1)]


## Own a few more of a generator you have, or your first of the next one.
static func _own(state, rng: RandomNumberGenerator) -> Dictionary:
	var choices: Array = []
	for def in state.generators:
		var count: int = state.owned_count(def["id"])
		choices.append({"kind": "own", "generator": def["id"], "target": count + (10 if count < 25 else 25) if count > 0 else 1})
		if count == 0:
			break
	return choices[rng.randi_range(0, choices.size() - 1)]


## The next power of ten above this run's stardust or about four minutes of production.
static func _earn(state) -> Dictionary:
	var minutes_log: float = state.production_per_second().mul_float(240.0).log10_value()
	return {"kind": "earn", "target_log": floorf(maxf(maxf(state.run_earned.log10_value(), minutes_log), 2.0)) + 1.0}


static func counter(state, kind: String) -> int:
	if kind == "capsules":
		return state.capsules_opened
	return int(state.stats.get(kind, 0))


## Progress from 0 to 1.
static func progress(state, request: Dictionary) -> float:
	match request["kind"]:
		"own":
			return clampf(float(state.owned_count(request["generator"])) / float(request["target"]), 0.0, 1.0)
		"earn":
			return clampf(state.run_earned.log10_value() / float(request["target_log"]), 0.0, 1.0)
	return clampf(float(counter(state, request["kind"]) - int(request["start"])) / float(request["target"]), 0.0, 1.0)


static func is_done(state, request: Dictionary) -> bool:
	if request["kind"] == "earn":
		return state.run_earned.log10_value() >= float(request["target_log"])
	return progress(state, request) >= 1.0


## False for requests the current run can't finish: powers with no friend, stars in
## a universe without them, or
## a fourth kind of generator in the Small Sky challenge.
static func is_possible(state, request: Dictionary) -> bool:
	match request.get("kind", ""):
		"own":
			return not state.generator_def(request.get("generator", "")).is_empty() \
				and (state.owned_count(request["generator"]) > 0 or state.can_own_new_kind())
		"earn":
			return request.has("target_log")
		"powers":
			return state.has_any_power()
		"stars":
			return request.has("start") and request.has("target") and state.universe_value("comets") > 0.0
		"capsules":
			return request.has("start") and request.has("target")
	return false


static func text(state, request: Dictionary) -> String:
	match request["kind"]:
		"own":
			return "Own %d %s" % [int(request["target"]), state.generator_def(request["generator"])["name"]]
		"earn":
			var log_target := float(request["target_log"])
			var whole := int(floor(log_target))
			return "Gather %s stardust this run" % BigNumber.new(pow(10.0, log_target - whole), whole).to_display_string()
		"stars":
			return "Catch %d falling stars" % int(request["target"])
		"powers":
			return "Use a friend's power"
		"capsules":
			return "Open a Star Capsule"
	return ""
