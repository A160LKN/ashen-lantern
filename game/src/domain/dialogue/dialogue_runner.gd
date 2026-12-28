class_name DialogueRunner
extends RefCounted
## Walks a graph over the shared facts. The view asks for steps and answers choices.

enum Step { LINE, CHOICES, END }

var step: Step = Step.END
var who: String = ""
var mood: String = ""
var key: String = ""
var choices: Array[Dictionary] = []

var _graph: DialogueGraph
var _facts: WorldFacts
var _cause: String
var _stack: Array[Dictionary] = []


func _init(graph: DialogueGraph, facts: WorldFacts, cause: String) -> void:
	_graph = graph
	_facts = facts
	_cause = cause
	_enter(graph.first)
	advance()


## Moves to the next line or choice. While choices are open it does nothing.
func advance() -> void:
	if step == Step.CHOICES and not choices.is_empty():
		return
	while not _stack.is_empty():
		var frame: Dictionary = _stack.back()
		if frame["at"] >= frame["ops"].size():
			_stack.pop_back()
			continue
		var op: Dictionary = frame["ops"][frame["at"]]
		frame["at"] += 1
		if _run(op):
			return
	step = Step.END


func choose(index: int) -> bool:
	if step != Step.CHOICES or index < 0 or index >= choices.size():
		return false
	var target: String = choices[index]["to"]
	choices = []
	step = Step.LINE
	_enter(target)
	advance()
	return true


## Returns true when the player has something to see.
func _run(op: Dictionary) -> bool:
	match op["op"]:
		"line":
			step = Step.LINE
			who = op["who"]
			mood = op["mood"]
			key = op["key"]
			return true
		"choices":
			choices.assign(op["items"].filter(func(item: Dictionary) -> bool: return Condition.holds(item["when"], _facts)))
			step = Step.CHOICES
			return not choices.is_empty()
		"if":
			_stack.append({"ops": op["then"] if Condition.holds(op["when"], _facts) else op["else"], "at": 0})
		"set":
			_facts.write(StringName(op["fact"]), op["value"], _cause)
		"add":
			_facts.write(StringName(op["fact"]), _facts.read(StringName(op["fact"])) + op["value"], _cause)
		"goto":
			_enter(op["to"])
	return false


func _enter(node: String) -> void:
	_stack.clear()
	if node != DialogueGraph.END:
		_stack.append({"ops": _graph.nodes[node], "at": 0})
