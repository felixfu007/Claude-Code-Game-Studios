extends SceneTree
## G1 probe: does a CampfireWritePort write on a pair NOT in the map's affinity file reach AffinityPhiProvider.links()/phi?
const C := AffinityTypes.Character
func _rows(text: String) -> PackedStringArray:
	var out := PackedStringArray()
	for raw in text.split("\n"):
		var l: String = raw.replace("\r", "")
		if not l.is_empty():
			while l.length() < 13: l += "."
			out.append(l)
	return out
func _init() -> void:
	var state: BattleState = BattleState.create(_rows(FileAccess.get_file_as_string("res://assets/data/levels/vs02_terrain.txt")), FileAccess.get_file_as_string("res://assets/data/units/vs02_roster.txt"))
	var ledger := CampaignAffinityLedger.new()
	ledger.append(AffinityTypes.pair_of(C.CHARACTER_1, C.CHARACTER_2), 1.0, AffinityTypes.Source.STORY_EVENT)
	ledger.append(AffinityTypes.pair_of(C.CHARACTER_3, C.CHARACTER_4), -1.0, AffinityTypes.Source.STORY_EVENT)
	var prov := AffinityPhiProvider.new(state, CampaignAffinityPoolRebuilder.rebuild(ledger))
	print("PROBE before: links=%d" % prov.links().size())
	var knobs := CampfireKnobs.from_file()
	var port := CampfireWritePort.new(ledger, knobs)
	port.begin_round()
	var r1 := port.confirm(C.CHARACTER_1, C.CHARACTER_3, CampfireWritePort.Action.CARE)
	var r2 := port.confirm(C.CHARACTER_1, C.CHARACTER_5, CampfireWritePort.Action.CARE)
	var r3 := port.confirm(C.CHARACTER_2, C.CHARACTER_4, CampfireWritePort.Action.QUESTION)
	print("PROBE confirm rejections = %d %d %d, ledger=%d" % [r1, r2, r3, ledger.records().size()])
	var prov2 := AffinityPhiProvider.new(state, CampaignAffinityPoolRebuilder.rebuild(ledger))
	var lk := prov2.links()
	print("PROBE after: links=%d" % lk.size())
	for l in lk:
		print("PROBE link %d-%d polarity=%d" % [l.unit_a, l.unit_b, l.polarity])
	var tot0 := 0; var tot1 := 0
	for u: Unit in state.units_of(Unit.Faction.PLAYER):
		print("PROBE phi_of unit %d at %s before=%d after=%d" % [u.id, state.position_of(u.id), prov.phi_of(u.id), prov2.phi_of(u.id)])
	print("PROBE state C1C3=%d C1C5=%d C2C4=%d (0=NONE?)" % [AffinityRelation.state_of(prov2._pool, AffinityTypes.pair_of(C.CHARACTER_1, C.CHARACTER_3), 0.0), AffinityRelation.state_of(prov2._pool, AffinityTypes.pair_of(C.CHARACTER_1, C.CHARACTER_5), 0.0), AffinityRelation.state_of(prov2._pool, AffinityTypes.pair_of(C.CHARACTER_2, C.CHARACTER_4), 0.0)])
	print("PROBE enum RelationState: ", AffinityRelation.RelationState)
	quit()
