extends Tech
## FLEXIBLE: can be moved to another tier or used as filler without asking.
## +1 Builder limit (Workforce II, an extra one in tier 2). Removed: its slot went to Labwork.


func _init() -> void:
	super("workforce_2", "Workforce II")
	builder_limit_bonus = 1
