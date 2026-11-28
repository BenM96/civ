class_name Cost
extends RefCounted
## Maths on costs: dictionaries of ResourceDeposit.Type -> amount (what a
## unit, building or job costs, or a stockpile or budget to pay it from).


## Whether `budget` holds at least `cost` of every type.
static func fits(cost: Dictionary, budget: Dictionary) -> bool:
	for type in cost:
		if budget.get(type, 0) < cost[type]:
			return false
	return true


## What `budget` is missing to pay `cost`: Type -> amount (empty if it fits).
static func shortfall(cost: Dictionary, budget: Dictionary) -> Dictionary:
	var missing := {}
	for type in cost:
		var short: int = cost[type] - budget.get(type, 0)
		if short > 0:
			missing[type] = short
	return missing


## Every type's amount added up.
static func total(cost: Dictionary) -> int:
	var sum := 0
	for type in cost:
		sum += cost[type]
	return sum


## E.g. "2 Biomass, 1 Titanium" (amounts may be fractions, like income:
## "0.4 Titanium" - see ResourceDeposit.format_amount()).
static func format(cost: Dictionary) -> String:
	var parts: PackedStringArray = []
	for type in cost:
		parts.append("%s %s" % [ResourceDeposit.format_amount(cost[type]), ResourceDeposit.get_type_name(type)])
	return ", ".join(parts)
