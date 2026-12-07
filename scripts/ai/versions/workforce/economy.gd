extends AiEconomy
## The "workforce" version's economy: the techs that raise the Builder limit
## (and those before them on their trees) count as priority techs, ahead of
## the base AI's Barracks and Med Bay paths.


func _on_priority_path(tech_id: String) -> bool:
	return _on_workforce_path(tech_id) or super(tech_id)


## Whether `tech_id` is a Workforce tech we haven't got, or one before it on
## its tree.
func _on_workforce_path(tech_id: String) -> bool:
	var trees := ai.player.tech_trees
	for tree: Array in trees.trees:
		if not tech_id in tree:
			continue
		var index := tree.find(tech_id)
		for i in range(index, tree.size()):
			var tech := TechList.get_tech(tree[i])
			if tech and tech.builder_limit_bonus > 0 and not ai.player.has_tech(tech.id):
				return true
	return false
