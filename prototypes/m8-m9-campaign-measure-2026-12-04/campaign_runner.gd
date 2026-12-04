extends SceneTree
## M8/M9 campaign measurement runner (copy of ../protocol2-computer-measure-v6/protocol2_runner.gd, then extended).
## Spec: docs/reviews/m8-m9-measure-spec-2026-12-04.md. v6 files are untouched.
## Args (after `--`):
##   --strategy=B0|S1|S2|S3|S4|S5     campfire strategy table (spec 1.2)
##   --dir=orig|flip                  map direction
##   --levels=2,3,4,5                 which battles to run (1 = vs01, no deck/camp)
##   --m=<float>                      override write amount (default: knobs file; 0 => zero-amount port, see ZeroPort)
##   --cards=yes|no                   add campfire cards to deck (default yes)
##   --deckmax=<n>                    override deck_max (copy of default_deck text; default file value)
##   --seedoff=<n>                    deck seed index offset (C-N noise-floor arm uses 4)
##   --straddle=yes|no                attach production straddle provider (default yes)
## Output: CAMPLEVEL (once per level), RESULT (one per game), SIGSUM, DONE.

const Decision := preload("res://prototypes/m8-m9-campaign-measure-2026-12-04/p2_decision.gd")
const C := AffinityTypes.Character
const FLIP_HEAL := "res://prototypes/heal-ab-check-2026-12-03/flip"
const FLIP_V6 := "res://prototypes/protocol2-computer-measure-v6/flip"
const PAIRS := {
	"a": [C.CHARACTER_1, C.CHARACTER_2], "b": [C.CHARACTER_1, C.CHARACTER_3], "c": [C.CHARACTER_1, C.CHARACTER_4],
	"d": [C.CHARACTER_1, C.CHARACTER_5], "e": [C.CHARACTER_2, C.CHARACTER_3], "f": [C.CHARACTER_2, C.CHARACTER_4],
	"g": [C.CHARACTER_2, C.CHARACTER_5], "h": [C.CHARACTER_3, C.CHARACTER_4], "i": [C.CHARACTER_3, C.CHARACTER_5],
	"j": [C.CHARACTER_4, C.CHARACTER_5],
}
## Spec 1.2 tables: strategy -> 4 rounds -> ops "C:a" (care pair a) / "Q:a" (question).
const STRATS := {
	"B0": [[], [], [], []],
	"S1": [["C:a", "C:b", "C:c"], ["C:d", "C:e", "C:f"], ["C:g", "C:h", "C:i"], ["C:j", "C:a", "C:b"]],
	"S2": [["Q:a", "Q:b", "Q:c"], ["Q:d", "Q:e", "Q:f"], ["Q:g", "Q:h", "Q:i"], ["Q:j", "Q:a", "Q:b"]],
	"S3": [["C:a"], ["C:a"], ["C:a"], ["C:a"]],
	"S4": [["C:a", "C:b", "C:c"], ["C:e", "C:f", "C:h"], ["C:a", "C:b", "C:c"], ["C:e", "C:f", "C:h"]],
	"S5": [["Q:a", "Q:b", "Q:c"], ["Q:e", "Q:f", "Q:h"], ["Q:a", "Q:b", "Q:c"], ["Q:e", "Q:f", "Q:h"]],
}

## Prototype-only: CampfireKnobs refuses m <= 0, so the C-A control (m=0) overrides the documented protected
## override point _signed_amount to write exactly 0.0 (the pool rejects 0.0 on rebuild; that is the point of the control).
class ZeroPort extends CampfireWritePort:
	func _signed_amount(_action: CampfireWritePort.Action) -> float:
		return 0.0

var _keep: Array = []
var _g_events := 0
var _g_nonzero := 0
var _sigs := {}
var _args := {}
var _cards_path := ""
var _heal_thr := 50
var _atk_floor := 50
var _seeds := 4
var _perms := 3
var _seed_off := 0
var _straddle := true
var _strategy := "B0"
var _dir := "orig"
var _camp: Dictionary = {}   # level -> snapshot dict
var _cur: Dictionary = {}    # snapshot for the level being run

func _init() -> void:
	for a in OS.get_cmdline_user_args():
		var s := String(a)
		if s.begins_with("--") and "=" in s:
			var kv := s.substr(2).split("=", true, 1)
			_args[kv[0]] = kv[1]
	_strategy = String(_args.get("strategy", "B0"))
	_dir = String(_args.get("dir", "orig"))
	_seed_off = int(_args.get("seedoff", "0"))
	_straddle = String(_args.get("straddle", "yes")) == "yes"
	if not STRATS.has(_strategy):
		push_error("unknown strategy")
		quit(2)
		return
	var levels: PackedStringArray = String(_args.get("levels", "2,3,4,5")).split(",")
	var max_rounds: int = 12
	if not _build_campaign():
		quit(7)
		return
	var out: Array = []
	OS.execute("git", ["rev-parse", "HEAD"], out)
	var v := Engine.get_version_info()
	print("HEADER tool=m8m9-campaign-measure strategy=%s dir=%s levels=%s build_commit=%s engine=%s m=%s cards=%s deckmax=%s seedoff=%d straddle=%s heal_thr=%d atk_floor=%d seeds=%d perms=%d" % [
		_strategy, _dir, ",".join(levels), String(out[0]).strip_edges() if out.size() > 0 else "unknown", v.get("string", "?"),
		_args.get("m", "file"), _args.get("cards", "yes"), _args.get("deckmax", "file"), _seed_off, _straddle, _heal_thr, _atk_floor, _seeds, _perms])
	for ls in levels:
		var level := int(ls)
		var paths := _paths_for(level)
		_cur = _camp[level]
		_sigs = {}
		_cards_path = "res://assets/data/cards/vs01_cards.txt" if level == 1 else "res://assets/data/cards/vs02_cards.txt"
		_print_camplevel(level)
		for si in range(_seeds):
			for pm in range(_perms):
				for vi in range(8):
					_run("use", vi, level, paths[0], paths[1], max_rounds, si, pm)
		var seen := {}
		for sg in _sigs.get("use", []):
			seen[sg] = true
		print("SIGSUM strategy=%s dir=%s level=%d distinct=%d of %d" % [_strategy, _dir, level, seen.size(), _sigs.get("use", []).size()])
	print("GUARDSUM guard_events=%d guard_nonzero=%d" % [_g_events, _g_nonzero])
	if _g_nonzero == 0:
		print("FATAL guard never applied")
		print("DONE")
		quit(3)
		return
	print("DONE")
	quit()

func _paths_for(level: int) -> Array[String]:
	if _dir == "orig":
		var n := "vs0%d" % level
		return ["res://assets/data/levels/%s_terrain.txt" % n, "res://assets/data/units/%s_roster.txt" % n]
	if level == 1:
		return ["%s/vs01_terrain_flip.txt" % FLIP_V6, "%s/vs01_roster_flip.txt" % FLIP_V6]
	return ["%s/vs0%d_terrain_flip.txt" % [FLIP_HEAL, level], "%s/vs0%d_roster_flip.txt" % [FLIP_HEAL, level]]

## ---- campaign layer (spec 1.1~1.3): REAL CampfireWritePort / CampfireCardGenerator / CampaignDeck / PoolRebuilder ----
func _states_str(pool: AffinityDataPool, k: float) -> String:
	var s := ""
	for p in range(10):
		s += str(AffinityRelation.state_of(pool, p as AffinityTypes.Pair, k))
	return s

func _v_str(pool: AffinityDataPool) -> String:
	var parts := PackedStringArray()
	for p in range(10):
		var r: AffinityDataPool.AffinityReadResult = pool.combat_strength_read(p as AffinityTypes.Pair)
		parts.append("%.2f/%d" % [r.value, r.n_pair])
	return ",".join(parts)

func _build_campaign() -> bool:
	var ledger := CampaignAffinityLedger.new()
	# Opening seed: same as BattleScreen mission 1 (links file of vs01 -> STORY_EVENT +-AMP_EXPECTED).
	var links_v: Variant = AffinityLink.links_from_text(FileAccess.get_file_as_string("res://assets/data/affinity/vs01_affinity_links.txt"))
	for link: AffinityLink in links_v:
		var ca: Variant = AffinityRosterCharacterMapper.character_for_roster_id(link.unit_a)
		var cb: Variant = AffinityRosterCharacterMapper.character_for_roster_id(link.unit_b)
		var amp: float = float(AffinityLink.AMP_EXPECTED) if link.polarity == AffinityLink.Polarity.POSITIVE else -float(AffinityLink.AMP_EXPECTED)
		ledger.append(AffinityTypes.pair_of(ca, cb), amp, AffinityTypes.Source.STORY_EVENT)
	var knobs: CampfireKnobs = CampfireKnobs.from_file()
	var port: CampfireWritePort
	if _args.has("m"):
		var mv: float = float(_args["m"])
		if mv == 0.0:
			port = ZeroPort.new(ledger, knobs)
		else:
			port = CampfireWritePort.new(ledger, CampfireKnobs.from_text("m,%s\ncamp_actions_per_round,%d\n" % [_args["m"], knobs.actions_per_round()]))
	else:
		port = CampfireWritePort.new(ledger, knobs)
	var template := CampfireCardTemplate.from_file()
	var tuning: Variant = AffinityTuning.from_text(FileAccess.get_file_as_string("res://assets/data/tuning/tuning_knobs.txt"))
	var gen := CampfireCardGenerator.new(template, (tuning as AffinityTuning).neutral_band())
	var deck_text := FileAccess.get_file_as_string("res://assets/data/campfire/default_deck.txt")
	if _args.has("deckmax"):
		deck_text = deck_text.replace("deck_max,14", "deck_max,%s" % _args["deckmax"])
	var deck: CampaignDeck = CampaignDeck.from_text(deck_text)
	var add_cards: bool = String(_args.get("cards", "yes")) == "yes"
	var base_n: int = deck.confirmed_deck_ids().size()
	var old_camp: Array[String] = []
	var writes := 0
	_camp[1] = _snapshot(ledger, deck, [] as Array[String], 0)
	var table: Array = STRATS[_strategy]
	for rnd in range(4):
		var level := rnd + 2
		port.begin_round()
		var new_ids: Array[String] = []
		var ops: Array = table[rnd]
		for i in range(ops.size()):
			var op := String(ops[i]).split(":")
			var action: CampfireWritePort.Action = CampfireWritePort.Action.CARE if op[0] == "C" else CampfireWritePort.Action.QUESTION
			var pr: Array = PAIRS[op[1]]
			var rej: CampfireWritePort.Rejection = port.confirm(pr[0], pr[1], action)
			if rej != CampfireWritePort.Rejection.NONE:
				push_error("campfire confirm rejected (round %d op %s): %s" % [rnd + 1, ops[i], CampfireWritePort.rejection_text(rej)])
				return false
			writes += 1
			if add_cards:
				var id := "camp_r%d_%d" % [rnd + 1, i]
				var card: Card = gen.generate(id, pr[0], pr[1], action, port.rebuild_pool())
				if card == null:
					push_error("generate failed")
					return false
				if not deck.add_new_card(id, card):
					push_error("add_new_card failed")
					return false
				new_ids.append(id)
		if add_cards and not new_ids.is_empty():
			# spec 1.3: keep deck_max; evict OLD camp cards first (oldest first), then this round's LAST-produced; base cards never move.
			var in_deck: Array[String] = deck.working_deck_ids()
			var old_live: Array[String] = []
			for oid in old_camp:
				if in_deck.has(oid):
					old_live.append(oid)
			var cap: int = deck.deck_max() - base_n
			var new_keep: Array[String] = []
			for ni in range(mini(new_ids.size(), cap)):
				new_keep.append(new_ids[ni])
			var remaining: int = cap - new_keep.size()
			var old_keep: Array[String] = []
			if remaining > 0:
				for oi in range(maxi(0, old_live.size() - remaining), old_live.size()):
					old_keep.append(old_live[oi])
			var keep: Array[String] = []
			keep.append_array(old_keep)
			keep.append_array(new_keep)
			var all_camp: Array[String] = []
			all_camp.append_array(old_live)
			all_camp.append_array(new_ids)
			for cid in all_camp:
				var now_in: bool = deck.working_deck_ids().has(cid)
				if keep.has(cid) and not now_in:
					deck.move_to_deck(cid)
				elif not keep.has(cid) and now_in:
					deck.move_to_collection(cid)
			if deck.confirm() != CampaignDeck.ConfirmResult.OK:
				push_error("deck confirm failed")
				return false
			old_camp.append_array(new_ids)
		_camp[level] = _snapshot(ledger, deck, old_camp, writes)
	return true

func _snapshot(ledger: CampaignAffinityLedger, deck: CampaignDeck, camp_ids: Array[String], writes: int) -> Dictionary:
	var copy := CampaignAffinityLedger.new()
	for e: CampaignAffinityLedger.Entry in ledger.records():
		copy.append(e.pair, e.m, e.source)
	var cards: Variant = CampaignCardResolver.new().cards_for_battle(2, deck)
	var in_deck := 0
	var ids: Array[String] = deck.confirmed_deck_ids()
	for cid in camp_ids:
		if ids.has(cid):
			in_deck += 1
	return {"ledger": copy, "pool": CampaignAffinityPoolRebuilder.rebuild(copy), "cards": cards, "camp_in_deck": in_deck,
		"deck_ids": ",".join(ids), "writes": writes, "ledger_len": copy.records().size()}

func _print_camplevel(level: int) -> void:
	var pool: AffinityDataPool = _cur["pool"]
	print("CAMPLEVEL strategy=%s dir=%s level=%d ledger_len=%d writes=%d camp_in_deck=%d states_k0=%s v=%s deck=%s" % [
		_strategy, _dir, level, _cur["ledger_len"], _cur["writes"], _cur["camp_in_deck"], _states_str(pool, 0.0), _v_str(pool), _cur["deck_ids"]])

## v6: nth lexicographic permutation (Lehmer code) of `base`. n == 0 returns base unchanged. Pure ordering knob.
static func _nth_perm(base: Array[int], n: int) -> Array[int]:
	var pool: Array[int] = base.duplicate()
	var out: Array[int] = []
	var m := n
	for i in range(pool.size() - 1, -1, -1):
		var fact := 1
		for j in range(2, i + 1):
			fact *= j
		var idx: int = (m / fact) % (i + 1) if fact > 0 else 0
		m = m % fact if fact > 0 else 0
		out.append(pool[idx])
		pool.remove_at(idx)
	return out

func _run(arm: String, vi: int, level: int, terrain_path: String, roster_path: String, max_rounds: int, si: int = 0, pm: int = 0) -> void:
	var use_aff: bool = arm == "use"
	var k1: int = (vi >> 2) & 1
	var k2: int = (vi >> 1) & 1  # pids order: 0 ascending, 1 descending
	var k3: int = vi & 1
	var state: BattleState = BattleState.create(_rows(FileAccess.get_file_as_string(terrain_path)), FileAccess.get_file_as_string(roster_path))
	var pids: Array[int] = []
	var eids: Array[int] = []
	for u: Unit in state.units_of(Unit.Faction.PLAYER): pids.append(u.id)
	for u: Unit in state.units_of(Unit.Faction.ENEMY): eids.append(u.id)
	pids.sort()
	eids.sort()
	if k2 == 1:
		pids.reverse()
	if pm > 0:
		pids = _nth_perm(pids, pm)  # v6: extra player action-order permutation (index 0 = v5 order)
	var order := TurnOrder.new(pids, eids)

	# Campaign pool: rebuilt from this level's ledger snapshot by the REAL CampaignAffinityPoolRebuilder (fresh per game).
	var pool: AffinityDataPool = CampaignAffinityPoolRebuilder.rebuild(_cur["ledger"])
	var prov := AffinityPhiProvider.new(state, pool)
	_keep.append(prov)
	_keep.append(pool)
	# Engine-side Phi damage: ON for both arms (spec 3.1).
	var phi_cb: Callable = func(attacker_id: int, target_id: int) -> int:
		return prov.phi(attacker_id, target_id)

	# Defender-side guard: BOTH arms (silently 0 if not attached).
	state.attach_defense_phi_provider(Callable(prov, "phi_of"))
	if _straddle:
		state.attach_straddle_provider(Callable(prov, "straddle_valid"))  # production wiring (battle_screen.gd), not in v6
	var dec = Decision.new(use_aff, k1, k3, prov if use_aff else null)
	var first_round := [-1]
	var pending := [{}]
	var g_events := [0]
	var g_nonzero := [0]

	# Measurement bookkeeping (NOT part of the decision; both arms identical).
	var min_hp := {}      # player id -> lowest hp seen at any scan
	var hp_max := {}
	for u: Unit in state.units_of(Unit.Faction.PLAYER):
		min_hp[u.id] = u.hp
		hp_max[u.id] = u.hp_max
	var phi_sum := [0.0]
	var phi_samples := [0]
	var last_sampled_round := [-1]
	var scan := func() -> void:
		var pd: Dictionary = pending[0]
		if not pd.is_empty():
			var tu: Unit = state.unit_by_id(pd["target"])
			if tu.hp < pd["hp"] or pd["damage"] == 0:
				g_events[0] += 1
				if pd["guard"] != 0:
					g_nonzero[0] += 1
			pending[0] = {}
		for u: Unit in state.units_of(Unit.Faction.PLAYER):
			min_hp[u.id] = mini(min_hp[u.id], u.hp)
	var sample_phi := func() -> void:
		if last_sampled_round[0] == order.round_number():
			return
		last_sampled_round[0] = order.round_number()
		var pos: Dictionary[int, Vector2i] = prov.positions()
		var lk: Array[AffinityLink] = prov.links()
		var tot := 0
		for u: Unit in state.units_of(Unit.Faction.PLAYER):
			if u.is_alive():
				tot += AffinityRules.bonus_for_at(u.id, pos[u.id], pos, lk)
		phi_sum[0] += tot
		phi_samples[0] += 1

	# ---- v5: real CardDeck + real CardPlaySession (no card rules re-implemented here) ----
	var deck: CardDeck = null
	var session: CardPlaySession = null
	if not _cards_path.is_empty():
		var cards_v: Variant = Card.cards_from_text(FileAccess.get_file_as_string(_cards_path))
		if cards_v == null:
			push_error("cards file rejected: %s" % _cards_path)
			quit(5)
			return
		var rng := RandomNumberGenerator.new()
		rng.seed = 1000 + vi + 100 * (si + _seed_off)  # v6 formula; seedoff shifts the seed index (C-N arm)
		if level >= 2:
			cards_v = _cur["cards"]  # campaign deck resolved by REAL CampaignCardResolver (spec 1.3)
			if cards_v == null:
				push_error("campaign deck resolve failed")
				quit(6)
				return
		deck = CardDeck.new(cards_v, rng)
		session = CardPlaySession.new(deck, state, prov.links(), NullAffinityWritePort.new(), Callable())
		session.attach_affinity_pool(pool)
		session.attach_cost_tuning(CardCostTuning.defaults())
		if _atk_floor > 0:
			# v6: a direct-damage kill must leave the action order inside the card's window (as BattleController does).
			session.attach_kill_hook(func(uid: int) -> void:
				order.remove_unit(uid))
	var atk_plays := [0]
	var atk_kills := [0]
	var atk_dmg := [0]
	var heal_round := [-1]
	var heal_plays := [0]
	var diag := [0, 0]
	var heal_try := func(s: BattleState) -> void:
		# DECISION RULE (v5, the only new one; same for both arms): once per round before the first PLAYER action,
		# play a HEAL card from hand when a legal recipient has hp*100 <= thr*hp_max (lowest hp ratio, lower id on tie).
		# Everything else (range, cost, wear, payer HP, legality) is decided by CardPlaySession.
		if session == null or _heal_thr <= 0:
			return
		# diagnostics only (not decisions): rounds where a HEAL card was in hand / and a living player unit was <= thr.
		var has_heal := false
		for hc: Card in deck.hand():
			if hc.category == Card.Category.HEAL:
				has_heal = true
		if has_heal:
			diag[0] += 1
			for pu: Unit in s.units_of(Unit.Faction.PLAYER):
				if pu.is_alive() and pu.hp < pu.hp_max and pu.hp * 100 <= _heal_thr * pu.hp_max:
					diag[1] += 1
					break
		var tried := {}
		for _n in range(10):
			var played := false
			for card: Card in deck.hand():
				if card.category != Card.Category.HEAL or tried.has(card):
					continue
				tried[card] = true
				if not session.open_hand():
					return
				if not session.select_card(card):
					session.cancel()
					continue
				var rid := -1
				if session.step() == CardPlaySession.Step.CONFIRMING:
					rid = session.selected_target_b()  # fixed-recipient (PAIR) card
				else:
					var best_ratio := 2.0
					for t: int in session.legal_targets():
						var tu: Unit = s.unit_by_id(t)
						if tu != null and tu.hp < tu.hp_max and tu.hp * 100 <= _heal_thr * tu.hp_max:
							var ratio: float = float(tu.hp) / float(tu.hp_max)
							if ratio < best_ratio or (ratio == best_ratio and t < rid):
								best_ratio = ratio
								rid = t
					if rid != -1 and not session.select_target(rid):
						rid = -1
				var ru: Unit = s.unit_by_id(rid) if rid != -1 else null
				if ru == null or ru.hp >= ru.hp_max or ru.hp * 100 > _heal_thr * ru.hp_max:
					session.cancel()
					continue
				var hp_before: int = ru.hp
				var payer_before := {}
				for pu: Unit in s.units_of(Unit.Faction.PLAYER):
					payer_before[pu.id] = pu.hp
				if session.confirm():
					heal_plays[0] += 1
					var deltas := PackedStringArray()
					for pu: Unit in s.units_of(Unit.Faction.PLAYER):
						if pu.hp != payer_before[pu.id]:
							deltas.append("%d:%d->%d" % [pu.id, payer_before[pu.id], pu.hp])
					print("HEALPLAY arm=%s v=%d round=%d card=%s recipient=%d recipient_hp=%d->%d hp_changes=%s" % [arm, vi, order.round_number(), card.id, rid, hp_before, ru.hp, ",".join(deltas)])
					played = true
					break
				session.cancel()
			if not played:
				return

	var atk_try := func(s: BattleState) -> void:
		# DECISION RULE (v6, only new one; same for both arms), once per round before the first PLAYER action, after heal_try.
		# For each DIRECT_DAMAGE / COMBO_DAMAGE card in hand (each tried once per round, <=10 plays/round), in hand order:
		#  1. skip unless session.is_card_playable(card) (range/LOS/cost/named unit all decided by CardPlaySession).
		#  2. payer: if the card names none (card_13) pick the legal payer whose hp after the HP cost is highest;
		#     the payer must keep hp*100 >= _atk_floor*hp_max AFTER paying the HP cost (PAIR/wear cost has no HP -> no floor).
		#  3. enemy: kill first (min(effect_value[x2 for combo], hp) >= hp), else most damage, ties -> lower hp, lower id.
		#  4. DIRECT: play only if kill OR damage >= HP cost paid (trade not worse than 1:1); COMBO: play if any legal enemy.
		if session == null or _atk_floor <= 0:
			return
		var tried := {}
		for _n in range(10):
			var played := false
			for card: Card in deck.hand():
				if tried.has(card) or (card.category != Card.Category.DIRECT_DAMAGE and card.category != Card.Category.COMBO_DAMAGE):
					continue
				tried[card] = true
				if not session.is_card_playable(card):
					continue
				if not session.open_hand():
					return
				if not session.select_card(card):
					session.cancel()
					continue
				var is_combo: bool = card.category == Card.Category.COMBO_DAMAGE
				if session.step() == CardPlaySession.Step.SELECTING_TARGET:
					var bp := -1
					var bhp := -1
					for pid: int in session.legal_targets():
						var pl: CardCostPlan = session.preview_cost(card, pid)
						var hc: int = pl.amount if pl.kind == CardCostPlan.Kind.HP else 0
						var pu: Unit = s.unit_by_id(pid)
						var after: int = pu.hp - hc
						if after > bhp and after * 100 >= _atk_floor * pu.hp_max and pl.is_payable():
							bhp = after
							bp = pid
					if bp == -1 or not session.select_target(bp):
						session.cancel()
						continue
				if session.step() != CardPlaySession.Step.SELECTING_ENEMY_TARGET:
					session.cancel()
					continue
				var caster: int = session.selected_target_a()
				var plan: CardCostPlan = session.preview_cost(card, caster)
				var hp_cost: int = plan.amount if plan.kind == CardCostPlan.Kind.HP else 0
				if hp_cost > 0:
					var cu: Unit = s.unit_by_id(caster)
					if (cu.hp - hp_cost) * 100 < _atk_floor * cu.hp_max or not plan.is_payable():
						session.cancel()
						continue
				var best_e := -1
				var best_kill := false
				var best_d := -1
				var best_hp := 0
				for eid: int in session.legal_targets():
					var eu: Unit = s.unit_by_id(eid)
					var reach: int = card.effect_value * (2 if is_combo else 1)
					var d: int = mini(reach, eu.hp)
					var kill: bool = d >= eu.hp
					var better := false
					if best_e == -1:
						better = true
					elif kill != best_kill:
						better = kill
					elif d != best_d:
						better = d > best_d
					elif eu.hp != best_hp:
						better = eu.hp < best_hp
					else:
						better = eid < best_e
					if better:
						best_e = eid
						best_kill = kill
						best_d = d
						best_hp = eu.hp
				if best_e == -1 or (not is_combo and not best_kill and best_d < hp_cost):
					session.cancel()
					continue
				if not session.select_target(best_e):
					session.cancel()
					continue
				var e_before: int = s.unit_by_id(best_e).hp
				if session.confirm():
					atk_plays[0] += 1
					atk_dmg[0] += session.last_direct_damage_amount()
					if session.last_direct_damage_killed():
						atk_kills[0] += 1
					print("ATKPLAY arm=%s v=%d round=%d card=%s caster=%d enemy=%d enemy_hp=%d->%d dmg=%d killed=%s cost_kind=%s cost_amount=%d" % [arm, vi, order.round_number(), card.id, caster, best_e, e_before, s.unit_by_id(best_e).hp, session.last_direct_damage_amount(), session.last_direct_damage_killed(), CardCostPlan.Kind.find_key(plan.kind), plan.amount])
					played = true
					break
				session.cancel()
			if not played:
				return

	var camp_plays := [0]
	var camp_hand_rounds := [0]
	var camp_try := func(s: BattleState) -> void:
		# DECISION RULE (spec 1.4, new, same for every strategy): before heal/attack rules, each CAMP-sourced card in hand
		# in hand order, tried once per round: play iff session.is_card_playable(card). No value judgement.
		if session == null:
			return
		var any := false
		for hc: Card in deck.hand():
			if hc.source == Card.Source.CAMP:
				any = true
		if any:
			camp_hand_rounds[0] += 1
		var tried := {}
		for _n in range(10):
			var played := false
			for card: Card in deck.hand():
				if card.source != Card.Source.CAMP or tried.has(card):
					continue
				tried[card] = true
				if not session.is_card_playable(card):
					continue
				if not session.open_hand():
					return
				if not session.select_card(card):
					session.cancel()
					continue
				if session.step() == CardPlaySession.Step.SELECTING_TARGET:
					var lt: Array = session.legal_targets()
					if lt.is_empty() or not session.select_target(lt[0]):
						session.cancel()
						continue
				if session.step() != CardPlaySession.Step.CONFIRMING:
					session.cancel()
					continue
				if session.confirm():
					camp_plays[0] += 1
					var kind := "COOP" if card.delta_def > 0 and card.delta_atk == 0 else "COMP"
					print("CAMPPLAY v=%d round=%d card=%s kind=%s payer=%d partner=%d datk=%d ddef=%d" % [vi, order.round_number(), card.id, kind, card.named_unit_id, card.partner_unit_id, card.delta_atk, card.delta_def])
					played = true
					break
				session.cancel()
			if not played:
				return

	var decide: Callable = func(s: BattleState, id: int, cm: bool, can: bool) -> Dictionary:
		# Called before every unit action => state here = state after the previous attack resolved.
		scan.call()
		var u: Unit = s.unit_by_id(id)
		if u.faction == Unit.Faction.PLAYER:
			if heal_round[0] != order.round_number():
				heal_round[0] = order.round_number()
				camp_try.call(s)
				heal_try.call(s)
				atk_try.call(s)
			if first_round[0] == -1:
				first_round[0] = order.round_number()
			var cm2: bool = cm and not (k3 == 1 and order.round_number() == 1)
			var pr: Dictionary = dec.decide(s, id, cm2, can)
			if _args.get("trace", "") == "yes":
				print("TRACE arm=%s v=%d round=%d unit=%d can_move=%s cm2=%s at=%s move_to=%s attack=%d" % [arm, vi, order.round_number(), id, cm, cm2, s.position_of(id), pr["move_to"], pr["attack"]])
			return pr
		# first ENEMY action of a round => all player units are done for this round.
		sample_phi.call()
		var er: Dictionary = GreedyTacticalAI.decide(s, id, cm, can)
		var tg: int = int(er["attack"])
		if tg != -1 and s.unit_by_id(tg) != null and s.unit_by_id(tg).faction == Unit.Faction.PLAYER:
			var bd: Dictionary = s.preview_damage_breakdown(id, tg, 0).breakdown
			pending[0] = {"target": tg, "hp": s.unit_by_id(tg).hp, "guard": int(bd["guard"]), "damage": int(bd["damage"])}
		return er
	# v5 discard policy (a rule of THIS tool, same for both arms; needed only so BattleLoop does not abort with
	# forced_discard_unresolved): discard the first non-HEAL card in hand, else the first card.
	var discard_policy: Callable = func(d: CardDeck) -> Card:
		if _atk_floor > 0:
			# v6 (attack on only): also keep DIRECT/COMBO cards; M8 adds: also keep CAMP cards (so they are not the first thing thrown away).
			for c2: Card in d.hand():
				if c2.source != Card.Source.CAMP and c2.category != Card.Category.HEAL and c2.category != Card.Category.DIRECT_DAMAGE and c2.category != Card.Category.COMBO_DAMAGE:
					return c2
		for c: Card in d.hand():
			if c.category != Card.Category.HEAL:
				return c
		return d.hand()[0]
	var links_open: int = prov.links().size()
	var ps_open: String = _states_str(pool, 0.0)
	var loop := BattleLoop.new(state, order, decide, deck, discard_policy if deck != null else Callable(), phi_cb)
	var res: Dictionary = loop.run(max_rounds)
	scan.call()
	# Round ended in player phase (victory) => the final round's phi was not sampled yet.
	# (Aborted runs already sampled their last real round in the enemy phase; round_number is then max+1.)
	if not res["aborted"]:
		sample_phi.call()

	pass  # HEALSUM dropped (log size)
	var rounds: int = res["rounds"]
	var oc: String = String(BattleState.Outcome.find_key(res["outcome"]))
	var outcome := "TIMEOUT"
	if res["outcome"] == BattleState.Outcome.VICTORY and not res["aborted"] and rounds <= max_rounds:
		outcome = "VICTORY"
	elif res["outcome"] == BattleState.Outcome.DEFEAT:
		outcome = "DEFEAT"
	var nd := 0
	if outcome == "VICTORY":
		for id in min_hp.keys():
			if min_hp[id] > 0 and 3 * int(min_hp[id]) <= int(hp_max[id]):
				nd += 1
	else:
		nd = min_hp.size()  # spec 2.2: non-clear = all player units
	var phi_avg: float = phi_sum[0] / maxf(1.0, float(phi_samples[0]))
	var hpv := PackedStringArray()
	for id in pids_sorted_for_sig(state):
		hpv.append(str(state.unit_by_id(id).hp))
	var hp_str := ",".join(hpv)
	_g_events += g_events[0]
	_g_nonzero += g_nonzero[0]
	if not _sigs.has(arm):
		_sigs[arm] = []
	_sigs[arm].append("%s|%d|%d|%s" % [outcome, rounds, nd, hp_str])
	print("RESULT strategy=%s dir=%s level=%d arm=%s v=%d seed=%d perm=%d outcome=%s rounds=%d neardeath=%d phi_avg=%.3f hp_final=%s camp_in_deck=%d camp_hand_rounds=%d camp_plays=%d links_open=%d ledger_len=%d ps_open=%s ps_end=%s aborted=%s reason=%s guard_events=%d guard_nonzero=%d" % [
		_strategy, _dir, level, arm, vi, si + _seed_off, pm, outcome, rounds, nd, phi_avg, hp_str, _cur["camp_in_deck"], camp_hand_rounds[0], camp_plays[0], links_open, _cur["ledger_len"], ps_open, _states_str(pool, 0.0), res["aborted"], res["abort_reason"], g_events[0], g_nonzero[0]])
func pids_sorted_for_sig(state: BattleState) -> Array[int]:
	var r: Array[int] = []
	for u: Unit in state.units_of(Unit.Faction.PLAYER):
		r.append(u.id)
	r.sort()
	return r

func _rows(text: String) -> PackedStringArray:
	var out := PackedStringArray()
	for raw in text.split("\n"):
		var l: String = raw.replace("\r", "")
		if not l.is_empty():
			# Fixture-only convenience: the 5x3 test fixture is smaller than Board 13x6; pad with open ground.
			# Real levels are already 13x6 so this never triggers on them.
			while l.length() < 13:
				l += "."
			out.append(l)
	var blank := ".".repeat(13)
	while out.size() < 6:
		out.append(blank)
	return out
