extends Node
# Tests de l'ÉCRAN DE COMBAT CTB jouable (Rework Combat — chantier 5).
# Headless : facteur_delais = 0 (aucune pause, fermeture sans clic), boutons
# pressés par signal (pas de picking souris). Vérifie :
#   • éventail des GIF de Christophe (08/12/2026) : 5 boutons (Attaquer,
#     Défendre, Objet, Capacité, MOD), un trait chacun ; Objet TOUJOURS
#     présent, grisé si l'inventaire est vide/absent ; Capacité grisé sans
#     compétence non offensive ;
#   • panneau de stats ennemi : rien par défaut au tour du joueur, visible
#     TANT QUE la souris survole un ennemi (plus de surlignage collant) ;
#   • file d'initiative affichée : N_FILE puces, ordre = moteur.prevoir_ordre ;
#   • annonce d'embuscade à l'ouverture ;
#   • combat complet joué via l'UI (Défendre, puis Attaquer → sous-menu →
#     attaque de base → clic sur la cible), issue affichée (VICTOIRE),
#     signal fermee(recap) émis ;
#   • statuts DoT visibles sur la carte du combattant (pill) ;
#   • auto-résolution intacte (derouler_auto sans UI — le mode captures /
#     suites existantes ne passe jamais par l'écran).

var _results: Array = []
var _fermee_recap: Array = []   # recaps reçus via le signal fermee

func _ready() -> void:
	await get_tree().process_frame
	print("\n=== TEST UI COMBAT CTB ===\n")
	await _test_ecran_complet()
	await _test_bouton_objet()
	_test_auto_resolution_intacte()
	_print_report()
	var has_failure: bool = _results.any(func(r): return not r["ok"])
	get_tree().quit(1 if has_failure else 0)

func _ok(label: String) -> void:
	_results.append({"ok": true,  "label": label})
	print("  ✓ " + label)

func _fail(label: String, detail: String = "") -> void:
	_results.append({"ok": false, "label": label})
	print("  ✗ " + label + (" — " + detail if detail != "" else ""))

func _assert(cond: bool, label: String, detail: String = "") -> void:
	if cond:
		_ok(label)
	else:
		_fail(label, detail)

func _data(id: String, overrides: Dictionary = {}) -> CombattantCtbData:
	var d := CombattantCtbData.new()
	d.id = id
	d.nom_affichage_fr = id
	d.pv_max = float(overrides.get("pv_max", 100.0))
	d.atk    = float(overrides.get("atk", 10.0))
	d.def    = float(overrides.get("def", 0.0))
	d.vit    = float(overrides.get("vit", 20.0))
	d.crit_chance     = float(overrides.get("crit_chance", 0.0))
	d.crit_multiplier = float(overrides.get("crit_multiplier", 2.0))
	return d

func _frames(n: int) -> void:
	for _i in n:
		await get_tree().process_frame

# Tous les boutons du sous-arbre (récursif).
func _boutons(racine: Node, out: Array) -> void:
	for enfant in racine.get_children():
		if enfant is Button:
			out.append(enfant)
		_boutons(enfant, out)

# ─── Écran complet : ouverture → embuscade → actions → issue ──

func _test_ecran_complet() -> void:
	print("[TEST] Écran de combat — ouverture, boutons, file, embuscade")
	var m := CtbMoteur.new()
	m.rng.seed = 1337
	m.malus_horloge_initiale_joueur = 1.5   # embuscade réelle (annonce + horloges)
	var av := m.ajouter(_data("avatar", {"vit": 60.0, "atk": 300.0, "pv_max": 10000.0}),
			Enums.CampCtb.JOUEUR)
	m.ajouter(_data("gob_1", {"vit": 20.0, "atk": 5.0, "pv_max": 30.0}), Enums.CampCtb.ADVERSE)
	m.ajouter(_data("gob_2", {"vit": 10.0, "atk": 5.0, "pv_max": 30.0}), Enums.CampCtb.ADVERSE)
	m.demarrer()

	var ui := CombatCtbUi.new(m, true)
	ui.facteur_delais = 0.0
	add_child(ui)   # _ready → _intro : le voile porte l'annonce d'embuscade

	# Annonce d'embuscade à l'ouverture (voile de transition, avant le fondu).
	var annonce := false
	for enfant in ui._voile_contenu.get_children():
		if enfant is Label and enfant.text == Translations.T("ctb.embuscade"):
			annonce = true
	_assert(annonce, "annonce d'embuscade à l'ouverture du combat")
	ui.fermee.connect(func(r: Dictionary) -> void: _fermee_recap.append(r))
	# Écran d'issue enrichi (chantier 6) : récompenses fournies par l'appelant.
	ui.recompenses_fournisseur = func() -> Dictionary: return {"xp": 30.0, "euren": 20.0}

	# Laisser l'intro passer et la boucle atteindre l'attente d'input joueur.
	await _attendre_tour_joueur(ui)
	# Éventail du GIF : les 5 boutons (Block = Défendre, Capacity = compétences
	# non offensives), chacun relié au personnage par son trait.
	var visibles: Array = ui._boutons_action().filter(func(b: Button) -> bool: return b.visible)
	_assert(visibles.size() == 5,
			"activation joueur : éventail de 5 boutons (Attaquer, Défendre, Objet, Capacité, MOD)",
			"visibles=%d" % visibles.size())
	_assert(ui._liens_actions.size() == 5, "un trait par bouton visible",
			"liens=%d" % ui._liens_actions.size())

	# Panneau de stats ennemi (bas-droite) : RIEN par défaut au tour du joueur,
	# l'ennemi survolé tant que la souris est dessus (GIF).
	var ennemis: Array = ui._ennemis_vivants()
	_assert(ui._panneau_stats_ennemi != null and not ui._panneau_stats_ennemi.visible
			and ui._ennemi_affiche() == null,
			"tour du joueur sans survol : panneau ennemi masqué")
	if ennemis.size() > 1:
		ui._sur_zone_survol(ennemis[1], true)
		_assert(ui._ennemi_affiche() == ennemis[1] and ui._panneau_stats_ennemi.visible,
				"le survol montre le panneau de l'ennemi survolé")
		ui._sur_zone_survol(ennemis[0], true)
		_assert(ui._ennemi_affiche() == ennemis[0], "un autre survol remplace le premier")
		ui._sur_zone_survol(ennemis[0], false)
		_assert(ui._ennemi_affiche() == null and not ui._panneau_stats_ennemi.visible,
				"fin de survol : le panneau disparaît (plus de surlignage collant)")

	# Le héros doit être VISIBLE. Depuis la livraison « costumes », l'export de
	# Relic n'a plus de skin « default » : un sprite construit sans apparence
	# se monte, s'anime et ne dessine RIEN — un test qui vérifie seulement la
	# présence du nœud ne verrait pas la régression.
	var sprite_heros: SpriteSpinePersonnage = ui._sprites.get(m.avatar())
	if sprite_heros != null:
		_assert(sprite_heros.porte_attachement("R_H_Idle_Torse", "R_H_Idle_Torse"),
				"le sprite du héros porte une apparence (sinon il est invisible)")
		_assert(sprite_heros.a_animation(SpriteSpinePersonnage.ANIM_ATTACK_SHOOT),
				"le héros de combat porte le geste à distance (Attack_Shoot)")

	# Objet TOUJOURS présent (retour Rhend 17/09/2026) mais GRISÉ ici (aucun
	# inventaire_fournisseur câblé sur ce ui, traité comme vide) ; Capacité
	# grisé aussi (cet avatar factice ne porte aucune compétence).
	_assert(ui._btn_objet != null and ui._btn_objet.disabled,
			"bouton Objet présent mais grisé (aucun inventaire câblé)")
	_assert(ui._btn_capacite.disabled, "bouton Capacité grisé (aucune compétence)")
	_assert(ui._entrees_attaque(av).size() == 1,
			"sous-menu Attaquer : l'attaque de base seule (aucune compétence)")

	# File d'initiative compacte : N_FILE puces, ordre = prevoir_ordre. Les
	# combattants factices d'ici ("gob_1"…) n'ont pas d'entrée au registre
	# Spine → repli sur l'initiale du nom (voir CombatCtbUi._portrait_pour),
	# la seule chose qu'un Label expose ici.
	# En tête : le combattant qui joue (activation ouverte), puis la prédiction.
	var predit: Array[CtbCombattant] = [ui._acteur_actif]
	predit.append_array(m.prevoir_ordre(CombatCtbUi.N_FILE - 1))
	var puces := ui._file_box.get_child_count()
	_assert(puces == CombatCtbUi.N_FILE,
			"file d'initiative : %d puces affichées" % CombatCtbUi.N_FILE, "puces=%d" % puces)
	var ordre_ok := true
	for i in ui._file_box.get_child_count():
		var lbl := _premier_label(ui._file_box.get_child(i))
		var attendu := CarteCombattantCtb.nom_ui(predit[i].data).left(1).to_upper()
		if lbl == null or lbl.text != attendu:
			ordre_ok = false
	_assert(ordre_ok, "ordre affiché de la file = acteur + moteur.prevoir_ordre (N=%d)"
			% CombatCtbUi.N_FILE)

	# Tour 1 : DÉFENDRE via son bouton.
	# Bouton Block du GIF : pas de sous-menu, l'action part après le bandeau
	# « / NOM / » (`_annoncer_action`) — d'où l'attente avant de lire le moteur.
	ui._btn_defendre.pressed.emit()
	await _frames(4)
	_assert("\n".join(m.journal).contains("se met en garde"),
			"action Défendre jouée via son bouton (garde posée au journal du moteur)")
	_assert(av.en_defense or m.nb_activations >= 2,
			"garde visible (ou déjà expirée à sa prochaine activation)")
	await _frames(4)
	print("\n[TEST] Écran de combat — combat complet joué à la main")
	# Jouer jusqu'à la victoire : Attaquer ouvre le sous-menu « / ATTAQUER / »,
	# l'attaque de base y est choisie, puis la cible = clic sur l'ennemi dans la
	# scène (simulé par un appel direct au handler des zones de clic).
	var garde_fou := 0
	var ciblage_verifie := false
	var sous_menu_verifie := false
	while not m.termine and garde_fou < 400:
		garde_fou += 1
		if ui._btn_attaquer.visible and not is_instance_valid(ui._liste):
			ui._btn_attaquer.pressed.emit()
			if not sous_menu_verifie:
				sous_menu_verifie = true
				_assert(is_instance_valid(ui._liste) and ui._liste.entrees().size() == 1,
						"Attaquer ouvre le sous-menu (attaque de base)")
				_assert(ui._boutons_action().filter(func(b: Button) -> bool:
						return b.visible).size() == 1,
						"sous-menu ouvert : seul le bouton Attaquer reste à l'écran")
			ui._liste.selectionner(0)
			await _frames(1)
			# Plusieurs ennemis vivants → mode ciblage : cliquer le premier.
			if ui._ciblage_actif:
				if not ciblage_verifie:
					ciblage_verifie = true
					_assert(ui._zones_cible.values().any(func(z: Control) -> bool:
							return z.mouse_filter == Control.MOUSE_FILTER_STOP),
							"zones de clic de la scène ACTIVES en mode ciblage")
				for cb in m.combattants:
					if not cb.est_joueur() and cb.est_vivant():
						# La carte n'émet plus de signal de clic (chantier
						# UI_Concept2 : le ciblage réel passe par les zones de
						# la scène) — même effet, appel direct du handler.
						ui._sur_cible_cliquee(cb)
						break
		await _frames(2)
	_assert(m.termine and m.victoire_joueur,
			"combat complet joué via l'UI jusqu'à la VICTOIRE", "activations=%d" % m.nb_activations)

	# Issue affichée avant le retour à la carte + signal fermee(recap).
	await _frames(6)
	var issue := false
	for enfant in ui._voile_contenu.get_children():
		if enfant is Label and enfant.text == Translations.T("ctb.victoire"):
			issue = true
	_assert(issue, "issue VICTOIRE affichée sur l'écran de fin de bataille")
	var attendu_rec := Translations.T("ctb.recompenses") % [30, 20]
	var rec_visible := false
	for enfant in ui._voile_contenu.get_children():
		if enfant is Label and enfant.text == attendu_rec:
			rec_visible = true
	_assert(rec_visible, "récompenses du combat (XP + Euren) sur l'écran d'issue")
	_assert(_fermee_recap.size() == 1 and bool(_fermee_recap[0]["victoire"]),
			"signal fermee(recap) émis une fois, recap de victoire")
	ui.queue_free()
	await _frames(2)

	# Statuts + garde visibles sur la carte (pills) — widget seul, sans moteur
	# (pas de boucle en attente d'input à abandonner en fin de test).
	print("\n[TEST] Carte de combattant — pills de statut et de garde")
	var poison: StatutCtbData = load("res://data/combat_ctb/statut_poison.tres")
	var cb := CtbCombattant.new(_data("gob", {"pv_max": 100.0}), Enums.CampCtb.ADVERSE, 0)
	cb.statuts.append({"statut": poison, "degats_par_tick": 5.0, "restant": 2})
	cb.statuts.append({"statut": poison, "degats_par_tick": 5.0, "restant": 1})
	cb.en_defense = true
	var carte := CarteCombattantCtb.new(cb)
	add_child(carte)
	await _frames(1)
	carte.rafraichir()
	var texte_pills := _textes_labels(carte)
	_assert(texte_pills.any(func(t: String) -> bool:
			return t.contains("×2") and t.contains(poison.nom_affichage_fr) and t.contains("(2)")),
			"pill de statut : type + stacks (×2) + durée restante max (2 activations)",
			str(texte_pills))
	_assert(texte_pills.any(func(t: String) -> bool:
			return t == Translations.T("ctb.garde_pill")),
			"pill de garde (Défendre) visible sur la carte", str(texte_pills))
	carte.queue_free()
	await _frames(2)

# Attend que la boucle de l'UI ouvre l'attente d'input joueur (boutons
# visibles) — garde-fou en frames pour ne jamais bloquer la CI.
func _attendre_tour_joueur(ui: CombatCtbUi) -> void:
	for _i in 300:
		if ui._btn_attaquer != null and ui._btn_attaquer.visible:
			return
		await get_tree().process_frame

func _premier_label(n: Node) -> Label:
	if n is Label:
		return n
	for enfant in n.get_children():
		var l := _premier_label(enfant)
		if l != null:
			return l
	return null

func _textes_labels(n: Node) -> Array:
	var out: Array = []
	if n is Label:
		out.append((n as Label).text)
	for enfant in n.get_children():
		out.append_array(_textes_labels(enfant))
	return out

# ─── Bouton Objet (chantier 7 ; retour Rhend 17/09/2026 : TOUJOURS présent,
# grisé si l'inventaire est vide — supersède l'ancienne règle « absent si
# vide », l'action a désormais un os d'ancrage réel à viser (la ceinture)) ──

func _test_bouton_objet() -> void:
	print("\n[TEST] Bouton Objet — présent au tour du joueur, grisé si l'inventaire se vide")
	var m := CtbMoteur.new()
	m.rng.seed = 42
	m.ajouter(_data("avatar", {"vit": 40.0, "atk": 5.0, "pv_max": 10000.0}),
			Enums.CampCtb.JOUEUR)
	var gob := m.ajouter(_data("gob", {"vit": 10.0, "atk": 5.0, "pv_max": 10000.0,
			"def": 40.0}), Enums.CampCtb.ADVERSE)
	m.demarrer()
	var bombe := ConsommableData.new()
	bombe.id = "bombe_test"
	bombe.nom_affichage_fr = "Bombe de test"
	bombe.effet = Enums.EffetConsommable.DEGATS_CIBLE
	bombe.valeur = 50.0
	var inv: Array = [bombe]
	var ui := CombatCtbUi.new(m, false)
	ui.facteur_delais = 0.0
	ui.inventaire_fournisseur = func() -> Array: return inv
	ui.sur_objet_utilise = func(o: ConsommableData) -> void: inv.erase(o)
	add_child(ui)
	await _attendre_tour_joueur(ui)
	_assert(ui._btn_objet != null and ui._btn_objet.text == Translations.T("ctb.objet")
			and not ui._btn_objet.disabled,
			"inventaire non vide : le bouton Objet EXISTE et n'est pas grisé")
	# Utiliser la bombe : bouton Objet → sous-menu « / OBJET / » → la bombe
	# (1 ennemi → coup direct, pas de ciblage).
	var pv_avant := gob.pv
	ui._btn_objet.pressed.emit()
	var propose := is_instance_valid(ui._liste) and ui._liste.entrees().size() == 1
	_assert(propose, "Objet ouvre le sous-menu avec l'objet de l'inventaire")
	if propose:
		ui._liste.selectionner(0)
	await _frames(1)
	_assert(absf((pv_avant - gob.pv) - 50.0) < 0.001,
			"Bombe jouée via l'UI : 50 dégâts (DEF 40 ignorée)",
			"delta=%.1f" % (pv_avant - gob.pv))
	_assert(inv.is_empty(), "sur_objet_utilise appelé : inventaire décrémenté")
	# Au tour suivant, l'inventaire est vide → le bouton RESTE, mais grisé.
	await _attendre_tour_joueur(ui)
	_assert(ui._btn_objet != null and ui._btn_objet.disabled,
			"inventaire vide : le bouton Objet reste affiché, GRISÉ")
	var tous: Array = []
	_boutons(ui, tous)
	_assert(tous.filter(func(b: Button) -> bool:
			return b.text == Translations.T("ctb.objet")).size() == 1,
			"un seul nœud bouton Objet dans l'arbre (pas de doublon résiduel)")
	# Terminer le combat proprement (pas de boucle UI abandonnée en attente).
	gob.pv = 1.0
	ui._btn_attaquer.pressed.emit()
	ui._liste.selectionner(0)
	await _frames(8)
	_assert(m.termine and m.victoire_joueur, "combat terminé proprement (victoire)")
	ui.queue_free()
	await _frames(2)

# ─── Auto-résolution : le mode sans UI reste intact ──────────

func _test_auto_resolution_intacte() -> void:
	print("\n[TEST] Auto-résolution — intacte (captures / suites existantes)")
	var m := CtbMoteur.new()
	m.rng.seed = 99
	m.ajouter(_data("avatar", {"vit": 40.0, "atk": 50.0, "pv_max": 1000.0}),
			Enums.CampCtb.JOUEUR)
	m.ajouter(_data("gob", {"vit": 10.0, "atk": 5.0, "pv_max": 60.0}), Enums.CampCtb.ADVERSE)
	m.demarrer()
	m.derouler_auto()
	_assert(m.termine and m.victoire_joueur,
			"derouler_auto() résout le combat sans écran (aucune UI requise)")

# ─── Rapport ────────────────────────────────────────────────

func _print_report() -> void:
	var fails: int = _results.filter(func(r): return not r["ok"]).size()
	print("\n════════════════════════════════")
	print("RÉSULTAT : %d échec(s)" % fails)
	if fails == 0:
		print("  ✓ écran de combat CTB conforme")
	print("════════════════════════════════\n")
