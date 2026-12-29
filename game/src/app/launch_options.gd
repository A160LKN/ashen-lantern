class_name LaunchOptions
extends RefCounted
## Options after "--" on the command line, for screenshots and automatic play.

var smoke: bool = false
var playthrough: bool = false
## An outcome of "Whose Well" to play to.
var well: String = ""
## Play the way below: Vedan, the crypt threshold, the mine.
var depths: bool = false
## Measure room changes and frame times, print them and quit.
var measure: bool = false
var shot_path: String = ""
var scene: String = "menu"
var locale: String = ""


static func parse(arguments: PackedStringArray) -> LaunchOptions:
	var options: LaunchOptions = LaunchOptions.new()
	for argument: String in arguments:
		if argument == "--smoke":
			options.smoke = true
		elif argument == "--playthrough":
			options.playthrough = true
		elif argument.begins_with("--shot="):
			options.shot_path = argument.trim_prefix("--shot=")
		elif argument == "--depths":
			options.depths = true
		elif argument == "--measure":
			options.measure = true
		elif argument.begins_with("--well="):
			options.well = argument.trim_prefix("--well=")
		elif argument.begins_with("--scene="):
			options.scene = argument.trim_prefix("--scene=")
		elif argument.begins_with("--lang="):
			options.locale = argument.trim_prefix("--lang=")
	return options


## Automatic runs never touch the player's own files.
func automatic() -> bool:
	return smoke or playthrough or well != "" or depths or measure or shot_path != ""
