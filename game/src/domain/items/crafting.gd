class_name Crafting
extends RefCounted
## Recipes and experiments. A burned person can take a recipe out of the world.

const FAILURE: String = "strange_paste"

var _recipes: Dictionary
var _facts: WorldFacts


func _init(recipes: Dictionary, facts: WorldFacts) -> void:
	_recipes = recipes
	_facts = facts


func remembered(id: String) -> bool:
	return Condition.holds(_recipes[id].get("when", ""), _facts)


## What these ingredients would make. Unknown mixtures give something weak, never nothing.
func result_of(ingredients: Dictionary) -> String:
	for id: String in _recipes:
		if remembered(id) and _same(_recipes[id]["needs"], ingredients):
			return id
	return FAILURE


## Returns the made item, or "" when nothing was spent.
func craft(ingredients: Dictionary, bag: Inventory) -> String:
	if ingredients.is_empty() or not bag.has_all(ingredients):
		return ""
	var made: String = result_of(ingredients)
	for id: String in ingredients:
		bag.remove(id, int(ingredients[id]))
	if bag.add(made) > 0:
		for id: String in ingredients:
			bag.add(id, int(ingredients[id]))
		return ""
	return made


static func _same(needs: Dictionary, given: Dictionary) -> bool:
	return needs.size() == given.size() and needs.keys().all(func(id: String) -> bool: return int(given.get(id, 0)) == int(needs[id]))
