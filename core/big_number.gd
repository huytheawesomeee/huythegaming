extends RefCounted
## Non-negative number stored as mantissa * 10^exponent.
##
## Incremental games outgrow float precision quickly, so values are kept as a
## mantissa in [1, 10) and an integer exponent. Zero is mantissa 0, exponent 0.
## Precision is about 15 significant digits. When two values differ in
## magnitude by more than MAX_ALIGN_DIFF orders of magnitude, the smaller one
## is treated as negligible in addition.
##
## Create values with BigNumber.new(mantissa, exponent), or BigNumber.new(value)
## for a plain float. The constructor normalizes the result.

const MAX_ALIGN_DIFF := 15

## Suffixes for exponents 3, 6, 9, ... Index 0 is unused (exponents below 3
## are shown as plain numbers).
const SUFFIXES := ["", "K", "M", "B", "T", "Qa", "Qi", "Sx", "Sp", "Oc", "No", "Dc"]

var mantissa: float = 0.0
var exponent: int = 0


func _init(m: float = 0.0, e: int = 0) -> void:
	if m <= 0.0 or is_nan(m):
		mantissa = 0.0
		exponent = 0
		return
	var shift := 0
	if m >= 10.0 or m < 1.0:
		shift = int(floor(log(m) / log(10.0)))
	mantissa = m / pow(10.0, shift)
	# Guard against floating-point drift at the boundaries.
	if mantissa >= 10.0:
		mantissa /= 10.0
		shift += 1
	elif mantissa < 1.0:
		mantissa *= 10.0
		shift -= 1
	exponent = e + shift


func is_zero() -> bool:
	return mantissa == 0.0


func add(other) -> RefCounted:
	if other.is_zero():
		return _make(mantissa, exponent)
	if is_zero():
		return _make(other.mantissa, other.exponent)
	var big = self
	var small = other
	if other.exponent > exponent:
		big = other
		small = self
	var diff: int = big.exponent - small.exponent
	if diff > MAX_ALIGN_DIFF:
		return _make(big.mantissa, big.exponent)
	return _make(big.mantissa + small.mantissa * pow(10.0, -diff), big.exponent)


## Subtracts other from self. Returns zero when other is larger, because
## values in this game never go negative.
func sub(other) -> RefCounted:
	if other.is_zero():
		return _make(mantissa, exponent)
	if cmp(other) <= 0:
		return _make(0.0, 0)
	var diff: int = exponent - other.exponent
	if diff > MAX_ALIGN_DIFF:
		return _make(mantissa, exponent)
	return _make(mantissa - other.mantissa * pow(10.0, -diff), exponent)


func mul(other) -> RefCounted:
	if is_zero() or other.is_zero():
		return _make(0.0, 0)
	return _make(mantissa * other.mantissa, exponent + other.exponent)


func mul_float(factor: float) -> RefCounted:
	return _make(mantissa * factor, exponent)


## Returns -1, 0 or 1 for self < other, equal, or greater.
func cmp(other) -> int:
	if is_zero() and other.is_zero():
		return 0
	if is_zero():
		return -1
	if other.is_zero():
		return 1
	if exponent != other.exponent:
		return -1 if exponent < other.exponent else 1
	if is_equal_approx(mantissa, other.mantissa):
		return 0
	return -1 if mantissa < other.mantissa else 1


## log10 of the value, usable far beyond float range. Zero returns -INF.
func log10_value() -> float:
	if is_zero():
		return -INF
	return log(mantissa) / log(10.0) + exponent


## Plain float value. Overflows to infinity above about 1e308.
func to_float() -> float:
	return mantissa * pow(10.0, exponent)


## Short human-readable form: 999, 1.23K, 4.50M, ..., 1.00e36.
func to_display_string() -> String:
	if is_zero():
		return "0"
	if exponent < 0:
		return "%.2f" % to_float()
	if exponent < 3:
		# Under 100, keep one decimal so a cost of 11.5 does not read as 11.
		# Values are floored, like the integer form, so they never overstate.
		var value := to_float()
		var tenths := floorf(value * 10.0) / 10.0
		if value < 100.0 and tenths != floorf(value):
			return "%.1f" % tenths
		return "%d" % int(value)
	var tier := exponent / 3
	if tier < SUFFIXES.size():
		var remainder := exponent - tier * 3
		return "%.2f%s" % [mantissa * pow(10.0, remainder), SUFFIXES[tier]]
	return "%.2fe%d" % [mantissa, exponent]


func to_dict() -> Dictionary:
	return {"m": mantissa, "e": exponent}


func _make(m: float, e: int) -> RefCounted:
	return get_script().new(m, e)
