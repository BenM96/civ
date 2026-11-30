extends Tech
## FLEXIBLE: can be moved to another tier or used as filler without asking.
## +1 Builder limit (Workforce III). Removed: tier 4 had one too many when CCTV moved there.


func _init() -> void:
	super("workforce_5", "Workforce III")
	builder_limit_bonus = 1
