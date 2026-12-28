class_name LaunchOptions
extends RefCounted
## Options after "--" on the command line, used by screenshots and smoke runs.

var smoke: bool = false
var shot_path: String = ""
var scene: String = "menu"
var locale: String = ""


static func parse(arguments: PackedStringArray) -> LaunchOptions:
	var options: LaunchOptions = LaunchOptions.new()
	for argument: String in arguments:
		if argument == "--smoke":
			options.smoke = true
		elif argument.begins_with("--shot="):
			options.shot_path = argument.trim_prefix("--shot=")
		elif argument.begins_with("--scene="):
			options.scene = argument.trim_prefix("--scene=")
		elif argument.begins_with("--lang="):
			options.locale = argument.trim_prefix("--lang=")
	return options
