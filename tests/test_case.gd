class_name TestCase
extends Node
## Base class for tests. See tests/run_tests.gd.

var errors: Array[String] = []


func check(condition: bool, message: String = "check failed") -> void:
	if not condition:
		errors.append(message)


func check_eq(actual: Variant, expected: Variant, message: String = "") -> void:
	if actual != expected:
		errors.append("%s expected <%s> got <%s>" % [message, str(expected), str(actual)])


func check_near(actual: float, expected: float, tolerance: float = 0.001, message: String = "") -> void:
	if absf(actual - expected) > tolerance:
		errors.append("%s expected ~%f got %f" % [message, expected, actual])


## Lets physics run for a number of ticks.
func wait_physics(ticks: int) -> void:
	for i in ticks:
		await get_tree().physics_frame


## Runs physics until predicate() is true or the tick budget runs out. Returns whether it became true.
func wait_until(predicate: Callable, max_ticks: int = 600) -> bool:
	for i in max_ticks:
		if predicate.call():
			return true
		await get_tree().physics_frame
	return predicate.call()
