# ============================================================
# CombatMenuPause — bouton pause (haut-gauche) + petite fenêtre de pause de
# l'écran de combat (livraison « Nouveau UI plus beau » de Christophe,
# 01/12/2026 ; demande Rhend 08/12/2026 : « options, sauvegarder, quitter »).
#
# Ouvrir la fenêtre MET L'ARBRE EN PAUSE (`get_tree().paused`) : animations
# Spine, tweens et minuteurs du combat se figent (CombatCtbUi crée ses
# minuteurs avec `process_always = false` pour ça). Ce nœud, lui, tourne en
# PROCESS_MODE_ALWAYS — l'overlay Options aussi, en tant qu'enfant.
#
# SAUVEGARDER : refusé tant que les écritures sont suspendues, c'est-à-dire
# pendant TOUTE expédition (chantier 9 — mourir renvoie au départ de la run,
# sauvegarder en combat contournerait la sanction). Le bouton reste visible
# mais grisé, avec la raison en infobulle. `sauvegarde_permise = false` pour
# les écrans de test (ShowRoom, sandbox) qui ne doivent jamais écrire.
# QUITTER : même règle que « Sauvegarder et quitter » des Paramètres — écrit
# si c'est permis, puis ferme le jeu (en expédition : rien n'est écrit, la
# partie reprendra au départ de la run, comme une fermeture de fenêtre).
# ============================================================
class_name CombatMenuPause
extends Control

signal ouvert_change(ouvert: bool)

const TAILLE_BOUTON_PX := 34.0
const MARGE_ECRAN_PX := 14.0
const GLYPHE_FRAC := 0.5
const LARGEUR_CARTE_PX := 260.0
const VOILE_ALPHA := 0.55

var sauvegarde_permise := true

var _bouton: TextureButton
var _voile: ColorRect = null
var _lbl_info: Label = null

func _init() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	process_mode = Node.PROCESS_MODE_ALWAYS
	_bouton = TextureButton.new()
	_bouton.texture_normal = CombatUiSkin.BOUTON_PAUSE
	_bouton.ignore_texture_size = true
	_bouton.stretch_mode = TextureButton.STRETCH_KEEP_ASPECT_CENTERED
	_bouton.size = Vector2.ONE * TAILLE_BOUTON_PX
	_bouton.position = Vector2.ONE * MARGE_ECRAN_PX
	_bouton.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	_bouton.pressed.connect(ouvrir)
	add_child(_bouton)
	var glyphe := TextureRect.new()
	glyphe.texture = CombatUiSkin.ICONE_PAUSE
	glyphe.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	glyphe.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	glyphe.size = Vector2.ONE * TAILLE_BOUTON_PX * GLYPHE_FRAC
	glyphe.position = Vector2.ONE * TAILLE_BOUTON_PX * (1.0 - GLYPHE_FRAC) * 0.5
	glyphe.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_bouton.add_child(glyphe)
	tree_exiting.connect(_liberer_pause)

func est_ouvert() -> bool:
	return _voile != null

# Bouton visible ou non (masqué pendant les temps forts plein écran, comme le
# reste du chrome) — sans effet sur une fenêtre déjà ouverte.
func montrer_bouton(on: bool) -> void:
	_bouton.visible = on

func ouvrir() -> void:
	if est_ouvert() or not is_inside_tree():
		return
	AudioManager.play_sfx("ui_select", -8.0)
	get_tree().paused = true
	_voile = ColorRect.new()
	_voile.color = Color(0, 0, 0, VOILE_ALPHA)
	_voile.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_voile.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(_voile)
	var centre := CenterContainer.new()
	centre.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	centre.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_voile.add_child(centre)
	var carte := PanelContainer.new()
	carte.custom_minimum_size = Vector2(LARGEUR_CARTE_PX, 0.0)
	var style := CombatUiSkin.style_panneau_mod(false)
	style.content_margin_left = 22.0
	style.content_margin_right = 22.0
	style.content_margin_top = 18.0
	style.content_margin_bottom = 18.0
	carte.add_theme_stylebox_override("panel", style)
	centre.add_child(carte)
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 10)
	carte.add_child(col)
	var titre := ExpeStyle.label_mono(Translations.T("pause.titre"), 22,
			CombatUiSkin.couleur_lien())
	titre.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	col.add_child(titre)

	var b_reprendre := _bouton_menu(Translations.T("pause.reprendre"))
	b_reprendre.pressed.connect(fermer)
	col.add_child(b_reprendre)
	var b_options := _bouton_menu(Translations.T("pause.options"))
	b_options.pressed.connect(_ouvrir_options)
	col.add_child(b_options)
	var b_sauver := _bouton_menu(Translations.T("pause.sauvegarder"))
	var refus := _raison_refus_sauvegarde()
	b_sauver.disabled = refus != ""
	b_sauver.tooltip_text = refus
	b_sauver.pressed.connect(_sauvegarder)
	col.add_child(b_sauver)
	var b_quitter := _bouton_menu(Translations.T("pause.quitter"))
	b_quitter.pressed.connect(_quitter)
	col.add_child(b_quitter)

	_lbl_info = ExpeStyle.label_mono(refus, 10, UIColors.CYBER_TEXTE_MUTED)
	_lbl_info.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_lbl_info.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_lbl_info.visible = refus != ""
	col.add_child(_lbl_info)
	b_reprendre.grab_focus()
	ouvert_change.emit(true)

func fermer() -> void:
	if not est_ouvert():
		return
	_voile.queue_free()
	_voile = null
	_lbl_info = null
	_liberer_pause()
	ouvert_change.emit(false)

func _bouton_menu(texte: String) -> Button:
	var b := CombatUiSkin.bouton(texte, 16, Vector2(0, 42))
	b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	return b

func _raison_refus_sauvegarde() -> String:
	if not sauvegarde_permise:
		return Translations.T("pause.sauvegarde_dev")
	if SaveManager.ecritures_suspendues():
		return Translations.T("pause.sauvegarde_run")
	return ""

func _ouvrir_options() -> void:
	# Le panneau Paramètres du jeu (audio, affichage, langue…) — le même que
	# celui du QG, posé par-dessus la fenêtre de pause.
	_voile.add_child(SettingsOverlay.new())

func _sauvegarder() -> void:
	if _raison_refus_sauvegarde() != "":
		return
	SaveManager.sauvegarder_maintenant()
	_lbl_info.text = Translations.T("pause.sauvegarde_ok")
	_lbl_info.visible = true

func _quitter() -> void:
	# get_tree().quit() n'émet PAS NOTIFICATION_WM_CLOSE_REQUEST : écrire
	# explicitement (SaveManager refuse de lui-même pendant une expédition).
	if sauvegarde_permise:
		SaveManager.save()
	get_tree().quit()

func _liberer_pause() -> void:
	if is_inside_tree() and get_tree().paused:
		get_tree().paused = false
