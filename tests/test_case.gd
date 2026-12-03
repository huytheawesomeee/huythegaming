extends RefCounted
## Base class for test files.
##
## Create a file named test_<something>.gd in this folder that extends this
## script, and add methods whose names start with "test_". The runner in
## test_runner.gd calls each one and reports the assertions that failed.

## Name of the test method currently running. Set by the runner.
var current_test := ""

## Failure messages recorded for the current test method.
var failures: Array[String] = []


func assert_true(condition: bool, message := "") -> void:
	if not condition:
		_fail("expected true" + _suffix(message))


func assert_eq(actual: Variant, expected: Variant, message := "") -> void:
	if actual != expected:
		_fail("expected %s but got %s%s" % [str(expected), str(actual), _suffix(message)])


## Checks two floats match within tolerance.
func assert_near(actual: float, expected: float, tolerance := 0.0001, message := "") -> void:
	if absf(actual - expected) > tolerance:
		_fail("expected %s but got %s%s" % [str(expected), str(actual), _suffix(message)])


func _fail(text: String) -> void:
	failures.append("%s: %s" % [current_test, text])


func _suffix(message: String) -> String:
	return "" if message.is_empty() else " (%s)" % message
