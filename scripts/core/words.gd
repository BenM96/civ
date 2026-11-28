class_name Words
extends RefCounted
## Small helpers for text shown to the player.


## 1 -> "1st", 2 -> "2nd", 11 -> "11th", 23 -> "23rd".
static func ordinal(n: int) -> String:
	var suffix := "th"
	if n % 100 < 11 or n % 100 > 13:
		match n % 10:
			1: suffix = "st"
			2: suffix = "nd"
			3: suffix = "rd"
	return "%d%s" % [n, suffix]
