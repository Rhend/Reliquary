# ============================================================
# CarteCombattantCtb — HUD compact d'UN combattant, posé SOUS SES PIEDS dans
# la scène de combat CTB (chantier UI_Concept2, 07/09/2026 — le mockup fait
# foi : plus de carte en colonne latérale, un mini-HUD ancré au personnage).
#
# Contenu : pills de statut compactes (garde, DoT — mêmes données qu'avant,
# juste rétrécies) au-dessus d'une barre de PV FINE. Pas de nom : le nom vit
# dans `CombatPanneauStats`, pas ici.
#
# Barre de PV : retirée le 14/10/2026, REMISE le 08/12/2026 (retour Rhend, GIF
# « Tour_Allier »/« Tour_Ennemis » de Christophe) sous une autre forme :
#   • sans chiffres — la valeur exacte reste dans `CombatPanneauStats` ;
#   • TRAÎNÉE claire : la part perdue s'efface après un court délai, le coup se
#     lit à la taille de ce qui disparaît ; un soin remonte en glissant ;
#   • visible SEULEMENT quand elle sert (`montrer_barre`, piloté par
#     CombatCtbUi) : toutes pendant que le joueur choisit son action, aucune
#     au tour ennemi, celle de la cible quand un coup ou un soin la touche.
#
# Ni clic ni survol : le ciblage à la souris (anneau or + réticule) est DÉJÀ
# peint dans la scène par `CombatCtbUi._dessiner_sol`, et le halo « c'est ton
# tour » DÉJÀ porté par `CombatOmbrePortee` — les dupliquer ici serait un
# doublon, pas un habillage.
#
# `definir_position(pied)` : positionné par l'appelant (CombatCtbUi.
# _placer_orbes, même point que l'ombre) — ce widget ne connaît pas la scène.
# `rafraichir()` relit tout depuis le CtbCombattant (source de vérité).
# `centre_fx()` : point d'ancrage des dégâts flottants (coordonnées écran).
# ============================================================
class_name CarteCombattantCtb
extends VBoxContainer

const LARGEUR_BARRE_PX := 92.0
const HAUTEUR_BARRE_PX := 9.0
const TRAINEE_DELAI_S := 0.30    # la part perdue reste lisible avant de fondre
const TRAINEE_DUREE_S := 0.45
const SOIN_DUREE_S := 0.35
const FONDU_BARRE_S := 0.15

var cb: CtbCombattant

var _pills: HFlowContainer
var _cadre_barre: Control
var _barre_pv: TextureProgressBar
var _trainee: TextureProgressBar
var _frac_affichee := -1.0   # < 0 : jamais posée (pas d'animation au premier affichage)
var _tween_pv: Tween = null
var _tween_fondu: Tween = null
var _icone_mod: TextureRect = null
const TAILLE_ICONE_MOD := 16.0

# Nom d'affichage localisé d'un combattant CTB — TOUJOURS via Translations
# (les champs nom_affichage_* de la ressource, l'id en secours).
static func nom_ui(d: CombattantCtbData) -> String:
	return Translations.resource_name(d, d.id)

func _init(combattant: CtbCombattant) -> void:
	cb = combattant
	alignment = BoxContainer.ALIGNMENT_CENTER
	add_theme_constant_override("separation", 2)
	mouse_filter = Control.MOUSE_FILTER_IGNORE

	_pills = HFlowContainer.new()
	_pills.alignment = FlowContainer.ALIGNMENT_CENTER
	_pills.add_theme_constant_override("h_separation", 2)
	_pills.add_theme_constant_override("v_separation", 2)
	_pills.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_pills)

	# Barre : deux TextureProgressBar superposées — la TRAÎNÉE (fond + blanc)
	# dessous, la barre réelle (remplissage + liseré de camp de Christophe)
	# par-dessus, sans fond pour laisser voir la traînée.
	_cadre_barre = Control.new()
	_cadre_barre.custom_minimum_size = Vector2(LARGEUR_BARRE_PX, HAUTEUR_BARRE_PX)
	_cadre_barre.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	_cadre_barre.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_cadre_barre.modulate.a = 0.0   # cachée tant que CombatCtbUi ne la montre pas
	add_child(_cadre_barre)
	_trainee = CombatUiSkin.barre_pv(cb.est_joueur())
	_trainee.texture_progress = CombatUiSkin.texture_blanche()
	_trainee.tint_progress = Color(1.0, 1.0, 1.0, 0.85)
	_trainee.texture_over = null
	_barre_pv = CombatUiSkin.barre_pv(cb.est_joueur())
	_barre_pv.texture_under = null
	for b: TextureProgressBar in [_trainee, _barre_pv]:
		b.custom_minimum_size = Vector2.ZERO
		b.mouse_filter = Control.MOUSE_FILTER_IGNORE
		b.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		_cadre_barre.add_child(b)
	# Icône du MOD actif à GAUCHE de la barre (GIF : l'épée d'Annihilator sous
	# le héros) — camp joueur seulement, aucun ennemi n'a de MOD à ce jour.
	if cb.est_joueur():
		_icone_mod = TextureRect.new()
		_icone_mod.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		_icone_mod.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		_icone_mod.size = Vector2.ONE * TAILLE_ICONE_MOD
		_icone_mod.position = Vector2(-TAILLE_ICONE_MOD - 4.0,
				(HAUTEUR_BARRE_PX - TAILLE_ICONE_MOD) * 0.5)
		_icone_mod.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_cadre_barre.add_child(_icone_mod)
	rafraichir()

# Montre/cache la barre de PV (fondu court) — décision de CombatCtbUi, qui sait
# quelle phase du combat se joue. Un mort ne la remontre jamais.
func montrer_barre(on: bool) -> void:
	on = on and cb.est_vivant()
	var cible := 1.0 if on else 0.0
	if _tween_fondu != null and _tween_fondu.is_valid():
		_tween_fondu.kill()
	if not is_inside_tree() or is_equal_approx(_cadre_barre.modulate.a, cible):
		_cadre_barre.modulate.a = cible
		return
	_tween_fondu = create_tween()
	_tween_fondu.tween_property(_cadre_barre, "modulate:a", cible, FONDU_BARRE_S)

# Centre le widget au-dessus du point « pied » (même point que l'ombre
# portée) — appelé par CombatCtbUi._placer_orbes() à chaque disposition.
# Chevauche légèrement l'ellipse au sol (retour Rhend : « un peu plus basse »).
# `decalage_bas_px` (retour Rhend 17/09/2026 : « décaler en bas de 5% ») :
# poussée verticale SUPPLÉMENTAIRE fournie par l'appelant (fraction de la
# hauteur de la scène côté CombatCtbUi — ce widget ne connaît pas la scène).
func definir_position(pied: Vector2, decalage_bas_px: float = 0.0) -> void:
	reset_size()
	position = pied - Vector2(size.x * 0.5, size.y - 4.0) + Vector2(0.0, decalage_bas_px)

# Point d'ancrage des textes flottants (au-dessus du widget, coordonnées de
# l'ANCÊTRE FX : l'appelant convertit depuis le global).
func centre_fx() -> Vector2:
	return global_position + Vector2(size.x * 0.5, 0.0)

# Relit l'état du combattant : barre de PV (perte → traînée, soin → glissement),
# pills de statuts regroupées par type (stacks ×N, durée max restante en
# activations), pill de garde si en défense, grisé si mort.
func rafraichir() -> void:
	modulate = Color(1, 1, 1, 1.0) if cb.est_vivant() else Color(0.45, 0.45, 0.45, 0.75)
	_poser_pv(clampf(cb.pv / maxf(cb.stat_finale("pv_max"), 0.001), 0.0, 1.0))
	if _icone_mod != null:
		var mod := CombatPanneauMod.mod_actif()
		_icone_mod.texture = mod.icone_allie if mod != null else null

	UIHelpers.clear_children_now(_pills)
	if cb.en_defense:
		_pills.add_child(_pill(Translations.T("ctb.garde_pill"), UIColors.SHIELD))
	# Regroupement par statut : ×stacks, durée restante = max des stacks.
	var par_statut: Dictionary = {}   # id → {"statut": StatutCtbData, "n": int, "restant": int}
	for s: Dictionary in cb.statuts:
		var sd := s["statut"] as StatutCtbData
		if not par_statut.has(sd.id):
			par_statut[sd.id] = {"statut": sd, "n": 0, "restant": 0}
		par_statut[sd.id]["n"] += 1
		par_statut[sd.id]["restant"] = maxi(int(par_statut[sd.id]["restant"]), int(s["restant"]))
	for id: String in par_statut:
		var grp: Dictionary = par_statut[id]
		var sd := grp["statut"] as StatutCtbData
		var nom := Translations.resource_name(sd, sd.id)
		_pills.add_child(_pill("☠ %s ×%d (%d)" % [nom, int(grp["n"]), int(grp["restant"])],
				UIColors.POISON))

func _poser_pv(frac: float) -> void:
	if is_equal_approx(frac, _frac_affichee):
		return
	var avant := _frac_affichee
	_frac_affichee = frac
	if _tween_pv != null and _tween_pv.is_valid():
		_tween_pv.kill()
	if avant < 0.0 or not is_inside_tree():
		_barre_pv.value = frac
		_trainee.value = frac
		return
	_tween_pv = create_tween()
	if frac < avant:
		# Perte : la barre tombe d'un coup, la traînée suit après un temps.
		_barre_pv.value = frac
		_tween_pv.tween_interval(TRAINEE_DELAI_S)
		_tween_pv.tween_property(_trainee, "value", frac, TRAINEE_DUREE_S) \
				.set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN)
	else:
		# Soin : la barre remonte en glissant, pas de traînée.
		_trainee.value = frac
		_tween_pv.tween_property(_barre_pv, "value", frac, SOIN_DUREE_S) \
				.set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)

func _pill(texte: String, couleur: Color) -> Control:
	var p := PanelContainer.new()
	p.mouse_filter = Control.MOUSE_FILTER_IGNORE
	p.add_theme_stylebox_override("panel", CombatUiSkin.style_pill(couleur))
	var l := ExpeStyle.label_mono(texte, 8, couleur.lightened(0.45))
	var m := UIHelpers.margin_of(2)
	m.mouse_filter = Control.MOUSE_FILTER_IGNORE
	m.add_child(l)
	p.add_child(m)
	return p
