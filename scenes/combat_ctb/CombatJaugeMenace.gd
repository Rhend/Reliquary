# ============================================================
# CombatJaugeMenace — jauge MENACE en haut-centre de l'écran de combat
# (livraison « Nouveau UI plus beau » de Christophe, 01/12/2026 ; GIF
# « Tour_Allier »/« Tour_Ennemis »).
#
# SENS (Rhend, 08/12/2026) : courbe de progression MÉTA, indexée sur la
# progression du joueur dans le jeu — le niveau d'alerte d'Architect face à
# la présence du héros. Plus elle est haute, plus les ennemis sont forts.
# ⚠ VISUELLE SEULEMENT à cette date : rien ne la calcule ni ne la lit, la
# valeur affichée est un placeholder posé par CombatCtbUi
# (`MENACE_PROVISOIRE_*`). Le jour où la mécanique existe, la source unique
# appelle `definir(niveau, progression)` — ce widget n'a rien à changer.
#
# Composition (haut → bas) : ailes de circuit rouge (Cyber_Menace, miroir à
# droite), emblème (lances + casque Artefact), décagone en 4 calques
# (Aura → Back → Grid allumé par segment → Face) et le NIVEAU au centre.
# Cotes relevées sur le GIF ramené à 1280×720.
# ============================================================
class_name CombatJaugeMenace
extends Control

const SHADER_SEGMENTS := preload("res://scenes/combat_ctb/jauge_menace_segments.gdshader")
const SEGMENTS := 10
const DIAMETRE_PX := 62.0
const CENTRE_Y_PX := 92.0           # centre du décagone sous le bord haut
const LANCES_LARGEUR_PX := 124.0
const LANCES_Y_PX := 6.0
const CASQUE_TAILLE_PX := 46.0
const CASQUE_Y_PX := 8.0
const AILE_LARGEUR_PX := 160.0
const AILE_ECART_PX := 58.0         # du centre au bord intérieur d'une aile
const EMBLEME_TEINTE := Color(0.62, 0.62, 0.62)   # emblème assourdi, comme sur le GIF
const NIVEAU_TAILLE := 30

var _grid_mat: ShaderMaterial
var _lbl_niveau: Label

func _init() -> void:
	# Point d'ancrage nul en haut-centre du parent : tout se place en relatif.
	set_anchors_preset(Control.PRESET_CENTER_TOP)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_construire()

func _construire() -> void:
	var taille_aile := Vector2(AILE_LARGEUR_PX, AILE_LARGEUR_PX
			* CombatUiSkin.CYBER_MENACE.get_height() / CombatUiSkin.CYBER_MENACE.get_width())
	for gauche: bool in [true, false]:
		var aile := _calque(CombatUiSkin.CYBER_MENACE, taille_aile)
		aile.flip_h = not gauche
		aile.position = Vector2(-AILE_ECART_PX - taille_aile.x if gauche else AILE_ECART_PX, 0.0)
		aile.modulate = EMBLEME_TEINTE
		add_child(aile)

	var lances_tex := CombatUiSkin.lances_recadrees()
	var lances := _calque(lances_tex, Vector2(LANCES_LARGEUR_PX,
			LANCES_LARGEUR_PX * lances_tex.get_height() / lances_tex.get_width()))
	lances.position = Vector2(-LANCES_LARGEUR_PX * 0.5, LANCES_Y_PX)
	lances.modulate = EMBLEME_TEINTE
	add_child(lances)
	var casque := _calque(CombatUiSkin.ICONE_ARTEFACT, Vector2.ONE * CASQUE_TAILLE_PX)
	casque.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	casque.position = Vector2(-CASQUE_TAILLE_PX * 0.5, CASQUE_Y_PX)
	casque.modulate = EMBLEME_TEINTE
	add_child(casque)

	var coin := Vector2(-DIAMETRE_PX * 0.5, CENTRE_Y_PX - DIAMETRE_PX * 0.5)
	for tex: Texture2D in [CombatUiSkin.MENACE_AURA, CombatUiSkin.MENACE_BACK,
			CombatUiSkin.MENACE_GRID, CombatUiSkin.MENACE_FACE]:
		var c := _calque(tex, Vector2.ONE * DIAMETRE_PX)
		c.position = coin
		if tex == CombatUiSkin.MENACE_GRID:
			_grid_mat = ShaderMaterial.new()
			_grid_mat.shader = SHADER_SEGMENTS
			_grid_mat.set_shader_parameter("segments", SEGMENTS)
			c.material = _grid_mat
		add_child(c)

	_lbl_niveau = ExpeStyle.label_mono("", NIVEAU_TAILLE, UIColors.COMBAT_ACCENT_ENNEMI)
	_lbl_niveau.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_lbl_niveau.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_lbl_niveau.size = Vector2.ONE * DIAMETRE_PX
	_lbl_niveau.position = coin
	add_child(_lbl_niveau)

	# Zone de survol = le décagone seul (infobulle du sens de la jauge).
	var survol := Control.new()
	survol.size = Vector2.ONE * DIAMETRE_PX
	survol.position = coin
	survol.mouse_filter = Control.MOUSE_FILTER_STOP
	survol.tooltip_text = Translations.T("ctb.menace_tt")
	add_child(survol)

func _calque(tex: Texture2D, taille: Vector2) -> TextureRect:
	var r := TextureRect.new()
	r.texture = tex
	r.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	r.stretch_mode = TextureRect.STRETCH_SCALE
	r.size = taille
	r.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return r

# `niveau` = chiffre au centre ; `progression` (0..1) = part du palier en
# cours, allumée segment par segment dans le sens horaire depuis le haut.
func definir(niveau: int, progression: float) -> void:
	_lbl_niveau.text = str(niveau)
	_grid_mat.set_shader_parameter("segments_allumes",
			roundf(clampf(progression, 0.0, 1.0) * SEGMENTS))
