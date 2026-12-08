# ============================================================
# CombatPanneauStats — panneau d'informations en bas d'écran de combat.
#
# REFONTE 08/12/2026 sur les GIF de Christophe (« Tour_Allier »,
# « Tour_Ennemis », livraison « Nouveau UI plus beau ») — supersède la
# refonte 11/2026 (blocs en miroir, pastilles). Quatre colonnes, lues de
# gauche à droite dans les DEUX camps (plus de miroir), séparées par le filet
# vertical pointillé de Christophe (Mod_Separator) :
#   1. IDENTITÉ — « Nom / Niv. N / » (nom souligné), puis « PV : x / y » ;
#   2. / Stats / — DMG, CRIT, PROT, SPEED sur deux colonnes ; une stat
#      modifiée par un bonus de run se colore et prend la flèche ▲/▼ ;
#   3. / MOD actif / (héros : MODs possédés, l'actif marqué ➤ et souligné)
#      ou / Capacités / (ennemi : ses compétences) ;
#   4. / Statut / — garde et statuts actifs (×stacks, durée restante).
# Ammo / PREC du GIF : aucune mécanique derrière — absents tant qu'elle
# n'existe pas. La barre de PV vit SOUS LES PIEDS (CarteCombattantCtb), pas
# ici (le GIF n'affiche que « PV : x / y »).
#
# Générique par CAMP (`creer(camp_joueur)`) et par COMBATTANT
# (`definir_combattant`). Quel combattant montrer, et QUAND, est décidé par
# CombatCtbUi (phase du tour), pas par le widget.
# ============================================================
class_name CombatPanneauStats
extends PanelContainer

# Cotes du GIF ramenées à 1280×720 : moitié d'écran, ~100 px de haut.
const HAUTEUR := 100.0
const MARGE_H_PX := 16
const MARGE_V_PX := 8
const LARGEUR_IDENTITE := 150.0
const LARGEUR_COLONNE_MOD := 150.0
const TAILLE_TITRE := 12
const TAILLE_VALEUR := 14
const TAILLE_NOM := 19
const TAILLE_FLECHE := Vector2(10, 9)   # ▲/▼ (Arrow_3/4, 129×118)
const TAILLE_ICONE_MOD := Vector2(14, 14)

var camp_joueur := true
var _cb: CtbCombattant = null
var _palier := 0   # palier de rareté affiché (camp ennemi seulement)

var _lbl_nom: Label
var _lbl_rang: Label
var _lbl_pv: Label
var _valeurs: Dictionary = {}   # nom de stat → Label de valeur
var _fleches: Dictionary = {}   # nom de stat → TextureRect ▲/▼
var _col3: VBoxContainer         # MODs (héros) ou capacités (ennemi)
var _col4: VBoxContainer         # statuts

static func creer(camp_joueur_: bool) -> CombatPanneauStats:
	var p := CombatPanneauStats.new()
	p.camp_joueur = camp_joueur_
	p._construire()
	return p

func _accent() -> Color:
	return CombatUiSkin.couleur_lien() if camp_joueur else UIColors.COMBAT_ACCENT_ENNEMI

func _texte() -> Color:
	return UIColors.CYBER_TEXTE if camp_joueur else UIColors.COMBAT_ACCENT_ENNEMI.lightened(0.45)

func _construire() -> void:
	custom_minimum_size = Vector2(0.0, HAUTEUR)
	add_theme_stylebox_override("panel", CombatUiSkin.style_panneau_stats(camp_joueur))
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	clip_contents = true   # filet de sécurité : jamais de texte hors du cadre

	var marge := MarginContainer.new()
	marge.mouse_filter = Control.MOUSE_FILTER_IGNORE
	marge.add_theme_constant_override("margin_left", MARGE_H_PX)
	marge.add_theme_constant_override("margin_right", MARGE_H_PX)
	marge.add_theme_constant_override("margin_top", MARGE_V_PX)
	marge.add_theme_constant_override("margin_bottom", MARGE_V_PX)
	add_child(marge)
	var corps := HBoxContainer.new()
	corps.add_theme_constant_override("separation", 12)
	corps.mouse_filter = Control.MOUSE_FILTER_IGNORE
	marge.add_child(corps)

	corps.add_child(_colonne_identite())
	corps.add_child(CombatPanneauStats.filet_vertical())
	corps.add_child(_colonne_stats())
	corps.add_child(CombatPanneauStats.filet_vertical())
	_col3 = _colonne(Translations.T("ctb.mod.actif_titre") if camp_joueur
			else Translations.T("ctb.stats.capacites_titre"), LARGEUR_COLONNE_MOD)
	corps.add_child(_col3)
	corps.add_child(CombatPanneauStats.filet_vertical())
	_col4 = _colonne(Translations.T("ctb.stats.status_titre"), 0.0)
	_col4.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	corps.add_child(_col4)

# Filet vertical pointillé (Mod_Separator) entre deux colonnes — partagé avec
# la liste d'actions (CombatPanneauListe), même chrome.
static func filet_vertical() -> Control:
	var f := TextureRect.new()
	f.texture = CombatUiSkin.MOD_SEPARATEUR
	f.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	f.stretch_mode = TextureRect.STRETCH_SCALE
	f.custom_minimum_size = Vector2(2, 0)
	f.modulate = Color(1, 1, 1, 0.55)
	f.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return f

func _titre(texte: String) -> Label:
	var t := ExpeStyle.label_mono(texte, TAILLE_TITRE, Color(_accent(), 0.9))
	t.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	return t

func _colonne(titre: String, largeur: float) -> VBoxContainer:
	var col := VBoxContainer.new()
	col.custom_minimum_size = Vector2(largeur, 0.0)
	col.add_theme_constant_override("separation", 3)
	col.mouse_filter = Control.MOUSE_FILTER_IGNORE
	col.add_child(_titre(titre))
	return col

# ── Colonne 1 : « Nom / Niv. N / » souligné, puis les PV ──
func _colonne_identite() -> Control:
	var col := VBoxContainer.new()
	col.custom_minimum_size = Vector2(LARGEUR_IDENTITE, 0.0)
	col.add_theme_constant_override("separation", 6)
	col.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var ligne := HBoxContainer.new()
	ligne.add_theme_constant_override("separation", 6)
	ligne.mouse_filter = Control.MOUSE_FILTER_IGNORE
	col.add_child(ligne)
	var bloc_nom := VBoxContainer.new()
	bloc_nom.add_theme_constant_override("separation", 1)
	bloc_nom.mouse_filter = Control.MOUSE_FILTER_IGNORE
	ligne.add_child(bloc_nom)
	_lbl_nom = ExpeStyle.label_mono("", TAILLE_NOM, _accent().lightened(0.15))
	bloc_nom.add_child(_lbl_nom)
	var souligne := ColorRect.new()
	souligne.color = Color(_accent(), 0.7)
	souligne.custom_minimum_size = Vector2(0, 2)
	souligne.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bloc_nom.add_child(souligne)
	_lbl_rang = ExpeStyle.label_mono("", TAILLE_TITRE, Color(_accent(), 0.85))
	_lbl_rang.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	ligne.add_child(_lbl_rang)
	_lbl_pv = ExpeStyle.label_mono("", TAILLE_VALEUR, _texte())
	col.add_child(_lbl_pv)
	return col

# ── Colonne 2 : / Stats / sur deux colonnes ──
func _colonne_stats() -> Control:
	var col := _colonne(Translations.T("ctb.stats.titre"), 0.0)
	var grille := GridContainer.new()
	grille.columns = 2
	grille.add_theme_constant_override("h_separation", 18)
	grille.add_theme_constant_override("v_separation", 2)
	grille.mouse_filter = Control.MOUSE_FILTER_IGNORE
	col.add_child(grille)
	for paire: Array in [["atk", "ctb.stats.dmg"], ["crit_chance", "ctb.stats.crit"],
			["def", "ctb.stats.prot"], ["vit", "ctb.stats.speed"]]:
		var ligne := HBoxContainer.new()
		ligne.add_theme_constant_override("separation", 4)
		ligne.mouse_filter = Control.MOUSE_FILTER_IGNORE
		ligne.add_child(ExpeStyle.label_mono(Translations.T(paire[1]) + " :",
				TAILLE_VALEUR, _texte()))
		var val := ExpeStyle.label_mono("", TAILLE_VALEUR, _texte())
		ligne.add_child(val)
		_valeurs[paire[0]] = val
		# Flèche ▲/▼ de Christophe quand un bonus de run modifie la stat.
		var fleche := TextureRect.new()
		fleche.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		fleche.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		fleche.custom_minimum_size = TAILLE_FLECHE
		fleche.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		fleche.mouse_filter = Control.MOUSE_FILTER_IGNORE
		fleche.visible = false
		ligne.add_child(fleche)
		_fleches[paire[0]] = fleche
		grille.add_child(ligne)
	return col

# Lie le panneau à un combattant. `palier` = rareté à afficher pour un ennemi
# (même palier que son sprite/portrait — l'appelant le fournit, le widget ne
# le déduit pas). `null` vide le panneau (aucun combattant à montrer).
func definir_combattant(cb: CtbCombattant, palier: int = 0) -> void:
	_cb = cb
	_palier = palier
	rafraichir()

func combattant() -> CtbCombattant:
	return _cb

# `_animer` : conservé pour l'API (la barre de PV animée vit désormais sous
# les pieds, CarteCombattantCtb).
func rafraichir(_animer: bool = true) -> void:
	if _cb == null:
		return
	_lbl_nom.text = CarteCombattantCtb.nom_ui(_cb.data)
	# Rang — niveau du HÉROS (ProgressionHeros) ; un ennemi a un PALIER de
	# rareté, affiché « Niv. palier+1 » à la couleur du palier.
	if _cb.est_joueur():
		_lbl_rang.text = "/ %s %d /" % [Translations.T("ctb.stats.niv"), ProgressionHeros.niveau()]
	else:
		_lbl_rang.text = "/ %s %d /" % [Translations.T("ctb.stats.niv"), _palier + 1]
		_lbl_rang.add_theme_color_override("font_color", UIColors.tier_color(_palier).lightened(0.3))
	var pv_max := maxf(_cb.stat_finale("pv_max"), 1.0)
	var frac := clampf(_cb.pv / pv_max, 0.0, 1.0)
	_lbl_pv.text = "%s : %d / %d" % [Translations.T("ctb.stats.pv"),
			int(roundf(_cb.pv)), int(roundf(pv_max))]
	_lbl_pv.add_theme_color_override("font_color",
			_texte() if frac > 0.3 else UIColors.hero_hp(frac).lightened(0.25))

	_poser_stat("atk", str(int(roundf(_cb.stat_finale("atk")))))
	_poser_stat("crit_chance", "%d %%" % int(roundf(_cb.stat_finale("crit_chance") * 100.0)))
	_poser_stat("def", "%d %%" % int(roundf(Balance.def_reduction(_cb.stat_finale("def")) * 100.0)))
	_poser_stat("vit", str(int(roundf(_cb.stat_finale("vit")))))

	_remplir_col3()
	_remplir_statuts()

func _vider(col: VBoxContainer) -> void:
	for i in range(col.get_child_count() - 1, 0, -1):   # garde le titre (enfant 0)
		var n := col.get_child(i)
		col.remove_child(n)
		n.queue_free()

func _ligne_vide(col: VBoxContainer) -> void:
	var l := ExpeStyle.label_mono("—", TAILLE_VALEUR, Color(_texte(), 0.5))
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	col.add_child(l)

# Héros : MODs possédés, l'actif marqué ➤ et souligné, icône à droite (GIF).
# Ennemi : ses compétences (l'IA n'en joue aucune aujourd'hui — vitrine).
func _remplir_col3() -> void:
	_vider(_col3)
	if camp_joueur:
		var actif := CombatPanneauMod.mod_actif()
		for mod: ModData in CombatPanneauMod.CONFIG.ordre:
			if not CombatPanneauMod.CONFIG.possede(mod.id):
				continue
			var est_actif := mod == actif
			var ligne := HBoxContainer.new()
			ligne.add_theme_constant_override("separation", 5)
			ligne.mouse_filter = Control.MOUSE_FILTER_IGNORE
			var bloc := VBoxContainer.new()
			bloc.add_theme_constant_override("separation", 0)
			bloc.mouse_filter = Control.MOUSE_FILTER_IGNORE
			var nom := ExpeStyle.label_mono(("➤ " if est_actif else "   ")
					+ Translations.resource_name(mod, mod.id), TAILLE_VALEUR,
					_accent().lightened(0.25) if est_actif else Color(_texte(), 0.6))
			bloc.add_child(nom)
			if est_actif:
				var s := ColorRect.new()
				s.color = Color(_accent(), 0.7)
				s.custom_minimum_size = Vector2(0, 1)
				s.mouse_filter = Control.MOUSE_FILTER_IGNORE
				bloc.add_child(s)
			ligne.add_child(bloc)
			var ic := TextureRect.new()
			ic.texture = mod.icone_allie
			ic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
			ic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
			ic.custom_minimum_size = TAILLE_ICONE_MOD
			ic.size_flags_vertical = Control.SIZE_SHRINK_CENTER
			ic.modulate.a = 1.0 if est_actif else 0.5
			ic.mouse_filter = Control.MOUSE_FILTER_IGNORE
			ligne.add_child(ic)
			_col3.add_child(ligne)
	else:
		for comp: CompetenceCtbData in _cb.data.competences:
			_col3.add_child(ExpeStyle.label_mono(Translations.resource_name(comp, comp.id),
					TAILLE_VALEUR, _texte()))
	if _col3.get_child_count() == 1:
		_ligne_vide(_col3)

# Statuts regroupés : ×stacks, durée restante = max des stacks ; la garde
# (Défendre) en tête.
func _remplir_statuts() -> void:
	_vider(_col4)
	if _cb.en_defense:
		_col4.add_child(ExpeStyle.label_mono(Translations.T("ctb.garde_statut"),
				TAILLE_VALEUR, UIColors.SHIELD.lightened(0.3)))
	var par_statut: Dictionary = {}   # id → {"statut", "n", "restant"}
	for s: Dictionary in _cb.statuts:
		var sd := s["statut"] as StatutCtbData
		if not par_statut.has(sd.id):
			par_statut[sd.id] = {"statut": sd, "n": 0, "restant": 0}
		par_statut[sd.id]["n"] += 1
		par_statut[sd.id]["restant"] = maxi(int(par_statut[sd.id]["restant"]), int(s["restant"]))
	for id: String in par_statut:
		var grp: Dictionary = par_statut[id]
		var sd := grp["statut"] as StatutCtbData
		_col4.add_child(ExpeStyle.label_mono("%s ×%d (%d)" % [
				Translations.resource_name(sd, sd.id), int(grp["n"]), int(grp["restant"])],
				TAILLE_VALEUR, UIColors.POISON.lightened(0.35)))
	if _col4.get_child_count() == 1:
		_ligne_vide(_col4)

# Valeur d'une stat, colorée + flèche quand un bonus % de run la modifie.
func _poser_stat(nom: String, texte: String) -> void:
	var lbl: Label = _valeurs[nom]
	lbl.text = texte
	var bonus := _cb.somme_bonus_pct(nom)
	var couleur := _texte()
	if bonus > 0.0:
		couleur = UIColors.CYBER_OK
	elif bonus < 0.0:
		couleur = UIColors.CYBER_DANGER
	lbl.add_theme_color_override("font_color", couleur)
	var fleche: TextureRect = _fleches[nom]
	fleche.visible = bonus != 0.0
	fleche.texture = CombatUiSkin.FLECHE_HAUSSE if bonus > 0.0 else CombatUiSkin.FLECHE_BAISSE
	fleche.flip_v = bonus < 0.0   # Arrow_4 est livrée pointe en haut : ▼ = miroir
