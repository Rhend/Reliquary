# ============================================================
# CombatPanneauListe — sous-menu d'action en bas-gauche (GIF « Tour_Allier »
# de Christophe : clic sur Attack → « < / ATTACK / », la liste des coups à
# gauche, le détail du coup survolé à droite). Même cadre et même place que
# le panneau de stats du héros, qu'il remplace le temps du choix.
#
# Sert à Attaquer (attaque de base + compétences offensives), Capacité
# (compétences non offensives) et Objet (inventaire de run) : le widget ne
# connaît que des ENTRÉES génériques, CombatCtbUi les construit et décide de
# ce qu'un choix déclenche.
#
# Entrée (Dictionary) :
#   nom      : String   — nom affiché
#   info     : String   — ligne de détail (« DMG : 34   Recharge : 3 »…)
#   desc     : String   — description (lore), peut être vide
#   jauge    : String   — colonne du milieu (« Prêt », « 2 », « ×3 »…)
#   points   : int      — pastilles de recharge (0 = aucune)
#   pleins   : int      — pastilles pleines (recharge accomplie)
#   dispo    : bool     — false = grisé, non choisissable
#   donnee   : Variant  — rendu tel quel dans les signaux
# ============================================================
class_name CombatPanneauListe
extends PanelContainer

signal retour
signal survol(entree: Dictionary)   # {} = plus rien de survolé
signal choisi(entree: Dictionary)

const LARGEUR_ENTETE := 118.0    # colonne « < / TITRE / »
const LARGEUR_LIGNES := 250.0     # colonne des entrées (nom | jauge | pastilles)
const HAUTEUR_LIGNE := 22.0
const TAILLE_TEXTE := 13
const TAILLE_TITRE := 13
const RAYON_POINT := 4.0

var _entrees: Array = []
var _lignes: Array[Control] = []
var _selection := -1
var _detail_nom: Label
var _detail_points: Control
var _detail_info: Label
var _detail_desc: Label
var _detail_entree: Dictionary = {}

static func creer(titre: String, entrees: Array) -> CombatPanneauListe:
	var p := CombatPanneauListe.new()
	p._entrees = entrees
	p._construire(titre)
	return p

func _accent() -> Color:
	return CombatUiSkin.couleur_lien()

func _construire(titre: String) -> void:
	custom_minimum_size = Vector2(0.0, CombatPanneauStats.HAUTEUR)
	add_theme_stylebox_override("panel", CombatUiSkin.style_panneau_stats(true))
	mouse_filter = Control.MOUSE_FILTER_STOP
	clip_contents = true
	var marge := MarginContainer.new()
	marge.add_theme_constant_override("margin_left", 12)
	marge.add_theme_constant_override("margin_right", CombatPanneauStats.MARGE_H_PX)
	marge.add_theme_constant_override("margin_top", CombatPanneauStats.MARGE_V_PX)
	marge.add_theme_constant_override("margin_bottom", CombatPanneauStats.MARGE_V_PX)
	marge.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(marge)
	var corps := HBoxContainer.new()
	corps.add_theme_constant_override("separation", 12)
	corps.mouse_filter = Control.MOUSE_FILTER_IGNORE
	marge.add_child(corps)

	# ── Gauche : « < / TITRE / » + lignes ──
	var gauche := HBoxContainer.new()
	gauche.custom_minimum_size = Vector2(LARGEUR_ENTETE + LARGEUR_LIGNES, 0.0)
	gauche.add_theme_constant_override("separation", 10)
	gauche.mouse_filter = Control.MOUSE_FILTER_IGNORE
	corps.add_child(gauche)
	var entete := VBoxContainer.new()
	entete.custom_minimum_size = Vector2(LARGEUR_ENTETE, 0.0)
	entete.mouse_filter = Control.MOUSE_FILTER_IGNORE
	gauche.add_child(entete)
	var b_retour := Button.new()
	b_retour.flat = true
	b_retour.focus_mode = Control.FOCUS_NONE
	b_retour.text = "<  / %s /" % titre.to_upper()
	b_retour.alignment = HORIZONTAL_ALIGNMENT_LEFT
	b_retour.add_theme_font_override("font", ExpeStyle.police_mono())
	b_retour.add_theme_font_size_override("font_size", TAILLE_TITRE)
	b_retour.add_theme_color_override("font_color", _accent())
	b_retour.add_theme_color_override("font_hover_color", Color.WHITE)
	b_retour.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	b_retour.pressed.connect(func() -> void: retour.emit())
	entete.add_child(b_retour)

	var defile := ScrollContainer.new()
	defile.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	defile.custom_minimum_size = Vector2(LARGEUR_LIGNES, 0.0)
	defile.mouse_filter = Control.MOUSE_FILTER_PASS
	gauche.add_child(defile)
	var lignes := VBoxContainer.new()
	lignes.add_theme_constant_override("separation", 3)
	lignes.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	lignes.mouse_filter = Control.MOUSE_FILTER_PASS
	defile.add_child(lignes)
	for i in _entrees.size():
		var l := _ligne(i, _entrees[i])
		_lignes.append(l)
		lignes.add_child(l)
	lignes.mouse_exited.connect(func() -> void:
		_afficher_detail(_entrees[_selection] if _selection >= 0 else {})
		if _selection < 0:
			survol.emit({}))

	corps.add_child(CombatPanneauStats.filet_vertical())

	# ── Droite : détail de l'entrée survolée / choisie ──
	var droite := VBoxContainer.new()
	droite.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	droite.add_theme_constant_override("separation", 2)
	droite.mouse_filter = Control.MOUSE_FILTER_IGNORE
	corps.add_child(droite)
	var tete := HBoxContainer.new()
	tete.add_theme_constant_override("separation", 10)
	tete.mouse_filter = Control.MOUSE_FILTER_IGNORE
	droite.add_child(tete)
	_detail_nom = ExpeStyle.label_mono("", TAILLE_TEXTE, _accent().lightened(0.2))
	tete.add_child(_detail_nom)
	_detail_points = Control.new()
	_detail_points.custom_minimum_size = Vector2(48, 14)
	_detail_points.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_detail_points.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_detail_points.draw.connect(func() -> void:
		_dessiner_points(_detail_points, _detail_entree))
	tete.add_child(_detail_points)
	_detail_info = ExpeStyle.label_mono("", 12, UIColors.CYBER_TEXTE)
	droite.add_child(_detail_info)
	_detail_desc = ExpeStyle.label_mono("", 11, Color(_accent(), 0.85))
	_detail_desc.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_detail_desc.size_flags_vertical = Control.SIZE_EXPAND_FILL
	droite.add_child(_detail_desc)
	_afficher_detail(_entrees[0] if not _entrees.is_empty() else {})

func _ligne(i: int, e: Dictionary) -> Control:
	var dispo := bool(e.get("dispo", true))
	var fond := PanelContainer.new()
	fond.custom_minimum_size = Vector2(0, HAUTEUR_LIGNE)
	fond.mouse_filter = Control.MOUSE_FILTER_STOP
	fond.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND if dispo \
			else Control.CURSOR_ARROW
	fond.add_theme_stylebox_override("panel", StyleBoxEmpty.new())
	fond.gui_input.connect(func(ev: InputEvent) -> void:
		if dispo and ev is InputEventMouseButton and ev.button_index == MOUSE_BUTTON_LEFT \
				and ev.pressed:
			selectionner(i))
	fond.mouse_entered.connect(func() -> void:
		_afficher_detail(e)
		survol.emit(e))
	var rangee := HBoxContainer.new()
	rangee.add_theme_constant_override("separation", 8)
	rangee.mouse_filter = Control.MOUSE_FILTER_IGNORE
	fond.add_child(rangee)
	var couleur := UIColors.CYBER_TEXTE if dispo else UIColors.CYBER_TEXTE_MUTED
	var marque := ExpeStyle.label_mono(" ", TAILLE_TEXTE, _accent())
	marque.custom_minimum_size = Vector2(12, 0)
	rangee.add_child(marque)
	var nom := ExpeStyle.label_mono(str(e.get("nom", "")), TAILLE_TEXTE, couleur)
	nom.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	nom.clip_text = true
	rangee.add_child(nom)
	var jauge := ExpeStyle.label_mono(str(e.get("jauge", "")), 12, Color(couleur, 0.85))
	jauge.custom_minimum_size = Vector2(52, 0)
	rangee.add_child(jauge)
	var points := Control.new()
	points.custom_minimum_size = Vector2(44, HAUTEUR_LIGNE)
	points.mouse_filter = Control.MOUSE_FILTER_IGNORE
	points.draw.connect(func() -> void: _dessiner_points(points, e))
	rangee.add_child(points)
	fond.set_meta("marque", marque)
	return fond

# Pastilles de recharge (GIF : ●●○) — `points` au total, `pleins` allumées.
func _dessiner_points(c: Control, e: Dictionary) -> void:
	var n := int(e.get("points", 0))
	var pleins := int(e.get("pleins", 0))
	for k in n:
		var centre := Vector2(RAYON_POINT + 1.0 + k * (RAYON_POINT * 2.0 + 4.0), c.size.y * 0.5)
		var col := _accent()
		if k < pleins:
			c.draw_circle(centre, RAYON_POINT, col, true, -1.0, true)
		else:
			c.draw_circle(centre, RAYON_POINT - 0.5, Color(col, 0.30), true, -1.0, true)

func _afficher_detail(e: Dictionary) -> void:
	_detail_entree = e
	_detail_nom.text = str(e.get("nom", ""))
	_detail_info.text = str(e.get("info", ""))
	_detail_desc.text = str(e.get("desc", ""))
	_detail_points.queue_redraw()

# Sélection d'une ligne (clic, ou appelant/test) : la ligne prend la barre de
# surbrillance du GIF et l'entrée est émise.
func selectionner(i: int) -> void:
	if i < 0 or i >= _entrees.size() or not bool(_entrees[i].get("dispo", true)):
		return
	_selection = i
	for k in _lignes.size():
		var l := _lignes[k]
		var style: StyleBox = StyleBoxEmpty.new()
		if k == i:
			var s := StyleBoxFlat.new()
			s.bg_color = Color(_accent(), 0.22)
			style = s
		l.add_theme_stylebox_override("panel", style)
		(l.get_meta("marque") as Label).text = ">" if k == i else " "
	_afficher_detail(_entrees[i])
	choisi.emit(_entrees[i])

func entrees() -> Array:
	return _entrees
