class_name CombatEvent
extends RefCounted
## One thing that happened. The view replays the ordered list and the log explains it.

enum Kind {
	LIGHT_CHANGED, FLARE, HERO_HIT, HERO_MISS, PART_LOST, ENEMY_DOWN, ENEMY_SPARED,
	ENEMY_HIT, ENEMY_MISS, ENEMY_IDLE, WOUND, LIMB_LOST, STATUS, STATUS_DAMAGE,
	LIGHT_STOLEN, ITEM_USED, NAMED, NAME_IGNORED, FLED, FINISHED,
	ALLY_READY, ALLY_HIT, ALLY_DOWN, NAME_GIVEN,
}

const HERO: int = -1

var kind: Kind
var enemy: int = HERO
var part: StringName = &""
var amount: int = 0
var detail: String = ""


static func make(event_kind: Kind, enemy_index: int = HERO, part_id: StringName = &"", value: int = 0, text: String = "") -> CombatEvent:
	var event: CombatEvent = CombatEvent.new()
	event.kind = event_kind
	event.enemy = enemy_index
	event.part = part_id
	event.amount = value
	event.detail = text
	return event


func _to_string() -> String:
	return "%s enemy=%d part=%s amount=%d %s" % [Kind.keys()[kind], enemy, part, amount, detail]
