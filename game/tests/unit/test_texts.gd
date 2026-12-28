extends GutTest
## Keys that the code builds while running. The content validator cannot see them.


func _keys() -> PackedStringArray:
	var keys: PackedStringArray = []
	var enemies: Dictionary = ContentLoader.read_json("res://content/enemies/enemies.json")
	for id: String in enemies:
		keys.append("enemy." + id)
		for part: String in enemies[id]["parts"]:
			keys.append("part." + part)
		for action: String in enemies[id]["actions"]:
			keys.append("act." + action)
			if enemies[id]["actions"][action].has("inflicts"):
				keys.append("status." + enemies[id]["actions"][action]["inflicts"])
	for part: StringName in HeroBody.PARTS:
		keys.append("part." + part)
	for id: String in ContentLoader.items():
		keys.append_array(["item." + id, "item.%s.text" % id])
	for id: String in ContentLoader.recipes():
		keys.append("item." + id)
	for id: String in ContentLoader.names():
		keys.append("ash." + id)
	var rooms: Dictionary = ContentLoader.rooms()
	for id: String in rooms:
		keys.append("room." + id)
		for thing: Dictionary in rooms[id]["things"].values():
			if thing["type"] in ["npc", "pickup", "ash", "refuge", "grave", "sign", "way"]:
				keys.append("prompt." + thing["type"])
			if thing["type"] == "sign":
				keys.append(thing["text"])
	for state: int in Lantern.State.size():
		keys.append_array(["light.%d" % state, "combat.light_%d" % state, "event.light_%d" % state])
	for outcome: int in range(1, Combat.Outcome.size()):
		keys.append("combat.done_%d" % outcome)
	for wound: int in range(1, HeroBody.Wound.size()):
		keys.append("status.wound_%d" % wound)
	for speed: String in Settings.TEXT_SPEEDS:
		keys.append("menu.speed_" + speed)
	keys.append_array(["event.idle_stunned", "event.idle_disarmed", "status.stunned", "event.wound_light", "event.wound_heavy"])
	for kind: String in CombatEvent.Kind.keys():
		if not kind in ["LIGHT_CHANGED", "WOUND", "ENEMY_IDLE", "FINISHED"]:
			keys.append("event." + kind.to_lower())
	return keys


func test_every_key_built_by_the_code_has_text_in_both_languages() -> void:
	var before: String = TranslationServer.get_locale()
	for locale: String in ["ru", "en"]:
		TranslationServer.set_locale(locale)
		for key: String in _keys():
			var text: String = TranslationServer.translate(key)
			assert_true(text != key and text != "", "%s: %s" % [locale, key])
	TranslationServer.set_locale(before)
