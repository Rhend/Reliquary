# ============================================================
# CombatPanneauMod — panneau de choix du MOD du héros, ouvert par le bouton
# « MOD » de l'éventail d'actions (livraison « Nouveau UI plus beau » de
# Christophe, GIF « Modul »).
#
# STYLE = PANNEAU HÉROS DU QG (retour Rhend 08/12/2026 : « fais la même UI que
# pour le QG, elles étaient bien celles-là ») : cadre néon `JRPGPanel` avec
# barre de titre et ✕, puis le même enchaînement que `HeroPanel` —
#   1. une SILHOUETTE (celle de Christophe, Mod_Body_Base) entourée des 8
#      emplacements de MOD, chacun relié par un fin connecteur à la partie du
#      corps qu'il équipe (centre du calque Mod_Body_<Mod>), comme `HeroDoll` ;
#   2. la carte d'identité du MOD regardé ;
#   3. sections repliables ◆ STATISTIQUES (▲/▼), ◆ CAPACITÉS UNIQUES,
#      ◆ MODS (une carte par MOD, comme les cartes d'équipement).
# Survoler un emplacement ou une carte = aperçu (silhouette allumée, stats,
# capacités) ; cliquer un MOD possédé = il devient actif.
#
# ⚠ UI SEULEMENT (Rhend, 08/12/2026 : « les mécaniques MOD vont être intégrées
# petit à petit ») : choisir un MOD ne change AUCUNE stat et ne consomme pas
# le tour. MOD actif = état de SESSION (`mod_actif_session`), jamais sauvegardé ;
# la possession vient du placeholder `data/mods/config_mods.tres`.
# ============================================================
class_name CombatPanneauMod
extends Control

signal mod_choisi(mod: ModData)
signal ferme

const CONFIG: ModsConfigData = preload("res://data/mods/config_mods.tres")

# Le panneau occupe la MOITIÉ DROITE de l'écran, comme les panneaux du QG.
const LARGEUR_FRAC := 0.46
const MARGE_ECRAN_PX := 10.0
const TITRE_H := 44.0

# MOD actif de la session (id) — vide = `CONFIG.actif_defaut`.
static var mod_actif_session := ""
static var _etat_sections: Dictionary = {}   # sections repliables (survit à la réouverture)

static func mod_actif() -> ModData:
	var id := mod_actif_session if mod_actif_session != "" else CONFIG.actif_defaut
	return CONFIG.par_id(id)

var _cadre: JRPGPanel
var _poupee: Poupee
var _contenu_apercu: VBoxContainer

func _accent() -> Color:
	return CombatUiSkin.couleur_lien()

func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	# Plein écran transparent : un clic HORS du cadre referme le panneau.
	mouse_filter = Control.MOUSE_FILTER_STOP
	gui_input.connect(func(ev: InputEvent) -> void:
		if ev is InputEventMouseButton and (ev as InputEventMouseButton).pressed:
			fermer())
	_construire()
	resized.connect(_placer)
	_placer()
	_apercu(mod_actif())

func fermer() -> void:
	ferme.emit()
	queue_free()

func _placer() -> void:
	var l := size.x * LARGEUR_FRAC
	_cadre.position = Vector2(size.x - l - MARGE_ECRAN_PX, MARGE_ECRAN_PX)
	_cadre.size = Vector2(l, size.y - MARGE_ECRAN_PX * 2.0)

# ── Cadre : mêmes cotes que `Village._build_panel_frame` ──
func _construire() -> void:
	_cadre = JRPGPanel.new()
	_cadre.panel_color = _accent()
	_cadre.mouse_filter = Control.MOUSE_FILTER_STOP   # un clic DANS le cadre ne ferme pas
	add_child(_cadre)
	var titre := UIHelpers.label(Translations.T("ctb.mod.titre"), 16, Color.WHITE)
	titre.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	titre.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	titre.anchor_right = 1.0
	titre.offset_left = 6
	titre.offset_right = -40
	titre.offset_top = 8
	titre.offset_bottom = 38
	_cadre.add_child(titre)
	var fermer_btn := Button.new()
	fermer_btn.text = "✕"
	fermer_btn.flat = true
	fermer_btn.add_theme_color_override("font_color", _accent())
	fermer_btn.anchor_left = 1.0
	fermer_btn.anchor_right = 1.0
	fermer_btn.offset_left = -36
	fermer_btn.offset_right = -6
	fermer_btn.offset_top = 5
	fermer_btn.offset_bottom = 35
	fermer_btn.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	fermer_btn.pressed.connect(fermer)
	_cadre.add_child(fermer_btn)

	var defile := ScrollContainer.new()
	defile.anchor_right = 1.0
	defile.anchor_bottom = 1.0
	defile.offset_top = TITRE_H
	defile.offset_left = 10
	defile.offset_right = -10
	defile.offset_bottom = -10
	defile.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_cadre.add_child(defile)
	var marge := UIHelpers.margin_of(12)
	marge.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	defile.add_child(marge)
	var contenu := VBoxContainer.new()
	contenu.add_theme_constant_override("separation", 10)
	contenu.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	marge.add_child(contenu)

	_poupee = Poupee.new(self)
	contenu.add_child(_poupee)
	_contenu_apercu = VBoxContainer.new()
	_contenu_apercu.add_theme_constant_override("separation", 10)
	_contenu_apercu.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	contenu.add_child(_contenu_apercu)

	# ◆ MODS : une carte par MOD (même place que l'Équipement du panneau Héros).
	var sec := UIHelpers.collapsible_section(Translations.T("ctb.mod.section_mods"),
			_accent(), true, _etat_sections)
	contenu.add_child(sec["wrapper"])
	var corps := sec["body"] as VBoxContainer
	for mod: ModData in CONFIG.ordre:
		corps.add_child(_carte_mod(mod))

# Aperçu d'un MOD : silhouette allumée + carte d'identité + stats + capacités.
func _apercu(mod: ModData) -> void:
	if mod == null or not is_instance_valid(_contenu_apercu):
		return
	_poupee.allumer(mod)
	UIHelpers.clear_children_now(_contenu_apercu)
	_contenu_apercu.add_child(_carte_identite(mod))

	var sec_stats := UIHelpers.collapsible_section(Translations.T("ctb.mod.section_stats"),
			_accent(), true, _etat_sections)
	_contenu_apercu.add_child(sec_stats["wrapper"])
	var ligne := HBoxContainer.new()
	ligne.add_theme_constant_override("separation", 22)
	(sec_stats["body"] as VBoxContainer).add_child(ligne)
	for paire: Array in [[mod.stats_hausse, true], [mod.stats_baisse, false]]:
		for cle: String in paire[0]:
			var grp := HBoxContainer.new()
			grp.add_theme_constant_override("separation", 6)
			grp.add_child(UIHelpers.label(Translations.T("ctb.stats." + cle), 14,
					UIColors.CYBER_TEXTE))
			grp.add_child(_fleche(paire[1]))
			ligne.add_child(grp)
	if ligne.get_child_count() == 0:
		ligne.add_child(UIHelpers.label("—", 14, UIColors.TEXT_MUTED))

	var sec_caps := UIHelpers.collapsible_section(Translations.T("ctb.mod.section_capacites"),
			_accent(), true, _etat_sections)
	_contenu_apercu.add_child(sec_caps["wrapper"])
	var grille := GridContainer.new()
	grille.columns = 2
	# Hauteur FIXE (3 rangées, le plus long MOD en a 5 capacités) : l'aperçu
	# change au survol des cartes ◆ MODS posées DESSOUS — une hauteur variable
	# les ferait sauter sous la souris (survol → aperçu → saut → survol…).
	grille.custom_minimum_size = Vector2(0.0, 3.0 * 30.0)
	grille.add_theme_constant_override("h_separation", 6)
	grille.add_theme_constant_override("v_separation", 6)
	(sec_caps["body"] as VBoxContainer).add_child(grille)
	for c: String in mod.capacites():
		var carte := PanelContainer.new()
		carte.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		carte.add_theme_stylebox_override("panel", UIHelpers.card_style(_accent(), 0.05, 0.35, 1, 4))
		var m := UIHelpers.margin_of(6)
		carte.add_child(m)
		m.add_child(UIHelpers.label(c, 12, UIColors.CYBER_TEXTE))
		grille.add_child(carte)
	if mod.capacites().is_empty():
		grille.add_child(UIHelpers.label("—", 12, UIColors.TEXT_MUTED))

func _fleche(hausse: bool) -> TextureRect:
	var f := TextureRect.new()
	f.texture = CombatUiSkin.FLECHE_HAUSSE if hausse else CombatUiSkin.FLECHE_BAISSE
	f.flip_v = not hausse   # Arrow_4 est livrée pointe en haut : ▼ = miroir
	f.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	f.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	f.custom_minimum_size = Vector2(14, 13)
	f.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	return f

func _etat_texte(mod: ModData) -> String:
	if mod == mod_actif():
		return Translations.T("ctb.mod.etat_actif")
	if CONFIG.possede(mod.id):
		return Translations.T("ctb.mod.etat_dispo")
	return "🔒 " + Translations.T("ctb.mod.verrouille")

func _couleur_mod(mod: ModData) -> Color:
	if mod == mod_actif():
		return _accent()
	if CONFIG.possede(mod.id):
		return UIColors.CYBER_TEXTE
	return UIColors.TEXT_MUTED

# Carte d'identité (même gabarit que la carte « R-001 · Commun » du Héros).
func _carte_identite(mod: ModData) -> Control:
	var c := _couleur_mod(mod)
	var carte := UIHelpers.xp_panel(c, 0.0, 0.07, 0.80, 1, 4)
	carte.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var m := UIHelpers.margin_of(8)
	carte.add_child(m)
	var ligne := HBoxContainer.new()
	ligne.add_theme_constant_override("separation", 8)
	m.add_child(ligne)
	ligne.add_child(_icone(mod, 18.0))
	var nom := UIHelpers.label(Translations.resource_name(mod, mod.id), 13, Color.WHITE)
	nom.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	ligne.add_child(nom)
	ligne.add_child(UIHelpers.label(_etat_texte(mod), 11, c))
	return carte

# Carte de la section ◆ MODS (gabarit des cartes d'équipement du Héros ;
# verrouillé = gabarit « emplacement vide » grisé).
func _carte_mod(mod: ModData) -> Control:
	var possede := CONFIG.possede(mod.id)
	var c := _couleur_mod(mod)
	var carte := UIHelpers.xp_panel(c, 0.0, 0.07 if possede else 0.03,
			0.80 if mod == mod_actif() else (0.55 if possede else 0.18), 1, 4)
	carte.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	carte.mouse_filter = Control.MOUSE_FILTER_STOP
	carte.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND if possede \
			else Control.CURSOR_ARROW
	var m := UIHelpers.margin_of(8)
	m.mouse_filter = Control.MOUSE_FILTER_IGNORE
	carte.add_child(m)
	var ligne := HBoxContainer.new()
	ligne.add_theme_constant_override("separation", 8)
	ligne.mouse_filter = Control.MOUSE_FILTER_IGNORE
	m.add_child(ligne)
	var ic := _icone(mod, 16.0)
	ic.modulate.a = 1.0 if possede else 0.35
	ligne.add_child(ic)
	var nom := UIHelpers.label(Translations.resource_name(mod, mod.id), 12,
			Color.WHITE if possede else UIColors.TEXT_MUTED)
	nom.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	nom.mouse_filter = Control.MOUSE_FILTER_IGNORE
	ligne.add_child(nom)
	var etat := UIHelpers.label(_etat_texte(mod), 11, c)
	etat.mouse_filter = Control.MOUSE_FILTER_IGNORE
	ligne.add_child(etat)
	carte.mouse_entered.connect(_apercu.bind(mod))
	carte.mouse_exited.connect(func() -> void: _apercu(mod_actif()))
	carte.gui_input.connect(func(ev: InputEvent) -> void:
		if ev is InputEventMouseButton and ev.button_index == MOUSE_BUTTON_LEFT and ev.pressed:
			choisir(mod))
	if possede:
		UIHelpers.add_hover_feedback(carte)
	return carte

func _icone(mod: ModData, cote: float) -> TextureRect:
	var r := TextureRect.new()
	r.texture = mod.icone_allie
	r.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	r.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	r.custom_minimum_size = Vector2(cote, cote)
	r.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	r.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return r

# Choix d'un MOD possédé (clic sur un emplacement ou une carte ; appelable par
# un test). Verrouillé = rien.
func choisir(mod: ModData) -> void:
	if mod == null or not CONFIG.possede(mod.id):
		return
	mod_actif_session = mod.id
	AudioManager.play_sfx("ui_select", -8.0)
	mod_choisi.emit(mod)
	fermer()

# ============================================================
# Poupee — silhouette + 8 emplacements de MOD reliés au corps (calque du
# `HeroDoll` du QG : cases en deux colonnes, nom sous la case, connecteur fin
# vers le point d'ancrage, halo doux derrière la silhouette).
# ============================================================
class Poupee extends Control:
	const HAUTEUR := 236.0
	const HAUTEUR_SILHOUETTE := 214.0
	const CASE := Vector2(36.0, 36.0)
	const COL_X := 132.0          # écart des colonnes de cases au centre
	const Y_PREMIERE := 30.0
	const PAS_Y := 56.0
	# Teinte de la silhouette (livrée NOIRE : invisible sur le fond du cadre
	# sans recoloration — même gris froid que le pantin du QG).
	const TEINTE_SILHOUETTE := Color(0.62, 0.66, 0.74, 0.95)
	# Ancrage de repli (MOD sans calque de silhouette, ex. Equilibrium) :
	# le cœur, en fraction du canevas Mod_Body (811×1250).
	const ANCRE_REPLI := Vector2(0.52, 0.40)

	static var _ancres: Dictionary = {}   # id → Vector2 (fraction du canevas)

	var _panneau: CombatPanneauMod
	var _base: TextureRect
	var _calque: TextureRect
	var _glow: GradientTexture2D
	var _cases: Array = []   # [mod, case, cote, y]

	func _init(panneau: CombatPanneauMod) -> void:
		_panneau = panneau
		custom_minimum_size = Vector2(0, HAUTEUR)
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		_glow = UIHelpers.radial_glow_tex(64, [0.0, 0.35, 1.0], [1.0, 0.55, 0.0])
		var sh := Shader.new()
		sh.code = "shader_type canvas_item;\nuniform vec4 teinte : source_color;\n" \
				+ "void fragment() { COLOR = vec4(teinte.rgb, texture(TEXTURE, UV).a * teinte.a); }"
		var mat := ShaderMaterial.new()
		mat.shader = sh
		mat.set_shader_parameter("teinte", TEINTE_SILHOUETTE)
		_base = _couche(CombatUiSkin.MOD_SILHOUETTE_BASE)
		_base.material = mat
		_calque = _couche(null)
		var ordre := CombatPanneauMod.CONFIG.ordre
		for i in ordre.size():
			var mod: ModData = ordre[i]
			var cote := -1.0 if i < 4 else 1.0
			var y := Y_PREMIERE + float(i % 4) * PAS_Y
			_cases.append([mod, _case(mod), cote, y])
		resized.connect(_disposer)

	func _couche(tex: Texture2D) -> TextureRect:
		var r := TextureRect.new()
		r.texture = tex
		r.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		r.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		r.mouse_filter = Control.MOUSE_FILTER_IGNORE
		add_child(r)
		return r

	func _case(mod: ModData) -> PanelContainer:
		var possede := CombatPanneauMod.CONFIG.possede(mod.id)
		var actif := mod == CombatPanneauMod.mod_actif()
		var c: Color = _panneau._couleur_mod(mod)
		var box := PanelContainer.new()
		box.custom_minimum_size = CASE
		box.size = CASE
		box.add_theme_stylebox_override("panel", UIHelpers.card_style(c,
				0.22 if actif else (0.12 if possede else 0.03),
				1.0 if actif else (0.70 if possede else 0.25), 2 if actif else 1, 6))
		box.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND if possede \
				else Control.CURSOR_ARROW
		add_child(box)
		var ic := _panneau._icone(mod, 24.0)
		ic.modulate.a = 1.0 if possede else 0.30
		box.add_child(ic)
		var nom := UIHelpers.label(Translations.resource_name(mod, mod.id), 9, Color(c, 0.9))
		nom.custom_minimum_size = Vector2(100.0, 0.0)
		nom.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		nom.mouse_filter = Control.MOUSE_FILTER_IGNORE
		box.set_meta("nom", nom)
		add_child(nom)
		box.mouse_entered.connect(_panneau._apercu.bind(mod))
		box.mouse_exited.connect(func() -> void: _panneau._apercu(CombatPanneauMod.mod_actif()))
		box.gui_input.connect(func(ev: InputEvent) -> void:
			if ev is InputEventMouseButton and ev.button_index == MOUSE_BUTTON_LEFT \
					and ev.pressed:
				_panneau.choisir(mod))
		if possede:
			UIHelpers.add_hover_feedback(box)
		return box

	func _rect_silhouette() -> Rect2:
		var tex := CombatUiSkin.MOD_SILHOUETTE_BASE
		var h := HAUTEUR_SILHOUETTE
		var w := h * tex.get_width() / tex.get_height()
		return Rect2(Vector2((size.x - w) * 0.5, (HAUTEUR - h) * 0.5), Vector2(w, h))

	func _disposer() -> void:
		var r := _rect_silhouette()
		for c in [_base, _calque]:
			(c as TextureRect).position = r.position
			(c as TextureRect).size = r.size
		var cx := size.x * 0.5
		for it: Array in _cases:
			var box := it[1] as Control
			var pos := Vector2(cx + float(it[2]) * COL_X, float(it[3]))
			box.position = pos - CASE * 0.5
			var nom := box.get_meta("nom") as Label
			nom.position = Vector2(pos.x - 50.0, pos.y + CASE.y * 0.5 + 1.0)
		queue_redraw()

	func allumer(mod: ModData) -> void:
		_calque.texture = mod.silhouette if mod != null else null
		queue_redraw()

	# Point d'ancrage d'un MOD : centre de la partie peinte de SON calque de
	# silhouette (l'épée d'Annihilator, les yeux de Deadeye…), calculé une fois.
	static func _ancre(mod: ModData) -> Vector2:
		if _ancres.has(mod.id):
			return _ancres[mod.id]
		var a := ANCRE_REPLI
		if mod.silhouette != null:
			var img := mod.silhouette.get_image()
			if img != null:
				var u := img.get_used_rect()
				if u.size.x > 0 and u.size.y > 0:
					a = (Vector2(u.position) + Vector2(u.size) * 0.5) / Vector2(img.get_size())
		_ancres[mod.id] = a
		return a

	func _draw() -> void:
		var r := _rect_silhouette()
		var accent: Color = _panneau._accent()
		draw_texture_rect(_glow, Rect2(Vector2(size.x * 0.5 - 120.0, -6.0),
				Vector2(240.0, HAUTEUR + 12.0)), false, Color(accent, 0.10))
		var cx := size.x * 0.5
		for it: Array in _cases:
			var mod := it[0] as ModData
			var cote := float(it[2])
			var y := float(it[3])
			var c: Color = _panneau._couleur_mod(mod)
			var depuis := Vector2(cx + cote * (COL_X - CASE.x * 0.5 - 2.0), y)
			var vers := r.position + _ancre(mod) * r.size
			var fort := CombatPanneauMod.CONFIG.possede(mod.id)
			draw_line(depuis, vers, Color(c, 0.40 if fort else 0.14), 1.0, true)
			draw_circle(vers, 2.0, Color(c, 0.65 if fort else 0.2), true, -1.0, true)
