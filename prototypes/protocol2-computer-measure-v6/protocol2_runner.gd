extends SceneTree
## ATTEMPT-2 (v2). Registration: docs/reviews/protocol2-attempt2-registration-2026-10-30.md. Copied from ../protocol2-computer-measure/.
## Level 1 (vs01) additionally requires --r2=yes (anti-accident guard; coordinator-only run R2).
## Protocol-2 computer measurement runner. Spec: docs/reviews/protocol2-threshold-locked-2026-10-30.md
## Prototype only. Usage (after `--`):
##   --level=<n>            row of campaign_sequence.txt (default 2; vs01 must be chosen explicitly: --level=1)
##   --terrain= --roster= --affinity=   explicit res:// paths (override --level; for fixture debugging)
##   --arms=ignore,use      default both
##   --variants=0,1,...,7   default all 8
##   --max-rounds=12        default 12 (spec 2.1)
## Output: one `RESULT ...` line per game, then `DONE`.

const SEQ := "res://assets/data/levels/campaign_sequence.txt"
const Decision := preload("res://prototypes/protocol2-computer-measure-v6/p2_decision.gd")

var _keep: Array = []
var _g_events := 0
var _g_nonzero := 0
var _sigs := {}  # arm -> Array of signature strings
var _args := {}
var _cards_path := ""      # v5: card table res:// path; "" = no deck (v4 behaviour)
var _heal_thr := 0         # v5: play HEAL when a legal recipient has hp*100 <= thr*hp_max; 0 = never
var _atk_floor := 0        # v6: attack-card play on iff > 0; payer must keep hp*100 >= floor*hp_max after paying HP cost
var _seeds := 1            # v6: deck-draw seed count (seed index 0 == v5's 1000+vi)
var _perms := 1            # v6: player action-order permutation count (index 0 == v5's order)
var _seeds_given := false
var _perms_given := false
var _deck_default := false

func _init() -> void:
	for a in OS.get_cmdline_user_args():
		var s := String(a)
		if s.begins_with("--") and "=" in s:
			var kv := s.substr(2).split("=", true, 1)
			_args[kv[0]] = kv[1]
	var level: int = int(_args.get("level", "2"))
	if level == 1 and _args.get("r2", "") != "yes" and not _args.has("terrain"):
		push_error("level 1 refused (needs --r2=yes)")
		quit(4)
		return
	var terrain: String = _args.get("terrain", "")
	var roster: String = _args.get("roster", "")
	var affinity: String = _args.get("affinity", "")
	if terrain.is_empty():
		for line in FileAccess.get_file_as_string(SEQ).split("\n"):
			var l := line.strip_edges()
			if l.is_empty() or l.begins_with("#"):
				continue
			var r := l.split(",")
			if int(r[0]) == level:
				terrain = r[1]
				roster = r[2]
				affinity = r[3]
				_cards_path = r[4] if r.size() > 4 else ""
	if terrain.is_empty() or roster.is_empty():
		push_error("level not found / paths missing")
		quit(2)
		return
	if _args.has("cards"):
		_cards_path = String(_args["cards"])
	_heal_thr = int(_args.get("heal-thr", "0"))
	_atk_floor = int(_args.get("atk-floor", "0"))
	_seeds_given = _args.has("seeds")
	_perms_given = _args.has("perms")
	_seeds = maxi(1, int(_args.get("seeds", "1")))
	_perms = maxi(1, int(_args.get("perms", "1")))
	_deck_default = _args.get("deck", "") == "default" and level >= 2
	var arms: PackedStringArray = String(_args.get("arms", "ignore,use")).split(",")
	var variants: PackedStringArray = String(_args.get("variants", "0,1,2,3,4,5,6,7")).split(",")
	var max_rounds: int = int(_args.get("max-rounds", "12"))

	var out: Array = []
	OS.execute("git", ["rev-parse", "HEAD"], out)
	var v := Engine.get_version_info()
	print("HEADER tool=protocol2-computer-measure-v6 build_commit=%s engine=%s level=%s terrain=%s roster=%s affinity=%s max_rounds=%d cards=%s heal_thr=%d atk_floor=%d seeds=%d perms=%d deck_default=%s" % [
		String(out[0]).strip_edges() if out.size() > 0 else "unknown", v.get("string", "?"),
		_args.get("level", "2"), terrain, roster, affinity, max_rounds, _cards_path, _heal_thr, _atk_floor, _seeds, _perms, _deck_default])
	for si in range(_seeds):
		for pm in range(_perms):
			for vi in variants:
				for arm in arms:
					_run(arm, int(vi), terrain, roster, affinity, max_rounds, si, pm)
	for arm in arms:
		var seen := {}
		for sg in _sigs.get(arm, []):
			seen[sg] = true
		print("SIGSUM arm=%s distinct=%d of %d" % [arm, seen.size(), _sigs.get(arm, []).size()])
	print("GUARDSUM guard_events=%d guard_nonzero=%d" % [_g_events, _g_nonzero])
	if _g_nonzero == 0:
		print("FATAL guard never applied")
		print("DONE")
		quit(3)
		return
	print("DONE")
	quit()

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

func _run(arm: String, vi: int, terrain_path: String, roster_path: String, affinity_path: String, max_rounds: int, si: int = 0, pm: int = 0) -> void:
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

	# Affinity pool seeded from the level's links (same seeding as autoplay_v2 / BattleScreen).
	var pool := AffinityDataPool.new()
	if not affinity_path.is_empty():
		var links_v: Variant = AffinityLink.links_from_text(FileAccess.get_file_as_string(affinity_path))
		if links_v != null:
			for link: AffinityLink in links_v:
				var ca: Variant = AffinityRosterCharacterMapper.character_for_roster_id(link.unit_a)
				var cb: Variant = AffinityRosterCharacterMapper.character_for_roster_id(link.unit_b)
				if ca == null or cb == null:
					continue
				var pair: AffinityTypes.Pair = AffinityTypes.pair_of(ca, cb)
				var amp: float = float(AffinityLink.AMP_EXPECTED) if link.polarity == AffinityLink.Polarity.POSITIVE else -float(AffinityLink.AMP_EXPECTED)
				var rej: AffinityDataPool.WriteRejection = pool.append_record(pair, amp, AffinityTypes.Source.STORY_EVENT)
				if rej != AffinityDataPool.WriteRejection.NONE:
					push_error("seed rejected %d" % rej)
	var prov := AffinityPhiProvider.new(state, pool)
	_keep.append(prov)
	_keep.append(pool)
	# Engine-side Phi damage: ON for both arms (spec 3.1).
	var phi_cb: Callable = func(attacker_id: int, target_id: int) -> int:
		return prov.phi(attacker_id, target_id)

	# Defender-side guard: BOTH arms (silently 0 if not attached).
	state.attach_defense_phi_provider(Callable(prov, "phi_of"))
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
		rng.seed = 1000 + vi + 100 * si  # same seed for both arms; si == 0 is exactly v5's seed
		if _deck_default:
			# REAL classes (same as heal-ab-check heal_runner.gd): default_deck.txt + CampaignCardResolver, catalog vs02.
			var cdeck: CampaignDeck = CampaignDeck.from_text(FileAccess.get_file_as_string("res://assets/data/campfire/default_deck.txt"))
			var resolved: Variant = null
			if cdeck != null:
				resolved = CampaignCardResolver.new().cards_for_battle(2, cdeck)
			if resolved == null:
				push_error("default deck resolve failed")
				quit(6)
				return
			cards_v = resolved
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

	var decide: Callable = func(s: BattleState, id: int, cm: bool, can: bool) -> Dictionary:
		# Called before every unit action => state here = state after the previous attack resolved.
		scan.call()
		var u: Unit = s.unit_by_id(id)
		if u.faction == Unit.Faction.PLAYER:
			if heal_round[0] != order.round_number():
				heal_round[0] = order.round_number()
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
			# v6 (attack on only): also keep DIRECT/COMBO cards; discard the first card that is none of HEAL/DIRECT/COMBO.
			for c2: Card in d.hand():
				if c2.category != Card.Category.HEAL and c2.category != Card.Category.DIRECT_DAMAGE and c2.category != Card.Category.COMBO_DAMAGE:
					return c2
		for c: Card in d.hand():
			if c.category != Card.Category.HEAL:
				return c
		return d.hand()[0]
	var loop := BattleLoop.new(state, order, decide, deck, discard_policy if deck != null else Callable(), phi_cb)
	var res: Dictionary = loop.run(max_rounds)
	scan.call()
	# Round ended in player phase (victory) => the final round's phi was not sampled yet.
	# (Aborted runs already sampled their last real round in the enemy phase; round_number is then max+1.)
	if not res["aborted"]:
		sample_phi.call()

	print("HEALSUM arm=%s v=%d plays=%d rounds_heal_in_hand=%d rounds_heal_in_hand_and_unit_le_thr=%d" % [arm, vi, heal_plays[0], diag[0], diag[1]])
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
	print("RESULT arm=%s v=%d outcome=%s rounds=%d neardeath=%d phi_avg=%.3f raw_outcome=%s aborted=%s reason=%s phi_samples=%d final_hp=%s first_round=%d guard_events=%d guard_nonzero=%d" % [
		arm, vi, outcome, rounds, nd, phi_avg, oc, res["aborted"], res["abort_reason"], phi_samples[0], hp_str, first_round[0], g_events[0], g_nonzero[0]] + (" seed=%d perm=%d" % [si, pm] if (_seeds_given or _perms_given) else ""))
	if _atk_floor > 0:
		print("ATKSUM arm=%s v=%d seed=%d perm=%d plays=%d kills=%d dmg=%d" % [arm, vi, si, pm, atk_plays[0], atk_kills[0], atk_dmg[0]])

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
