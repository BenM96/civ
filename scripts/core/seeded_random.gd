class_name SeededRandom
extends RefCounted
## Helpers for the game's seeded dice (RandomNumberGenerators seeded from the
## map seed, the turn... so the same game always plays out the same way).


## Shuffles `list` in place with `rng` (Fisher-Yates). Array.shuffle() would
## use the global, unseeded generator.
static func shuffle(list: Array, rng: RandomNumberGenerator) -> void:
	for i in range(list.size() - 1, 0, -1):
		var j := rng.randi_range(0, i)
		var swap: Variant = list[i]
		list[i] = list[j]
		list[j] = swap
