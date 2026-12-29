extends SceneTree
## Balance report: godot --headless --path game -s tools/balance_report.gd -- [--enemy=id] [--check]
## With --check it exits with 1 when a target from the design document is missed.

const FIGHTS: int = 800
const MAX_ROUNDS: int = 40

var _missed: PackedStringArray = []


func _init() -> void:
	var catalog: EnemyCatalog = ContentLoader.enemies()
	var only: String = ""
	for argument: String in OS.get_cmdline_user_args():
		if argument.begins_with("--enemy="):
			only = argument.trim_prefix("--enemy=")
	print("enemy                 policy        win%  blood  fuel  rounds")
	for id: String in catalog.ids():
		if only == "" or only == id:
			_report_enemy(catalog, id)
	for line: String in _missed:
		print("target missed: ", line)
	quit(1 if "--check" in OS.get_cmdline_user_args() and not _missed.is_empty() else 0)


func _report_enemy(catalog: EnemyCatalog, id: String) -> void:
	var wins: Dictionary[CombatBot.Policy, float] = {}
	var rounds: Dictionary[CombatBot.Policy, float] = {}
	for policy: CombatBot.Policy in CombatBot.Policy.values():
		var result: Vector2 = _fight_many(catalog, id, policy)
		wins[policy] = result.x
		rounds[policy] = result.y
	var reader: float = wins[CombatBot.Policy.READER]
	if catalog.is_boss(id):
		_expect(reader, 0.45, 0.65, id + " first try")
		_expect(wins[CombatBot.Policy.EXPERT], 0.80, 1.0, id + " with knowledge")
		_expect(rounds[CombatBot.Policy.READER], 8.0, 15.0, id + " rounds")
	else:
		_expect(reader, 0.80, 0.95, id + " reader")
		_expect(rounds[CombatBot.Policy.READER], 3.0, 6.0, id + " rounds")
	# Hald makes a fight safer. He must not make it certain, and the boss keeps her target.
	var together: float = _fight_many(catalog, id, CombatBot.Policy.READER, CombatRules.ALLY_STRENGTH).x
	_expect(together, 0.45 if catalog.is_boss(id) else 0.80, 0.65 if catalog.is_boss(id) else 0.995, id + " with Hald")
	_expect(wins[CombatBot.Policy.RANDOM], 0.0, 0.5, id + " random")


func _expect(value: float, low: float, high: float, what: String) -> void:
	if value < low or value > high:
		_missed.append("%s: %.2f, wanted %.2f to %.2f" % [what, value, low, high])


## Returns the share of wins and the mean number of rounds.
func _fight_many(catalog: EnemyCatalog, id: String, policy: CombatBot.Policy, ally: int = 0) -> Vector2:
	var wins: int = 0
	var blood: int = 0
	var fuel: float = 0.0
	var rounds: int = 0
	for i: int in FIGHTS:
		var lantern: Lantern = Lantern.new()
		lantern.fuel = 60.0
		var foes: Array[EnemyState] = catalog.spawn(id, 3 if id == "hushed" else 1)
		var fight: Combat = Combat.new(HeroBody.new(), lantern, foes, RandomStreams.new(i))
		fight.supplies = {"bandage": 1}
		if ally > 0:
			fight.join("hald", ally)
		if policy == CombatBot.Policy.EXPERT and catalog.is_boss(id):
			fight.known.assign([foes[0].definition["naming"]["needs"]])
		var bot: CombatBot = CombatBot.new(policy, i)
		while fight.outcome == Combat.Outcome.RUNNING and fight.round_number < MAX_ROUNDS:
			bot.play_round(fight)
		wins += int(fight.outcome in [Combat.Outcome.WON, Combat.Outcome.SPARED])
		blood += HeroBody.BLOOD_MAX - fight.hero.blood
		fuel += 60.0 - lantern.fuel
		rounds += fight.round_number
	var policy_name: String = CombatBot.Policy.keys()[policy] + ("+HALD" if ally > 0 else "")
	print("%s %s %4d%% %5d %5d %7.1f" % [id.rpad(21), policy_name.rpad(12), roundi(100.0 * wins / FIGHTS), blood / FIGHTS, roundi(fuel / FIGHTS), float(rounds) / FIGHTS])
	return Vector2(float(wins) / FIGHTS, float(rounds) / FIGHTS)
