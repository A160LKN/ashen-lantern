class_name DialogueGraph
extends RefCounted
## Parsed conversation. Syntax (indent with tabs, see docs/TECHNICAL_ARCHITECTURE.md):
##   ~ node
##   if <condition>            else
##   speaker [mood]: text.key
##   set fact = value          add fact 1
##   - text.key [tag] if <condition> -> node
##   -> node                   (END closes the conversation)

const END: String = "END"

var nodes: Dictionary[String, Array] = {}
var first: String = ""
var errors: PackedStringArray = []
var _lines: Array[Dictionary] = []
var _at: int = 0


static func parse(text: String) -> DialogueGraph:
	var graph: DialogueGraph = DialogueGraph.new()
	var number: int = 0
	for raw: String in text.split("\n"):
		number += 1
		var body: String = raw.strip_edges()
		if body != "" and not body.begins_with("#"):
			graph._lines.append({"text": body, "depth": raw.length() - raw.lstrip("\t").length(), "number": number})
	while graph._at < graph._lines.size():
		var line: Dictionary = graph._lines[graph._at]
		var header: String = line["text"]
		graph._at += 1
		if not header.begins_with("~ "):
			graph._fail(line, "expected '~ node'")
			continue
		var node: String = header.substr(2)
		if graph.nodes.has(node):
			graph._fail(line, "node '%s' is declared twice" % node)
		if graph.first == "":
			graph.first = node
		graph.nodes[node] = graph._block(0)
	return graph


func _block(depth: int) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	while _at < _lines.size():
		var line: Dictionary = _lines[_at]
		var text: String = line["text"]
		if text.begins_with("~ ") or line["depth"] < depth:
			break
		if line["depth"] > depth:
			_fail(line, "unexpected indent")
		_at += 1
		if text.begins_with("if "):
			out.append({"op": "if", "when": text.substr(3), "then": _block(depth + 1), "else": []})
		elif text == "else":
			var body: Array[Dictionary] = _block(depth + 1)
			if out.is_empty() or out.back()["op"] != "if":
				_fail(line, "'else' without 'if'")
			else:
				out.back()["else"] = body
		elif text.begins_with("- "):
			if out.is_empty() or out.back()["op"] != "choices":
				out.append({"op": "choices", "items": []})
			out.back()["items"].append(_choice(line))
		else:
			out.append(_simple(line))
	return out


func _simple(line: Dictionary) -> Dictionary:
	var text: String = line["text"]
	if text.begins_with("-> "):
		return {"op": "goto", "to": text.substr(3).strip_edges()}
	if text.begins_with("set "):
		var sides: PackedStringArray = text.substr(4).split("=", true, 1)
		if sides.size() == 2 and Condition.literal(sides[1].strip_edges()) != null:
			return {"op": "set", "fact": sides[0].strip_edges(), "value": Condition.literal(sides[1].strip_edges())}
	if text.begins_with("add "):
		var words: PackedStringArray = text.substr(4).split(" ", false)
		if words.size() == 2 and words[1].is_valid_int():
			return {"op": "add", "fact": words[0], "value": words[1].to_int()}
	var colon: int = text.find(": ")
	if colon > 0:
		var who: PackedStringArray = text.left(colon).replace("]", "").split(" [")
		return {"op": "line", "who": who[0], "mood": who[1] if who.size() > 1 else "calm", "key": text.substr(colon + 2).strip_edges()}
	_fail(line, "cannot read '%s'" % text)
	return {"op": "goto", "to": END}


func _choice(line: Dictionary) -> Dictionary:
	var arrow: PackedStringArray = (line["text"] as String).substr(2).split(" -> ")
	if arrow.size() != 2:
		_fail(line, "a choice needs '-> node'")
		return {"key": "", "tag": "", "when": "", "to": END}
	var parts: PackedStringArray = arrow[0].split(" if ", true, 1)
	var head: PackedStringArray = parts[0].replace("]", "").split(" [")
	return {
		"key": head[0].strip_edges(), "tag": head[1].strip_edges() if head.size() > 1 else "",
		"when": parts[1].strip_edges() if parts.size() > 1 else "", "to": arrow[1].strip_edges(),
	}


func _fail(line: Dictionary, message: String) -> void:
	errors.append("line %d: %s" % [line["number"], message])
