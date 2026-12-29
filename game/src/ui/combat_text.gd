class_name CombatText
extends RefCounted
## Turns what the player may know and what happened into sentences.

const Kind = CombatEvent.Kind


static func intent(view: Dictionary, fight: Combat) -> String:
	var foe: EnemyState = fight.enemies[view["enemy"]]
	var out: String = _tr("enemy." + foe.id)
	if view.has("target"):
		out += _tr("combat.intent_exact").format({"action": _tr("act." + view["action"]), "part": _tr("part." + view["target"]), "damage": view["damage"]})
	elif view.has("action"):
		out += _tr("combat.intent_kind").format({"action": _tr("act." + view["action"])}) if view["action"] != "" else _tr("combat.intent_none")
	else:
		out += _tr("combat.intent_sound")
	if view.get("maiming_now", false):
		out += " " + _tr("combat.maiming_now")
	elif view["warning"]:
		out += " " + _tr("combat.maiming_next")
	return out


static func event(entry: CombatEvent, fight: Combat) -> String:
	var foe: String = _tr("enemy." + fight.enemies[entry.enemy].id) if entry.enemy >= 0 else ""
	var words: Dictionary = {"enemy": foe, "part": _tr("part." + entry.part) if entry.part != &"" else "", "amount": entry.amount}
	match entry.kind:
		Kind.LIGHT_CHANGED:
			return _tr("event.light_%d" % entry.amount)
		Kind.ENEMY_HIT:
			words["action"] = _tr("act." + entry.detail)
		Kind.WOUND:
			return _tr("event.wound_heavy" if entry.amount == HeroBody.Wound.HEAVY else "event.wound_light").format(words)
		Kind.STATUS, Kind.STATUS_DAMAGE:
			words["status"] = _tr("status." + entry.detail)
		Kind.ENEMY_IDLE:
			return _tr("event.idle_" + entry.detail).format(words)
		Kind.ITEM_USED:
			words["item"] = _tr("item." + entry.detail)
		Kind.NAME_GIVEN:
			words["name"] = _tr("ash." + entry.detail)
		Kind.FINISHED:
			return ""
	return _tr("event." + Kind.keys()[entry.kind].to_lower()).format(words)


static func _tr(key: String) -> String:
	return TranslationServer.translate(key)
