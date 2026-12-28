class_name DialogueCheck
extends RefCounted
## Static validation: dead ends, unreachable nodes, undeclared facts, unknown texts and speakers.

var problems: PackedStringArray = []
var _graph: DialogueGraph
var _facts: WorldFacts
var _has_text: Callable
var _targets: Dictionary[String, bool] = {}


func _init(graph: DialogueGraph, facts: WorldFacts, has_text: Callable) -> void:
	_graph = graph
	_facts = facts
	_has_text = has_text
	problems.append_array(graph.errors)
	for node: String in graph.nodes:
		if not _block(graph.nodes[node], node):
			problems.append("%s: can run off its end without '-> END'" % node)
	_check_reachable()


## Returns true when every path through the block leaves it on purpose.
func _block(ops: Array, node: String) -> bool:
	for op: Dictionary in ops:
		match op["op"]:
			"goto":
				_target(op["to"], node)
				return true
			"line":
				_text(op["key"], node)
				_text("name." + op["who"], node)
			"set", "add":
				var value: Variant = _facts.read(StringName(op["fact"]))
				if value == null or typeof(value) != typeof(op["value"]):
					problems.append("%s: cannot %s '%s'" % [node, op["op"], op["fact"]])
			"if":
				_condition(op["when"], node)
				var both: bool = _block(op["then"], node)
				both = _block(op["else"], node) and both
				if both:
					return true
			"choices":
				_choices(op["items"], node)
				return true
	return false


func _choices(items: Array, node: String) -> void:
	var free: bool = false
	for item: Dictionary in items:
		_text(item["key"], node)
		_condition(item["when"], node)
		_target(item["to"], node)
		free = free or item["when"] == ""
	if not free:
		problems.append("%s: every choice is conditional, the player may be stuck" % node)


func _condition(text: String, node: String) -> void:
	for problem: String in Condition.problems(text, _facts):
		problems.append("%s: %s" % [node, problem])


func _text(text_key: String, node: String) -> void:
	if not _has_text.call(text_key):
		problems.append("%s: no text for '%s'" % [node, text_key])


func _target(to: String, from: String) -> void:
	if to != DialogueGraph.END and not _graph.nodes.has(to):
		problems.append("%s: leads to unknown node '%s'" % [from, to])
	_targets[to] = true


func _check_reachable() -> void:
	for node: String in _graph.nodes:
		if node != _graph.first and not _targets.has(node):
			problems.append("%s: nothing leads here" % node)
	if not _targets.has(DialogueGraph.END):
		problems.append("the conversation never ends")
