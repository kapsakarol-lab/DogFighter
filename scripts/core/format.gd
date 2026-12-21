class_name Format
extends RefCounted


# 12345.6 -> "12,346"
static func thousands(value: float) -> String:
	var digits: String = str(absi(roundi(value)))
	var result: String = ""
	while digits.length() > 3:
		result = "," + digits.right(3) + result
		digits = digits.left(-3)
	return ("-" if value <= -0.5 else "") + digits + result
