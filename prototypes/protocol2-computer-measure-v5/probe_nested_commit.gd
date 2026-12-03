extends SceneTree
## PROBE (v5, step 3): play a HEAL card through the REAL CardPlaySession from inside BattleLoop's decide callback
## (= inside the faction-phase outer commit window). Checks nesting behaviour. Prototype only.

func _rows(text: String) -> PackedStringArray:
	var out := PackedStringArray()
	for raw in text.split("\n"):
		var l: String = raw.replace("\r", "")
		if not l.is_empty():
			while l.length() < 13:
				l += "."
			out.append(l)
	return out

func _init() -> void:
	var state: BattleState = BattleState.create(_rows(FileAccess.get_file_as_string("res://assets/data/levels/vs02_terrain.txt")), FileAccess.get_file_as_string("res://assets/data/units/vs02_roster.txt"))
	var cards_v: Variant = Card.cards_from_text(FileAccess.get_file_as_string("res://assets/data/cards/vs02_cards.txt"))
	var heal: Card = null
	var other: Card = null
	for c: Card in cards_v:
		if c.id == "card_14": heal = c
		elif other == null: other = c
	var rng := RandomNumberGenerator.new()
	rng.seed = 1
	var pool: Array[Card] = [heal, other]
	var deck := CardDeck.new(pool, rng)
	var pids: Array[int] = []
	var eids: Array[int] = []
	for u: Unit in state.units_of(Unit.Faction.PLAYER): pids.append(u.id)
	for u: Unit in state.units_of(Unit.Faction.ENEMY): eids.append(u.id)
	var order := TurnOrder.new(pids, eids)
	var links: Array[AffinityLink] = []
	var session := CardPlaySession.new(deck, state, links, NullAffinityWritePort.new(), Callable())
	session.attach_affinity_pool(AffinityDataPool.new())
	session.attach_cost_tuning(CardCostTuning.defaults())
	var done := [false]
	var decide: Callable = func(s: BattleState, id: int, cm: bool, can: bool) -> Dictionary:
		var u: Unit = s.unit_by_id(id)
		if u.faction == Unit.Faction.PLAYER and not done[0]:
			done[0] = true
			s.unit_by_id(1).hp = 5   # wound unit 1 (probe-only direct write, before any card)
			print("PROBE window_open_in_decide=%s version_before=%d hp1_before=%d hp2_before=%d hand=%d" % [s.write_window_is_open(), s.combat_state_version, s.unit_by_id(1).hp, s.unit_by_id(2).hp, deck.hand_size()])
			print("PROBE open_hand=%s" % session.open_hand())
			print("PROBE playable=%s reason=%s" % [session.is_card_playable(heal), session.card_unplayable_reason(heal)])
			print("PROBE select_card=%s step=%s" % [session.select_card(heal), session.step()])
			var lt: Array[int] = session.legal_targets()
			print("PROBE legal_targets=%s" % [lt])
			print("PROBE select_target(1)=%s" % session.select_target(1))
			print("PROBE confirm=%s" % session.confirm())
			print("PROBE version_after=%d window_open_after=%s hp1_after=%d hp2_after=%d hand=%d used=%d" % [s.combat_state_version, s.write_window_is_open(), s.unit_by_id(1).hp, s.unit_by_id(2).hp, deck.hand_size(), deck.used_size()])
		return {"move_to": null, "attack": -1}
	var loop := BattleLoop.new(state, order, decide, deck, func(d: CardDeck) -> Card: return d.hand()[0])
	print("PROBE hand_after_ctor=%d version_after_ctor=%d" % [deck.hand_size(), state.combat_state_version])
	var res: Dictionary = loop.run(1)
	print("PROBE run result outcome=%s rounds=%s aborted=%s reason=%s final_version=%d window_open_end=%s" % [res["outcome"], res["rounds"], res["aborted"], res["abort_reason"], state.combat_state_version, state.write_window_is_open()])
	quit()
