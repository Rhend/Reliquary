# ============================================================
# CtbMoteur — Moteur de combat TOUR PAR TOUR à file d'initiative continue
# (CTB). Rework Combat, chantier 1 : squelette testable en scène isolée.
#
# L'horloge est un COMPTEUR LOGIQUE pur : aucun temps réel, aucun timer.
# Chaque combattant porte `horloge = K / VIT` (K = Balance.CTB_K) ; celui
# dont l'horloge est la plus basse s'active, agit (1 action), puis réarme :
# `horloge += K / VIT_courante` — les buffs/debuffs VIT agissent dès le
# réarmement suivant. VIT double → deux activations pour une.
# Égalité d'horloge : camp JOUEUR d'abord (Avatar, puis pets dans l'ordre de
# liste), puis ennemis dans l'ordre de liste.
#
# Déroulé d'une activation (l'ordre est contractuel — testé) :
#   1. sélection du combattant (horloge minimale)          → activer_suivant()
#   2. ticks des statuts DÉBUT (Saignement)                  ↳ mort ici =
#      activation consommée : pas d'action, pas de ticks FIN, pas de réarmement
#   3. UNE action (Attaquer / Défendre / Objet / Compétence) → jouer(action)
#      — ATTAQUER, DEFENDRE et OBJET (chantier 7 : consommables de run,
#      cf. _resoudre_objet — l'inventaire appartient à l'appelant) sont
#      fonctionnels ; l'input joueur peut attendre indéfiniment entre
#      activer_suivant() et jouer()
#   4. ticks des statuts FIN (Poison, Brûlure)
#   5. réarmement de l'horloge (VIT courante)
#
# Fins de combat : PV Avatar à 0 → défaite (immédiate, même si des pets
# vivent) ; tous ennemis à 0 → victoire (+ hook post-victoire vide). Les deux
# émettent le signal local ET l'EventBus (ctb_victoire / ctb_defaite).
# La fin de combat interrompt tout (plus aucun tick ni réarmement — arbitrage
# 06/07 : aucun design ne s'appuiera sur des ticks post-victoire).
#
# Règles d'intégration expédition (chantier 3) : statuts PURGÉS en fin de
# combat (_purger_statuts — aucune persistance entre les nœuds) ; PV
# PERSISTANTS entre les nœuds (ExpeRun réinjecte les PV sortants via cb.pv).
# Attaque surprise : malus_horloge_initiale_joueur (×1.5 provisoire, .tres)
# multiplie la PREMIÈRE horloge du camp joueur ; réarmement suivant normal.
#
# Usage (pull-based, prêt pour une UI asynchrone) :
#   var m := CtbMoteur.new()
#   m.ajouter(avatar_data, Enums.CampCtb.JOUEUR)
#   m.ajouter(ennemi_data, Enums.CampCtb.ADVERSE)
#   m.demarrer()
#   while not m.termine:
#       var c := m.activer_suivant()      # null = activation consommée (DoT) ou fin
#       if c != null:
#           m.jouer(m.action_auto(c))     # ou une action choisie par le joueur
#
# Chantier 5 (UI jouable) :
#   • DEFENDRE — dégâts d'ATTAQUE subis × (1 − config.defendre_reduction_degats)
#     de la mise en garde jusqu'à la PROCHAINE activation du défenseur (garde
#     baissée à l'OUVERTURE de son activation, avant les ticks DÉBUT). Les ticks
#     de DoT ne sont PAS réduits (dégâts figés à la pose — règle actée). Ordre
#     d'application contractuel (testé) : ATK → mitigation DEF → critique →
#     Défendre → plancher MIN_DAMAGE → arrondi. L'IA (action_auto) ne défend
#     jamais (hors scope chantier 5).
#   • `evenement` — signal STRUCTURÉ pour l'UI (le journal texte reste la
#     référence de dev) : {"type": "activation"|"attaque"|"defense"|
#     "defense_fin"|"statut_pose"|"tick_statut", ...} — cf. points d'émission.
#     « attaque » porte `animation` (Enums.AnimationAttaque) : le GESTE, pour
#     l'UI seule — le moteur ne s'en sert jamais pour résoudre quoi que ce soit.
#   • prevoir_ordre(n) — prédiction PURE (sans mutation) de l'ordre des n
#     prochaines activations, horloges simulées à VIT courante. Exact tant que
#     rien ne meurt et qu'aucune VIT ne change d'ici là (la file affichée se
#     recalcule après chaque action).
#
# Journal lisible dans `journal` (qui joue, valeur d'horloge, dégâts, ticks).
# ============================================================
class_name CtbMoteur
extends RefCounted

signal victoire(recap: Dictionary)
signal defaite(recap: Dictionary)
# Événement structuré à destination d'une UI (dégâts chiffrés, crits, ticks,
# garde) — émis PENDANT la résolution, avant les signaux de fin de combat.
signal evenement(e: Dictionary)

# Garde-fou anti-boucle infinie pour le déroulé automatique (non-balance).
const MAX_ACTIVATIONS := 500

const CONFIG_DEFAUT: ConfigCtbData = preload("res://data/combat_ctb/config_ctb.tres")

var k_ctb: float = Balance.CTB_K     # constante d'horloge (exposée pour calibrage)
# Réglages globaux du moteur (Défendre…) — remplaçable AVANT demarrer() (tests).
var config: ConfigCtbData = CONFIG_DEFAUT
# Embuscade (attaque surprise) : multiplie la PREMIÈRE horloge de chaque
# combattant du camp JOUEUR (1.0 = pas de malus). À poser AVANT demarrer().
var malus_horloge_initiale_joueur := 1.0
# ─── Règles de Lieu (chantier 15) — hooks GÉNÉRIQUES data-driven, posés par
# l'appelant (ExpeRun) AVANT demarrer(). Le moteur ne connaît aucun biome :
# les mécaniques fortes (endurcissement, poison…) ne sont que des réglages.
# Multiplicateur des dégâts d'ATTAQUE infligés, par camp ATTAQUANT — appliqué
# entre le critique et Défendre (ordre contractuel) : {Enums.CampCtb: float}.
var modif_degats_camp: Dictionary = {}
# Statut posé sur la CIBLE à chaque attaque réussie d'un camp (cible vivante,
# jet via le rng du moteur — AUCUN tirage si le camp n'a pas de règle, les
# suites seedées existantes restent exactes) :
# {Enums.CampCtb: {"statut": StatutCtbData, "chance": float}}.
var statut_on_hit_camp: Dictionary = {}
var combattants: Array[CtbCombattant] = []
var rng := RandomNumberGenerator.new()   # seedable → tests déterministes
var journal: PackedStringArray = []
var termine := false
var victoire_joueur := false
var nb_activations := 0
# TOUR (manche) — règle Rhend 08/12/2026 : le tour passe à +1 quand TOUS les
# combattants encore en vie, alliés et ennemis, ont joué au moins une fois
# depuis le début du tour. Un combattant rapide peut s'activer deux fois dans
# le même tour (la CTB ne change pas) ; un mort ne bloque jamais le passage.
# Purement descriptif : aucune règle de résolution ne le lit à ce jour.
var tour := 1
var _ont_joue_ce_tour: Dictionary = {}   # CtbCombattant → true

var _actif: CtbCombattant = null     # combattant en cours d'activation (entre suivant/jouer)
var _demarre := false

# ─── Mise en place ────────────────────────────────────────────

# Ajoute un combattant à un camp. L'ordre d'appel fixe l'ordre de liste du
# camp (départage d'égalité) : côté JOUEUR, ajouter l'Avatar EN PREMIER.
func ajouter(d: CombattantCtbData, camp: Enums.CampCtb) -> CtbCombattant:
	assert(not _demarre, "ajouter() avant demarrer()")
	var o := 0
	for c in combattants:
		if c.camp == camp:
			o += 1
	var cb := CtbCombattant.new(d, camp, o)
	combattants.append(cb)
	return cb

# Arme les horloges initiales (K / VIT finale — les bonus posés avant le
# démarrage comptent) et journalise la composition des camps.
func demarrer() -> void:
	assert(not _demarre, "demarrer() une seule fois")
	assert(avatar() != null, "camp joueur vide (Avatar requis)")
	assert(combattants.any(func(c: CtbCombattant) -> bool: return not c.est_joueur()),
			"camp adverse vide")
	_demarre = true
	if malus_horloge_initiale_joueur != 1.0:
		_log("⚡ EMBUSCADE ! Première horloge du camp joueur ×%.1f" %
				malus_horloge_initiale_joueur)
	for c in combattants:
		c.horloge = k_ctb / _vit_sure(c)
		if c.est_joueur():
			c.horloge *= malus_horloge_initiale_joueur
		_log("%s rejoint le combat (%s) — PV %d, horloge initiale %.1f" % [
				c.nom_journal(), "joueur" if c.est_joueur() else "adverse",
				int(roundf(c.pv)), c.horloge])

# ─── Boucle d'activation (pull-based) ─────────────────────────

# Sélectionne le combattant à l'horloge minimale et ouvre son activation
# (ticks DÉBUT compris). Retourne le combattant s'il peut agir ; null si le
# combat est terminé OU si l'activation a été consommée par une mort au tick
# DÉBUT (dans ce cas, vérifier `termine` puis rappeler activer_suivant()).
func activer_suivant() -> CtbCombattant:
	assert(_demarre, "demarrer() d'abord")
	assert(_actif == null, "l'activation précédente n'a pas été jouée (jouer())")
	if termine:
		return null
	var c := _plus_basse_horloge()
	nb_activations += 1
	_ont_joue_ce_tour[c] = true
	_log("► %s s'active (horloge %.1f)" % [c.nom_journal(), c.horloge])
	evenement.emit({"type": "activation", "combattant": c})
	# La garde (DEFENDRE) expire à l'OUVERTURE de l'activation du défenseur —
	# avant les ticks DÉBUT (les DoT ne sont de toute façon jamais réduits).
	if c.en_defense:
		c.en_defense = false
		_log("    🛡 %s baisse sa garde" % c.nom_journal())
		evenement.emit({"type": "defense_fin", "combattant": c})
	# Cooldowns de compétences (chantier 16) : décrément à l'OUVERTURE de
	# l'activation du porteur — une compétence à cooldown N revient à sa
	# N-ième activation suivante.
	for cid: String in c.cooldowns:
		c.cooldowns[cid] = maxi(int(c.cooldowns[cid]) - 1, 0)
	_tick_statuts(c, Enums.TimingStatut.DEBUT_ACTIVATION)
	if termine:
		return null
	if not c.est_vivant():
		# Mort au tick DÉBUT : activation consommée, ni action ni ticks FIN.
		_verifier_fin_tour()
		return null
	_actif = c
	return c

# Résout l'action de l'activation en cours, puis les ticks FIN et le
# réarmement d'horloge. action : { "type": Enums.ActionCtb, "cible":
# CtbCombattant (ATTAQUER ; null → première cible vivante du camp opposé) }.
func jouer(action: Dictionary) -> void:
	assert(_actif != null, "aucune activation en cours (activer_suivant())")
	var c := _actif
	_actif = null
	match int(action.get("type", Enums.ActionCtb.ATTAQUER)):
		Enums.ActionCtb.ATTAQUER:
			_resoudre_attaque(c, action.get("cible"))
		Enums.ActionCtb.DEFENDRE:
			c.en_defense = true
			_log("    🛡 %s se met en garde (dégâts d'attaque subis −%.0f %%)" % [
					c.nom_journal(), config.defendre_reduction_degats * 100.0])
			evenement.emit({"type": "defense", "combattant": c})
		Enums.ActionCtb.OBJET:
			_resoudre_objet(c, action)
		Enums.ActionCtb.COMPETENCE:
			_resoudre_competence(c, action)
		_:
			_log("    %s tente une action inconnue" % c.nom_journal())
	if termine:
		return
	_tick_statuts(c, Enums.TimingStatut.FIN_ACTIVATION)
	if termine:
		return
	if c.est_vivant():
		c.horloge += k_ctb / _vit_sure(c)
		_log("    ⟳ %s réarme son horloge → %.1f" % [c.nom_journal(), c.horloge])
	_verifier_fin_tour()

# Clôt le tour si chaque combattant VIVANT a joué depuis son ouverture (voir
# `tour`). Appelé à la FIN d'une activation (le dernier à jouer l'est encore
# au tour N pendant son action) — y compris quand elle est consommée par une
# mort au tick DÉBUT. Une mort en cours d'action qui retire le dernier
# « pas encore joué » clôt aussi le tour, au même point de contrôle.
func _verifier_fin_tour() -> void:
	if termine:
		return
	for c in combattants:
		if c.est_vivant() and not _ont_joue_ce_tour.has(c):
			return
	_ont_joue_ce_tour.clear()
	tour += 1
	_log("═ Tour %d" % tour)
	evenement.emit({"type": "tour", "tour": tour})

# Action par défaut (IA minimale / sandbox) : attaquer. Le camp JOUEUR en auto
# vise la première cible vivante (focus) ; l'IA ADVERSE tire sa cible au
# hasard parmi les joueurs vivants — sinon elle ne frapperait jamais que
# l'Avatar. Aucun tirage tant qu'il n'y a qu'une cible possible : les suites
# seedées à un seul héros restent exactes.
func action_auto(c: CtbCombattant) -> Dictionary:
	return {"type": Enums.ActionCtb.ATTAQUER, "cible": _cible_auto(c)}

func _cible_auto(att: CtbCombattant) -> CtbCombattant:
	if att.est_joueur():
		return _premiere_cible(att)
	var vivants: Array[CtbCombattant] = []
	for c in combattants:
		if c.camp != att.camp and c.est_vivant():
			vivants.append(c)
	if vivants.size() <= 1:
		return vivants[0] if vivants.size() == 1 else null
	return vivants[rng.randi_range(0, vivants.size() - 1)]

# Prédit l'ordre des `n` PROCHAINES activations sans muter l'état : horloges
# simulées (réarmement à la VIT courante), même départage d'égalité que la
# vraie file. Si une activation est OUVERTE (entre activer_suivant() et
# jouer()), elle est considérée comme consommée : la prédiction commence à ce
# qui vient APRÈS l'action en cours. Exact tant que personne ne meurt et
# qu'aucune VIT ne change d'ici là — l'UI recalcule après chaque action
# (les valeurs numériques d'horloge ne sont pas exposées : l'ordre suffit).
func prevoir_ordre(n: int) -> Array[CtbCombattant]:
	var out: Array[CtbCombattant] = []
	if termine:
		return out
	var qui: Array[CtbCombattant] = []
	var horloges: Array[float] = []
	for c in combattants:
		if c.est_vivant():
			qui.append(c)
			horloges.append(c.horloge + (k_ctb / _vit_sure(c) if c == _actif else 0.0))
	if qui.is_empty():
		return out
	for _i in n:
		var best := 0
		for j in range(1, qui.size()):
			if horloges[j] < horloges[best] - 1.0e-9 \
					or (absf(horloges[j] - horloges[best]) <= 1.0e-9
						and _prio(qui[j]) < _prio(qui[best])):
				best = j
		out.append(qui[best])
		horloges[best] += k_ctb / _vit_sure(qui[best])
	return out

# Déroule le combat en automatique (toutes les activations en action_auto).
# Garde-fou MAX_ACTIVATIONS contre les combats sans issue.
func derouler_auto() -> void:
	while not termine and nb_activations < MAX_ACTIVATIONS:
		var c := activer_suivant()
		if c != null:
			jouer(action_auto(c))
	if not termine:
		_log("⚠ garde-fou : %d activations sans issue, arrêt" % MAX_ACTIVATIONS)

# ─── Statuts DoT (hook générique data-driven) ────────────────

# Pose un stack de `statut` sur `cible`, dégâts par tick figés à la pose
# (% de l'ATK finale du POSEUR). Au-delà de stacks_max stacks du même statut,
# le stack le plus ancien est remplacé. Les stacks parallèles cumulent
# additivement à chaque tick.
func appliquer_statut(cible: CtbCombattant, statut: StatutCtbData, poseur: CtbCombattant) -> void:
	var memes: Array = cible.statuts.filter(
			func(s: Dictionary) -> bool: return (s["statut"] as StatutCtbData).id == statut.id)
	# Garde-fou data : stacks_max ≤ 0 dans un .tres (faute de saisie) planterait
	# `memes[0]` à la première pose — un statut posable a toujours ≥ 1 stack.
	var cap := maxi(statut.stacks_max, 1)
	if memes.size() >= cap:
		cible.statuts.erase(memes[0])   # le plus ancien (ordre de pose)
	cible.statuts.append({
		"statut": statut,
		"degats_par_tick": poseur.stat_finale("atk") * statut.degats_pct_atk,
		"restant": statut.duree_activations,
	})
	var count := mini(memes.size() + 1, cap)
	_log("    ✚ %s posé sur %s par %s (%d stack%s)" % [
			statut.nom_journal(), cible.nom_journal(), poseur.nom_journal(),
			count, "s" if count >= 2 else ""])
	evenement.emit({"type": "statut_pose", "cible": cible, "statut": statut,
			"poseur": poseur})

# Ticks de tous les statuts de `c` au timing donné : les stacks d'un même
# statut cumulent ADDITIVEMENT (une seule application arrondie par statut),
# puis chaque stack tické perd 1 activation de durée (retiré à 0).
func _tick_statuts(c: CtbCombattant, timing: Enums.TimingStatut) -> void:
	if c.statuts.is_empty() or not c.est_vivant():
		return
	# Regroupement par id de statut (cumul additif des stacks parallèles).
	var par_statut: Dictionary = {}   # id → {"nom": String, "total": float, "stacks": Array}
	for s: Dictionary in c.statuts:
		var sd := s["statut"] as StatutCtbData
		if sd.timing != timing:
			continue
		if not par_statut.has(sd.id):
			par_statut[sd.id] = {"nom": sd.nom_journal(), "total": 0.0, "stacks": []}
		par_statut[sd.id]["total"] += float(s["degats_par_tick"])
		par_statut[sd.id]["stacks"].append(s)
	for id: String in par_statut:
		if not c.est_vivant():
			break
		var grp: Dictionary = par_statut[id]
		var degats := int(maxf(roundf(grp["total"]), Balance.MIN_DAMAGE))
		c.pv = maxf(c.pv - float(degats), 0.0)
		_log("    ▸ %s subit %s ×%d : %d dégâts (PV %d)" % [
				c.nom_journal(), grp["nom"], grp["stacks"].size(), degats, int(roundf(c.pv))])
		evenement.emit({"type": "tick_statut", "cible": c, "statut_id": id,
				"nom": grp["nom"], "degats": degats, "mort": not c.est_vivant()})
		for s: Dictionary in grp["stacks"]:
			s["restant"] = int(s["restant"]) - 1
			if int(s["restant"]) <= 0:
				c.statuts.erase(s)
		if not c.est_vivant():
			_log("    ☠ %s succombe à %s" % [c.nom_journal(), grp["nom"]])
	_verifier_fin()

# ─── Résolution d'une attaque ────────────────────────────────

# dégâts = ATK finale × (1 − 0.5 × DEF / (DEF + 40)) via Balance.mitigated_damage
# (formule héritée, provisoire), × CritMult sur jet critique par coup,
# × (1 − réduction Défendre) si la cible est en garde, arrondi entier,
# plancher MIN_DAMAGE (appliqué APRÈS Défendre : un coup inflige toujours ≥ 1).
# Stats finales = StatStacker (additif).
# `mult` (chantier 16) : multiplicateur de compétence (Frappe lourde) —
# appliqué à la base mitigée, AVANT le crit (une frappe lourde critique
# multiplie les deux : c'est le contrat).
# `animation` : GESTE relayé tel quel à l'UI — aucune incidence sur le calcul.
func _resoudre_attaque(att: CtbCombattant, cible: CtbCombattant, mult: float = 1.0,
		animation: Enums.AnimationAttaque = Enums.AnimationAttaque.MELEE,
		crit_garanti: bool = false) -> void:
	var cb := cible
	if cb == null or not cb.est_vivant():
		cb = _premiere_cible(att)
	if cb == null:
		_log("    %s n'a plus de cible" % att.nom_journal())
		return
	# Clamp [0;1] au moment du JET uniquement (arbitrage 06/07) : la donnée
	# reste non clampée (un excès de crit_chance est visible dans les stats).
	# `crit_garanti` (compétence « Attaque critique ») : le jet reste TIRÉ en
	# premier — la suite du rng est la même qu'une attaque normale.
	var is_crit := rng.randf() < clampf(att.stat_finale("crit_chance"), 0.0, 1.0) \
			or crit_garanti
	var brut := Balance.mitigated_damage(att.stat_finale("atk"), cb.stat_finale("def")) * mult
	if is_crit:
		brut *= att.stat_finale("crit_multiplier")
	# Règle de Lieu (chantier 15) : multiplicateur par camp attaquant
	# (endurcissement Montagne = ×0.8 sur le camp joueur). Contractuel :
	# APRÈS le crit, AVANT Défendre.
	brut *= float(modif_degats_camp.get(att.camp, 1.0))
	if cb.en_defense:
		brut *= 1.0 - config.defendre_reduction_degats
	var degats := int(roundf(maxf(brut, Balance.MIN_DAMAGE)))
	cb.pv = maxf(cb.pv - float(degats), 0.0)
	_log("    ⚔ %s frappe %s : %d dégâts%s%s (PV %s : %d)" % [
			att.nom_journal(), cb.nom_journal(), degats,
			" CRITIQUE" if is_crit else "",
			" (garde)" if cb.en_defense else "",
			cb.nom_journal(), int(roundf(cb.pv))])
	if not cb.est_vivant():
		_log("    ☠ %s est vaincu" % cb.nom_journal())
	evenement.emit({"type": "attaque", "attaquant": att, "cible": cb,
			"degats": degats, "crit": is_crit, "garde": cb.en_defense,
			"mort": not cb.est_vivant(), "animation": animation})
	# Règle de Lieu (chantier 15) : statut on-hit du camp attaquant (poison
	# Marécage sur le héros). Jet SEULEMENT si une règle existe (le rng des
	# suites seedées sans règle n'est jamais consommé) ; cible vivante.
	var regle_statut: Dictionary = statut_on_hit_camp.get(att.camp, {})
	if not regle_statut.is_empty() and cb.est_vivant() \
			and rng.randf() < float(regle_statut.get("chance", 0.0)):
		appliquer_statut(cb, regle_statut["statut"] as StatutCtbData, att)
	_verifier_fin()

# ─── Résolution d'un objet (consommable de run — chantier 7) ─

# action : { "type": OBJET, "objet": ConsommableData, "cible": CtbCombattant
# (DEGATS_CIBLE ; null → première cible vivante) }. Consomme l'activation
# (ticks FIN + réarmement par jouer(), comme toute action). L'INVENTAIRE
# appartient à l'appelant (ExpeRun.consommer — le moteur reste agnostique).
func _resoudre_objet(c: CtbCombattant, action: Dictionary) -> void:
	var objet := action.get("objet") as ConsommableData
	if objet == null:
		_log("    %s fouille ses poches — aucun objet (activation perdue)" % c.nom_journal())
		return
	match objet.effet:
		Enums.EffetConsommable.DEGATS_CIBLE:
			var cb := action.get("cible") as CtbCombattant
			if cb == null or not cb.est_vivant():
				cb = _premiere_cible(c)
			if cb == null:
				_log("    %s n'a plus de cible pour %s" % [c.nom_journal(), objet.nom_journal()])
				return
			# valeur × (1 + Σ bonus % ATK du porteur) — les % de RUN (affixes)
			# comptent ; IGNORE la DEF (provisoire, à calibrer).
			var brut := objet.valeur * (1.0 + c.somme_bonus_pct("atk"))
			var degats := int(roundf(maxf(brut, Balance.MIN_DAMAGE)))
			cb.pv = maxf(cb.pv - float(degats), 0.0)
			_log("    💥 %s utilise %s sur %s : %d dégâts (DEF ignorée — PV %d)" % [
					c.nom_journal(), objet.nom_journal(), cb.nom_journal(),
					degats, int(roundf(cb.pv))])
			if not cb.est_vivant():
				_log("    ☠ %s est vaincu" % cb.nom_journal())
			evenement.emit({"type": "objet", "objet": objet, "utilisateur": c,
					"cible": cb, "degats": degats, "mort": not cb.est_vivant()})
			_verifier_fin()
		Enums.EffetConsommable.SOIN_PCT_PV_MAX:
			var pv_max := c.stat_finale("pv_max")
			var rendu := objet.valeur * pv_max
			var avant := c.pv
			c.pv = minf(c.pv + rendu, pv_max)
			_log("    ➕ %s utilise %s : +%d PV (PV %d / %d)" % [
					c.nom_journal(), objet.nom_journal(), int(roundf(c.pv - avant)),
					int(roundf(c.pv)), int(roundf(pv_max))])
			evenement.emit({"type": "objet", "objet": objet, "utilisateur": c,
					"cible": c, "soin": c.pv - avant})

# ─── Résolution d'une compétence (chantier 16) ───────────────

# action : {"type": COMPETENCE, "competence": CompetenceCtbData, "cible":
# CtbCombattant (ATTAQUE_MULT ; null → première cible vivante)}. La
# compétence doit appartenir au combattant et être PRÊTE (cooldown ≤ 0) —
# sinon l'activation est perdue (journalisé : l'UI ne propose que le légal,
# ce chemin ne protège que contre un appel programmatique fautif).
func _resoudre_competence(c: CtbCombattant, action: Dictionary) -> void:
	var comp := action.get("competence") as CompetenceCtbData
	if comp == null or not c.data.competences.has(comp):
		_log("    %s tente une compétence qu'il ne possède pas (activation perdue)"
				% c.nom_journal())
		return
	if not c.competence_prete(comp):
		_log("    %s : %s en recharge (%d activation(s)) — activation perdue" % [
				c.nom_journal(), comp.nom_journal(), c.cooldown_restant(comp)])
		return
	c.cooldowns[comp.id] = comp.cooldown
	_log("    ✦ %s lance %s" % [c.nom_journal(), comp.nom_journal()])
	evenement.emit({"type": "competence", "utilisateur": c, "competence": comp})
	match comp.effet:
		Enums.EffetCompetence.ATTAQUE_MULT:
			# Pipeline d'attaque COMPLET (mitigation, crit, règles de Lieu,
			# Défendre, plancher) × valeur — événement « attaque » standard,
			# qui relaie le GESTE déclaré par la compétence (mêlée ou tir).
			_resoudre_attaque(c, action.get("cible") as CtbCombattant, comp.valeur,
					comp.animation as Enums.AnimationAttaque, comp.crit_garanti)
		Enums.EffetCompetence.SOIN_PCT_PV_MAX:
			var pv_max := c.stat_finale("pv_max")
			var avant := c.pv
			c.pv = minf(c.pv + comp.valeur * pv_max, pv_max)
			_log("    ➕ %s : +%d PV (PV %d / %d)" % [comp.nom_journal(),
					int(roundf(c.pv - avant)), int(roundf(c.pv)), int(roundf(pv_max))])
			evenement.emit({"type": "soin", "utilisateur": c, "cible": c,
					"soin": c.pv - avant, "competence": comp})

# ─── Fins de combat ──────────────────────────────────────────

func _verifier_fin() -> void:
	if termine:
		return
	var av := avatar()
	if av != null and not av.est_vivant():
		# Défaite : PV Avatar à 0 — la sanction (perte de ressources, compteur
		# R-XXX) est hors scope chantier 1, seul le signal est posé.
		termine = true
		victoire_joueur = false
		_purger_statuts()
		var recap := _recap()
		_log("═ DÉFAITE — l'Avatar tombe (activation %d)" % nb_activations)
		defaite.emit(recap)
		EventBus.ctb_defaite.emit(recap)
		return
	if combattants.all(func(c: CtbCombattant) -> bool: return c.est_joueur() or not c.est_vivant()):
		termine = true
		victoire_joueur = true
		_purger_statuts()
		var recap := _recap()
		_log("═ VICTOIRE — tous les ennemis sont vaincus (activation %d)" % nb_activations)
		_hook_post_victoire()
		victoire.emit(recap)
		EventBus.ctb_victoire.emit(recap)

# Hook post-victoire VIDE : l'ancien « régen après combat gagné » (et tout
# effet futur de fin de combat gagné) se rebranchera ici.
func _hook_post_victoire() -> void:
	pass

# Statuts PURGÉS en fin de combat (règle actée 06/07) : aucun DoT ne persiste
# entre deux nœuds d'expédition — les PV, eux, persistent (gérés par ExpeRun).
func _purger_statuts() -> void:
	var n := 0
	for c in combattants:
		n += c.statuts.size()
		c.statuts.clear()
	if n > 0:
		_log("    ✦ Statuts purgés en fin de combat (%d stack%s)" % [n, "s" if n >= 2 else ""])

# Recap de fin de combat. `ennemis_vaincus` : références des DONNÉES
# (CombattantCtbData) des combattants adverses tués — le loot et l'XP seront
# calculés EN AVAL par le système d'expédition, hors moteur (arbitrage 06/07).
func _recap() -> Dictionary:
	var pv_restants := {}
	var vaincus: Array[CombattantCtbData] = []
	for c in combattants:
		# ⚠ Indexé par data.id : deux ennemis jumeaux (même entité) s'écrasent —
		# seule l'entrée de l'AVATAR est contractuelle (lue par ExpeRun). Ne pas
		# s'appuyer sur les entrées ennemies sans passer à une clé par instance.
		pv_restants[c.data.id] = c.pv
		if not c.est_joueur() and not c.est_vivant():
			vaincus.append(c.data)
	return {
		"victoire": victoire_joueur,
		"nb_activations": nb_activations,
		"pv_restants": pv_restants,
		"ennemis_vaincus": vaincus,
	}

# ─── Internes ────────────────────────────────────────────────

# Avatar = premier combattant du camp joueur (ordre 0).
func avatar() -> CtbCombattant:
	for c in combattants:
		if c.est_joueur() and c.ordre == 0:
			return c
	return null

# Combattant vivant à l'horloge la plus basse. Égalité (tolérance flottante) :
# camp JOUEUR d'abord (Avatar puis pets par ordre de liste), puis ennemis par
# ordre de liste.
func _plus_basse_horloge() -> CtbCombattant:
	var best: CtbCombattant = null
	for c in combattants:
		if not c.est_vivant():
			continue
		if best == null or c.horloge < best.horloge - 1.0e-9:
			best = c
		elif absf(c.horloge - best.horloge) <= 1.0e-9 and _prio(c) < _prio(best):
			best = c
	return best

func _prio(c: CtbCombattant) -> int:
	return c.ordre + (0 if c.est_joueur() else 1000)

func _premiere_cible(att: CtbCombattant) -> CtbCombattant:
	for c in combattants:
		if c.camp != att.camp and c.est_vivant():
			return c
	return null

func _vit_sure(c: CtbCombattant) -> float:
	return maxf(c.stat_finale("vit"), 0.01)

func _log(ligne: String) -> void:
	journal.append(ligne)
