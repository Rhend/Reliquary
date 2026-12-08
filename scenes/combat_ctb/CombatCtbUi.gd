# ============================================================
# CombatCtbUi — Écran de combat CTB JOUABLE (Rework Combat, chantier 5).
#
# Écran scindé (référence Advanced Wars) : camp joueur à gauche, camp adverse
# à droite (jusqu'à 3 combattants par camp — architecture N-vs-N actée),
# POSITIONS des sprites seulement — le fond, lui, est un décor UNIQUE plein
# écran partagé par les deux camps (`CombatFondScinde` → `CombatDecorFactory`,
# l'Usine réelle de Christophe ; plus de séparation au sol depuis le
# 02/10/2026, retour Rhend — un seul Lieu existe à ce jour, voir CLAUDE.md) ;
# la peau cyberpunk du chantier 10 habille le chrome par-dessus : panneaux
# opaques, tokens UIColors.CYBER_*, ExpeStyle. Scène de
# bataille : SOL + emplacements des sprites — le personnage principal est le
# sprite Spine RÉEL de Christophe (SpriteSpinePersonnage : Idle en boucle,
# Attack_CaC ou Attack_Shoot selon le GESTE de l'action ; retombe sur le
# placeholder si le runtime spine-godot manque) ; les adversaires ont le leur
# dès qu'ils sont au registre Spine (EnergyBoule en repli sinon). L'attaque du
# JOUEUR déclenche un ZOOM-DUEL façon Darkest Dungeon : les deux personnages
# glissent au centre de l'écran face à face, punch-in fort (crit = plus
# marqué), puis retour — activations ennemies SANS effet de caméra ; seule la
# scène zoome, le chrome UI reste fixe. Un TIR (compétence à distance) garde
# le punch-in mais ne fait converger personne : il cadre le tireur et sa cible.
# DA finale hors scope (Christophe).
#
# Pilote un CtbMoteur DÉJÀ démarré, en pull-based :
#   • activation du camp joueur → attend l'input : Attaquer / Objet (grisé si
#     l'inventaire de run est vide) — Défendre et les compétences ne sont PLUS
#     exposés depuis le 14/10/2026 (le moteur les gère toujours) ; Attaquer ou
#     un objet ciblé → choix de cible À LA SOURIS parmi les ennemis vivants ;
#     les boutons encadrent le combattant dont c'est le tour ;
#   • activations ennemies : auto-résolues (IA du moteur), séquencées par de
#     courtes pauses pour rester lisibles.
#
# Lisibilité : file d'initiative des N_FILE prochaines activations (ordre
# seul, recalculée après chaque action via moteur.prevoir_ordre), PV +
# statuts par carte (CarteCombattantCtb), dégâts flottants distincts
# (normal / CRITIQUE / tick de DoT) via le signal structuré
# `moteur.evenement`, annonce d'embuscade à l'ouverture.
#
# Transitions placeholder : fondu noir en entrée (carte → combat) ; l'issue
# (VICTOIRE / DÉFAITE) s'affiche en fin de bataille, clic pour revenir à la
# carte → signal `fermee(recap)` (l'appelant libère l'écran ; la suite —
# reprise de run, Game Over — reste chez lui).
#
# `facteur_delais` : multiplicateur des pauses (1.0 jeu ; 0.0 = aucun délai
# ni clic de sortie — tests headless).
# ============================================================
class_name CombatCtbUi
extends Control

signal fermee(recap: Dictionary)

const N_FILE := 6              # activations prédites affichées (proposition actée)
# Splash d'ouverture (« ENNEMY DETECTED », voir _intro) : tenue fixe puis fondu
# vers le combat (retour Rhend 07/09/2026 — 1 seconde, peu importe embuscade
# ou mécanique de Lieu à annoncer).
const DUREE_SPLASH_S := 1.0
const DUREE_FONDU_SPLASH_S := 0.45
const DUREE_BANDEAU_TOUR_S := 0.7         # tenue du bandeau « Tour : N » (hors fondus)
# Jauge Menace : AUCUNE mécanique derrière à cette date (Rhend 08/12/2026 —
# « intègre-la sans qu'elle fonctionne ») ; valeurs affichées en attendant la
# vraie courbe méta indexée sur la progression du joueur.
const MENACE_PROVISOIRE_NIVEAU := 1
const MENACE_PROVISOIRE_PROGRESSION := 0.5
const DUREE_FONDU_BANDEAU_TOUR_S := 0.18

# Boutons d'action autour du héros — disposition RELEVÉE sur le GIF
# « Tour_Allier » de Christophe (08/12/2026, supersède les deux colonnes
# étalées du chantier UI_Concept2) : chaque action a SA place, exprimée en
# multiples de la hauteur rendue H du héros, depuis ses pieds (x > 0 = vers
# l'ennemi). [centre du bouton, point B du trait — repli quand l'os manque].
# Attaquer vise l'os de l'épée, Objet celui de la ceinture (livraison « Bone
# UI ») ; Défendre, Capacité et MOD n'ont pas d'os : point B du GIF.
# Objet prend la place de « Move » du GIF (aucune mécanique de déplacement).
const DISPOSITION_ACTIONS := {
	"attaquer": [Vector2(-0.375, -1.24), Vector2(-0.06, -1.22)],
	"defendre": [Vector2(-0.48, -0.94), Vector2(-0.21, -0.77)],
	"objet":    [Vector2(-0.53, -0.40), Vector2(-0.23, -0.38)],
	"mod":      [Vector2(0.475, -1.06), Vector2(0.225, -0.89)],
	"capacite": [Vector2(0.355, -0.59), Vector2(0.03, -0.42)],
}
const ACTIONS_MARGE_ECRAN_PX := 8.0   # un bouton ne s'approche pas plus du bord de l'écran
const TAILLE_BOUTON_ACTION := Vector2(94, 37)
# Trait bouton → corps (GIF) : il SOULIGNE le bouton (sous son bord bas, du
# bord extérieur jusqu'un peu au-delà du bord côté héros), puis part en
# diagonale jusqu'au point B, marqué d'un petit cercle. Géométrie
# procédurale, couleur échantillonnée sur l'asset Cyber_Line
# (CombatUiSkin.couleur_lien).
const LIEN_EPAISSEUR_PX := 2.0
const LIEN_SOUS_BOUTON_PX := 7.0      # écart entre le bas du bouton et son trait
const LIEN_DEBORD_PX := 14.0          # le trait dépasse le bord côté héros
const LIEN_RAYON_NOEUD_PX := 4.5
# File d'initiative (haut-droite).
const FILE_PUCE_TETE_PX := 62.0       # le combattant qui joue
const FILE_PUCE_PX := 46.0            # les activations suivantes
const FILE_SEPARATION_PX := 5
const FILE_ALPHA_QUEUE := 0.55        # opacité de la dernière puce de la file
const FILE_LIGNE_HAUTEUR_PX := 36     # trait Cyber_Line sous la file
const FILE_PIED_HAUTEUR_PX := 38.0

# Zoom-DUEL sur l'attaque du JOUEUR uniquement (recette Darkest Dungeon 1,
# resserrée — retour Rhend) : l'attaquant et sa cible GLISSENT au centre de
# l'écran face à face, comme pour un coup final, pendant que la scène
# punch-in fort ; tenue le temps du coup, puis chacun regagne son
# emplacement. Les activations ennemies n'ont AUCUN effet de caméra. Seule
# la scène (_couche_scene) bouge — le chrome UI reste fixe. Recette et
# constantes dans `DuelZoomFx` (26/08/2026, SOURCE PARTAGÉE avec la vitrine
# ShowRoom — jamais une copie).

var moteur: CtbMoteur
var embuscade := false
# Mécanique forte du Lieu à ANNONCER à l'intro ("" = rien — chantier 15).
# L'écran reste générique : c'est un id de clé Translations (« meca.<id> »),
# fourni par l'appelant ; l'effet lui-même vit dans le moteur (hooks).
var annonce_mecanique := ""
var facteur_delais := 1.0
# Récompenses du combat pour l'écran d'issue (chantier 6) : Callable SANS
# argument retournant {xp, euren} (ou {}) — fournie par l'appelant (le
# sandbox la branche sur ExpeRun.dernier_combat_recompenses). L'écran reste
# générique : il ne connaît ni l'expédition ni l'économie.
var recompenses_fournisseur := Callable()
# Consommables de run (chantier 7) — même pattern : l'inventaire vit chez
# l'appelant (ExpeRun). `inventaire_fournisseur` retourne
# Array[ConsommableData] ; `sur_objet_utilise` est notifiée au moment où
# l'action OBJET est validée (décrément — ExpeRun.consommer). Le bouton
# Objet n'EXISTE que si l'inventaire est non vide (pilier « contenu absent,
# pas grisé ») : recréé/retiré à chaque tour joueur.
var inventaire_fournisseur := Callable()
var sur_objet_utilise := Callable()

# Surcharges de PRÉVISUALISATION dev (ShowRoom UNIQUEMENT, 09/2026 — la
# vitrine est désormais CET écran, pas une copie, voir CLAUDE.md « la
# ShowRoom est un banc d'essai ») : posées par l'appelant avant `add_child`,
# comme `embuscade`/`facteur_delais` ci-dessus. -1 (ou 0 pour le cosmétique/
# la coiffure/le genre) = comportement du jeu réel — niveau d'équipement/
# Maîtrise RÉELS. N'affectent QUE le sprite choisi à la construction, jamais
# les stats ni le déroulé.
var previsu_niveau_heros := -1
var previsu_cosmetique_heros := 0
var previsu_coiffure_heros := 0
# Genre du héros (0 = celui par défaut du registre — voir SpinePersonnagesData.
# avec_genre ; « Relic Femme » livrée le 23/09/2026 en genre 1).
var previsu_genre_heros := 0
# Genre des alliés AUTRES que l'avatar (-1 = le même que le héros). Il n'existe
# aucun système d'alliés dans le jeu à ce jour : un allié supplémentaire prend
# l'apparence du héros, sans cosmétique ni coiffure.
var previsu_genre_allies := -1
var previsu_palier_ennemi := -1

## ligne des pieds : MILIEU de la bande de sol du décor — ALIGNÉ sur
## CombatDecorFactory.DECOR_SOL_FRAC (10/2026, retour Rhend : la grille du
## premier plan ne touchait pas le bas de l'écran). Avant la fusion Ville+
## Usine en un seul décor plein écran, cette valeur (0.806) était calée sur
## la bande de sol de la VILLE, différente de celle de l'Usine (0.857) — cet
## écart décalait tout le décor Usine vers le haut d'environ 37px, laissant
## un vide en bas comblé par un aplat de secours. L'Usine étant désormais le
## seul décor, plus aucune raison de s'écarter de SA propre bande de sol :
## source unique, zéro décalage, zéro vide. Effet de bord attendu et voulu :
## pieds/ombre/pivot du zoom-duel descendent d'environ 37px à l'écran.
const SOL_Y_FRAC := CombatDecorFactory.DECOR_SOL_FRAC
# FORMATION EN LIGNE (GIF « Tour_Allier »/« Tour_Ennemis » de Christophe,
# 08/12/2026 — supersède le triangle du 14/10/2026) : trois EMPLACEMENTS par
# camp sur une même ligne de pieds, le premier membre du camp au plus près du
# centre (le héros devant). Fractions de la largeur d'écran relevées sur le
# GIF ; un emplacement inoccupé garde son socle au sol (ombre sans personnage),
# comme sur le GIF où l'emplacement arrière du joueur est vide.
const PIEDS_Y_FRAC := 0.80
const EMPLACEMENTS_ALLIES: Array[float] = [0.417, 0.240, 0.089]
const EMPLACEMENTS_ENNEMIS: Array[float] = [0.615, 0.766, 0.917]
const SOCLE_VIDE_LARGEUR_PX := 150.0
# Ennemi dont c'est le tour : un pas EN AVANT (agrandi), anneau rouge au sol
# (GIF « Tour_Ennemis »). L'anneau du héros actif est cyan.
const ACTIF_ENNEMI_ECHELLE := 1.12
const DUREE_PAS_ACTIF_S := 0.18
const ANNEAU_ACTIF_ALLIE := Color(0.25, 0.85, 1.0)
const ANNEAU_ACTIF_ENNEMI := Color(1.0, 0.22, 0.2)
const ANNEAU_ACTIF_LARGEUR := 1.45   # × la largeur rendue du personnage (GIF ≈ 233 px sous le héros)
const ANNEAU_ACTIF_APLATI := 0.26    # perspective au sol

# MISE EN OMBRE / SURBRILLANCE (GIF) — teinte de chaque personnage selon la
# phase du tour (`_appliquer_lumieres`) : celui qui agit et sa cible restent
# éclairés, les autres passent dans l'ombre ; la cible survolée d'une attaque
# du joueur se teinte cyan, la cible d'une action ennemie rose.
enum Lumiere { NORMALE, SOMBRE, CIBLE_ALLIEE, CIBLE_ENNEMIE }
const TEINTES_LUMIERE := {
	Lumiere.NORMALE: Color(1, 1, 1),
	Lumiere.SOMBRE: Color(0.30, 0.30, 0.35),
	Lumiere.CIBLE_ALLIEE: Color(0.55, 0.95, 1.10),
	Lumiere.CIBLE_ENNEMIE: Color(1.0, 0.62, 0.70),
}
const DUREE_LUMIERE_S := 0.15
# Pendant la cinématique d'un coup, les non-acteurs deviennent des fantômes
# rouges translucides (GIF), au lieu de disparaître.
const TEINTE_FANTOME := Color(0.62, 0.10, 0.10, 0.45)
# Bandes noires de la cinématique (letterbox du GIF), en fraction de hauteur.
const BANDE_CINE_HAUT_FRAC := 0.15
const BANDE_CINE_BAS_FRAC := 0.12
# Chevron ▼ au-dessus d'une cible (GIF) : le réticule livré (Arrow_2, Λ cyan)
# retourné. Cyan tel quel = ciblable par le joueur ; poussé au ROUGE (teinte
# > 1 sur le rouge) = visé par un ennemi.
const CHEVRON_CIBLE_TAILLE := Vector2(28, 26)
const CHEVRON_CIBLE_ALLIE := Color(1, 1, 1)
const CHEVRON_CIBLE_ENNEMI := Color(1.7, 0.15, 0.15)

# PHASES du tour (GIF) — chacune fixe le chrome visible, les barres de PV
# sous les pieds et l'éclairage (`_entrer_phase`).
#   INTRO       : splash / bandeau « Tour : N » — scène nue, aucun chrome ;
#   COMMANDE    : le joueur choisit — boutons, panneau héros, toutes les barres ;
#   MENU        : sous-menu ouvert (Attaque/Capacité/Objet) — le panneau du
#                 bas devient la liste, tout le monde sauf l'acteur dans l'ombre ;
#   CIBLAGE     : choix de la cible — cibles éclairées + chevron cyan ;
#   EXECUTION   : l'action part — bandeau « / NOM / », acteur + cible seuls
#                 éclairés, panneaux masqués ;
#   ENNEMI      : début d'un tour ennemi — panneau ennemi, ennemi agrandi ;
#   CINEMATIQUE : le coup — aucun chrome, bandes noires.
enum Phase { INTRO, COMMANDE, MENU, CIBLAGE, EXECUTION, ENNEMI, CINEMATIQUE }
const DUREE_CHROME_S := 0.12
# Temps fort « / NOM / » entre la validation d'une action et son exécution.
const DUREE_ANNONCE_ACTION_S := 0.7
const BANDEAU_ACTION_TAILLE := Vector2(367, 88)
const BANDEAU_ACTION_BAS_PX := 26.0
const BANDEAU_ACTION_POLICE := 40
const ORBE_TAILLE := Vector2(64, 64)
# Barre de PV (CarteCombattantCtb) décalée plus BAS que son ancrage naturel
# aux pieds (retour Rhend 17/09/2026) — fraction de la hauteur de la scène,
# même dénominateur que SOL_Y_FRAC/ACTIONS_*_FRAC ci-dessus pour rester
# cohérent quelle que soit la résolution.
const CARTE_DECALAGE_BAS_FRAC := 0.02   # GIF : la barre colle aux pieds (0,05 avant le 08/12/2026)

# Voile de lumière AMBIANT par défaut (17/09/2026, voir _voile_previsu) —
# teinte froide quasi blanche, additive et douce : elle NE remplace aucune
# couleur du décor, elle en soulève juste l'exposition, comme une lumière de
# studio au-dessus de la scène. SOURCE UNIQUE : ShowRoom.NIVEAUX_LUMIERE
# (niveau « Studio ») pointe sur CES MÊMES constantes plutôt que de garder sa
# propre valeur — un seul réglage « lumière normale », qu'on le voie depuis le
# jeu réel ou depuis la vitrine dev. Un peu plus haut que l'ancien défaut
# ShowRoom (0.10 → 0.14) : suffisant pour sortir un palier Commun (gris
# terne) du quasi-noir sans blanchir les néons/le rouge du camp adverse.
const VOILE_TEINTE_DEFAUT := Color(0.78, 0.82, 0.90)
const VOILE_ALPHA_DEFAUT := 0.14

var _cartes: Dictionary = {}   # CtbCombattant → CarteCombattantCtb
# Vignettes « tête/cou/cheveux » des alliés GÉNÉRÉES à la volée pour la file
# d'initiative (voir _demarrer_generation_portrait) — absente tant que le
# rendu SubViewport (différé d'au moins une frame) n'est pas prêt, ou si
# aucun runtime spine-godot. Repli SOUS le fichier livré (`CombatUiSkin.
# portrait_heros`, prioritaire s'il existe un jour), lui-même au-dessus de
# l'initiale du nom (voir _portrait_pour).
var _portraits_generes: Dictionary = {}   # CtbCombattant → Texture2D
# Cibles dont la réaction au coup (Hit/Death, chiffre) attend l'instant
# d'impact du geste de l'attaquant — voir `_sur_evenement` / `_resoudre_impact`.
var _impacts_en_attente: Array[CtbCombattant] = []
var _couche_scene: Control = null   # couches zoomables (fonds + sol + sprites)
# Enveloppe de `_couche_scene` réservée à la SECOUSSE caméra (`CombatDegatsFx.
# secouer`) : sa position/son échelle n'appartiennent qu'à elle, pour ne jamais
# disputer le `scale` de `_couche_scene` au zoom-duel ni fausser la parallaxe
# du décor, qui compense ce scale-là.
var _couche_secousse: Control = null
const DEGATS_FX := preload("res://scenes/combat_ctb/CombatDegatsFx.gd")
# Feel des coups (demande Rhend 11/11/2026). Secousse : [amplitude px, durée s]
# — un coup encaissé par le HÉROS secoue plus qu'un coup porté ; un coup fatal
# ajoute `SECOUSSE_MORT_PX`. Contact gelé (`_geler_contact`) : secondes pendant
# lesquelles les deux corps restent figés sur l'image d'impact.
const SECOUSSE_COUP := [3.0, 0.16]
const SECOUSSE_COUP_SUBI := [5.5, 0.22]
const SECOUSSE_CRIT := [13.0, 0.40]
const SECOUSSE_CRIT_SUBI := [16.0, 0.46]
const SECOUSSE_MORT_PX := 4.0
const GEL_COUP_S := 0.05
const GEL_CRIT_S := 0.11
const GEL_MORT_S := 0.14
# Chronologie d'un coup (voir `_sur_evenement`, « attaque ») : délai entre le
# début de l'approche du duel et le départ du geste de l'attaquant.
const DUEL_DELAI_GESTE := 0.06
# Respirations de la boucle (× facteur_delais) : avant qu'un ennemi n'agisse,
# entre deux activations, et avant l'écran d'issue (le coup fatal se lit).
const PAUSE_AVANT_ENNEMI_S := 0.45
const PAUSE_ENTRE_ACTIVATIONS_S := 0.30
const PAUSE_AVANT_ISSUE_S := 0.45
# Chiffre de dégâts : taille de base + bonus selon la part des PV max de la
# cible emportée par le coup (plafonnée à `DEGATS_PART_PLEINE`).
const DEGATS_TAILLE := [26, 10]
const DEGATS_TAILLE_CRIT := [42, 12]
const DEGATS_PART_PLEINE := 0.5
const DEGATS_MARGE_TETE := 20.0   # px au-dessus du sommet de la silhouette
var _tour_a_annoncer := false   # posé par l'événement moteur "tour", consommé par `_boucle`
# Écran de test (ShowRoom, sandbox) : à poser AVANT l'ajout à l'arbre — le menu
# pause n'y écrit jamais la sauvegarde.
var sauvegarde_permise := true
var _jauge_menace: CombatJaugeMenace
var _menu_pause: CombatMenuPause
var _pause_debut_ms := 0
var _btn_mod: Button
var _panneau_mod: CombatPanneauMod = null
var _duel_tween: Tween = null
var _fin_geste_ms := 0   # horloge (ms) de fin du geste d'attaque en cours
const SHADER_BRUME_DUEL := preload("res://scenes/combat_ctb/brume_duel.gdshader")
# Part de chaque bord de l'écran plongée dans la brume noire pendant un duel
# (retour Rhend 14/10/2026 : 15 % puis 30 %, à régler à l'œil).
const BRUME_DUEL_LARGEUR := 0.30
const FONDU_BRUME_S := 0.2         # fondu de sortie, APRÈS la fin du dézoom
var _brume_duel: ColorRect = null
var _duel_fx_tween: Tween = null
var _duel_att_tenu: SpriteSpinePersonnage = null   # attaquant dont le geste est TENU
var _duel_masques: Array = []       # ombres des non-acteurs + toutes les barres, effacées pendant le duel
var _duel_fantomes: Array[CanvasItem] = []   # non-acteurs en fantômes rouges pendant le duel
var _phase_avant_cine := Phase.EXECUTION
var _duel_restaure: Array = []      # paires [CanvasItem, position d'origine]
var _duel_acteurs: Array = []       # [attaquant, cible] du duel en cours
var _duel_ordre_restaure: Array = []   # [CanvasItem attaquant, index d'origine dans _sol]
# Ciblage À LA SOURIS dans la scène (retour Rhend 07/2026) : une zone de
# clic invisible par ennemi, ACTIVE seulement en mode ciblage — l'ennemi se
# choisit en le cliquant (scène ou carte), plus de rangée de boutons nominatifs.
var _zones_cible: Dictionary = {}   # CtbCombattant → Control (zone de clic)
var _cible_survolee: CtbCombattant = null
var _ciblage_actif := false
var _sol: Control = null       # scène : sol + emplacements des futurs sprites
# Voile de LUMIÈRE au-dessus du décor, EN DESSOUS des personnages (jamais sur
# eux — on éclaire le décor, jamais les personnages, dont le rendu Spine a
# déjà sa propre exposition). Posé à un niveau AMBIANT PAR DÉFAUT (voir
# VOILE_TEINTE_DEFAUT/VOILE_ALPHA_DEFAUT) — ⚠ RETOUR au 17/09/2026 (Rhend :
# « tout est assez sombre, travail propre d'highlight/ombre-lumière sur toute
# l'UI de combat ») : avant cette date, le voile démarrait TRANSPARENT (zéro
# lumière) et seule la ShowRoom le réglait (`previsu_definir_voile`,
# jamais appelé par le jeu réel) — la vitrine tournait donc TOUJOURS mieux
# éclairée que le vrai combat, qui rendait sa version la plus sombre possible
# par pur défaut de câblage, pas par choix de DA (CLAUDE.md notait déjà :
# « un fond quasi noir noie les paliers Commun » — un constat qui s'appliquait
# au jeu réel sans que personne ne l'y corrige). `previsu_definir_voile`
# (ShowRoom) reste un OVERRIDE possible par-dessus ce défaut, posé après coup.
var _voile_previsu: ColorRect = null
var _orbes: Dictionary = {}    # CtbCombattant → EnergyBoule (placeholder sprite)
var _sprites: Dictionary = {}  # CtbCombattant → SpriteSpinePersonnage (sprite RÉEL)
var _ombres: Dictionary = {}   # CtbCombattant → CombatOmbrePortee (ombre au sol, sous le sprite/orbe)
var _pieds: Dictionary = {}    # CtbCombattant → point d'appui au sol (dessin)
var _panneau_file: VBoxContainer
var _file_box: HBoxContainer
var _pied_file: Control
var _ligne_file: NinePatchRect
var _chevron_file: TextureRect
var _lbl_tour: Label
var _panneau_stats: CombatPanneauStats
# « Entité alliée en sélection » du panneau de stats — un seul allié possible
# aujourd'hui (l'avatar), câblé ici pour qu'un futur multi-héros n'ait qu'à
# réassigner CETTE variable (voir CombatPanneauStats).
var _entite_alliee_selectionnee: CtbCombattant = null
# Panneau de stats ENNEMI (bas-droite, UI_Concept4). L'ennemi montré se décide
# par priorité (`_ennemi_affiche`) : survolé > dernier inspecté (cible
# cliquée, ou ennemi qui vient d'agir) > premier vivant > rien (masqué).
var _panneau_stats_ennemi: CombatPanneauStats
var _ennemi_survole: CtbCombattant = null   # ennemi sous la souris (le panneau rouge le montre tant qu'il l'est)
var _acteur_actif: CtbCombattant = null    # combattant dont c'est le tour d'initiative
var _ennemi_inspecte: CtbCombattant = null
# Traits bouton → corps calculés par `_disposer_actions`, peints par
# `_dessiner_liens_actions` (voir CombatUiSkin.couleur_lien).
var _liens_actions: Array[Dictionary] = []
# Boutons d'action (GIF) : créés une fois, montrés au tour du joueur.
var _btn_attaquer: Button
var _btn_defendre: Button
var _btn_objet: Button            # grisé si l'inventaire de run est vide
var _btn_capacite: Button         # grisé si le combattant n'a aucune compétence non offensive
# Boutons d'action : Control de positionnement LIBRE (places du GIF autour du
# héros, voir `_disposer_actions`) ; il peint aussi leurs traits.
var _rangee_boutons: Control
# Sous-menu ouvert (Attaque / Capacité / Objet), à la place du panneau héros.
var _liste: CombatPanneauListe = null
var _liste_bouton: Button = null   # bouton qui l'a ouverte (reste seul, en surbrillance)
# Action choisie qui attend sa CIBLE (clic sur un ennemi) — {} = aucune.
var _action_ciblee: Dictionary = {}
# Phase du tour et éclairage (voir Phase / Lumiere).
var _phase := Phase.INTRO
var _lumieres: Dictionary = {}      # CtbCombattant → Lumiere
var _chevrons: Dictionary = {}      # CtbCombattant → Color (▼ au-dessus de la tête)
var _cible_execution: CtbCombattant = null   # cible de l'action annoncée (phase EXECUTION)
var _echelles_base: Dictionary = {}   # CtbCombattant → scale de son nœud au repos
var _socles_vides: Array[CombatOmbrePortee] = []
var _bandeau_action: Control = null
var _bandes_cine: Array[ColorRect] = []
var _tweens_chrome: Dictionary = {}   # CanvasItem → Tween de fondu
var _fx: DEGATS_FX             # couche FX plein écran (chiffres, gerbes, secousse)
var _voile: ColorRect          # fondu de transition + écran d'issue
var _voile_contenu: VBoxContainer
var _recap: Dictionary = {}
var _action_en_attente: Dictionary = {}
signal _action_choisie

func _init(m: CtbMoteur, avec_embuscade: bool = false) -> void:
	moteur = m
	embuscade = avec_embuscade

# Fabrique l'écran CÂBLÉ au combat en cours d'une run d'expédition —
# récompenses, inventaire, consommation, libération à la fermeture (câblage
# identique jeu réel / sandbox : UN point de vérité). L'écran lui-même reste
# générique : le contrat n'est fait QUE des Callables déjà publics.
# `data` = payload de combat_demarre (embuscade, mécanique de Lieu…) ;
# `sur_fermee` est appelée après libération (rafraîchissement chez l'appelant).
static func pour_run(run: ExpeRun, data: Dictionary, sur_fermee: Callable) -> CombatCtbUi:
	var ui := CombatCtbUi.new(run.combat_en_cours, bool(data.get("embuscade", false)))
	ui.annonce_mecanique = str(data.get("mecanique", ""))
	ui.recompenses_fournisseur = func() -> Dictionary:
		return run.dernier_combat_recompenses
	ui.inventaire_fournisseur = func() -> Array:
		return run.inventaire
	ui.sur_objet_utilise = func(objet: ConsommableData) -> void:
		run.consommer(objet)
	ui.fermee.connect(func(_r: Dictionary) -> void:
		ui.queue_free()
		sur_fermee.call())
	return ui

# Surcharge le voile de lumière au-delà de son niveau ambiant par défaut
# (VOILE_TEINTE_DEFAUT/VOILE_ALPHA_DEFAUT, posé par `_construire()`) — la
# ShowRoom s'en sert pour comparer les 4 niveaux d'éclairage (B). Sans effet
# si appelé avant `_construire()` (le voile n'existe pas encore) ; la
# ShowRoom l'appelle donc après `add_child`, comme le reste de son overlay dev.
func previsu_definir_voile(couleur: Color) -> void:
	if _voile_previsu != null:
		_voile_previsu.color = couleur

func _ready() -> void:
	# and_offsets : set_anchors_preset seul CONSERVE les offsets courants —
	# ajouté à un SubViewport (ScreenshotTool), l'écran restait en 0×0.
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP   # bloque la carte en dessous
	_construire()
	CombatUiSkin.installer_curseur()
	tree_exiting.connect(CombatUiSkin.retirer_curseur)
	moteur.evenement.connect(_sur_evenement)
	moteur.victoire.connect(func(r: Dictionary) -> void: _recap = r)
	moteur.defaite.connect(func(r: Dictionary) -> void: _recap = r)
	_boucle()

# ─── Construction (100 % code — règle projet) ────────────────

# Sprite/ombre RÉELS d'UN combattant, ou repli EnergyBoule — factorisé hors
# de `_construire()` pour que `previsu_rafraichir_visuel` (hot-reload du
# palier/niveau/costume prévisualisés, ShowRoom) reconstruise EXACTEMENT le
# même visuel, sans dupliquer cette logique en deux endroits qui pourraient
# diverger. N'ajoute PAS la carte HUD (celle-ci ne dépend jamais de
# l'apparence, jamais reconstruite — voir `previsu_rafraichir_visuel`).
func _construire_visuel(cb: CtbCombattant) -> void:
	# Construit AVANT l'ombre (mais pas encore ajouté à l'arbre) pour pouvoir
	# mesurer sa largeur RENDUE réelle (`largeur_rendue_px`) — l'ombre doit
	# englober l'encombrement du personnage qu'elle porte, pas une taille
	# fixe pour tout le monde (retours Rhend 29/08/2026 : « aucune
	# corrélation entre la taille du sprite et l'ombre », puis « elle doit
	# englober la taille de l'entité »).
	var sprite: SpriteSpinePersonnage = null
	if cb.est_joueur():
		# creer_heros() et pas creer() : l'apparence vient du registre —
		# sans skin posée, l'export « costumes » de Relic est invisible.
		# Avatar comme allié supplémentaire : voir `_apparence_allie`.
		var a := _apparence_allie(cb)
		sprite = SpriteSpinePersonnage.creer_heros(a[0], a[1], a[2], a[3])
		# Vignette de file d'initiative GÉNÉRÉE à la volée (retour Rhend
		# 17/09/2026) : portrait_heros() n'a aucun fichier livré pour le héros
		# à ce jour (contrairement aux ennemis) — tant que ça reste vrai,
		# `_portrait_pour` retombe sur l'initiale. Fire-and-forget, EXACTEMENT
		# la même apparence que le sprite ci-dessus.
		_demarrer_generation_portrait(cb, a)
	else:
		# Ennemi : même registre / même apparence que la ShowRoom, qui EST
		# cet écran depuis 09/2026 (voir CLAUDE.md « la ShowRoom est un
		# banc d'essai ») — {} tant que sa livraison Spine n'existe pas
		# encore, repli sur EnergyBoule ci-dessous.
		sprite = _creer_sprite_ennemi(cb)
		_portraits_generes.erase(cb)   # hot-reload de palier : l'ancien portrait est périmé
		_demarrer_generation_portrait_ennemi(cb)
	var largeur_ref := ORBE_TAILLE.x
	if sprite != null:
		var l := sprite.largeur_rendue_px()
		if l > 0.0:
			largeur_ref = l
	# Ombre portée AVANT le sprite/orbe : l'ordre d'ajout EST l'ordre de
	# dessin dans Godot, donc l'ombre reste sous le personnage sans jouer
	# avec le z-index (voir CombatOmbrePortee).
	var ombre := CombatOmbrePortee.creer(largeur_ref)
	if ombre != null:
		_ombres[cb] = ombre
		_sol.add_child(ombre)
	if sprite != null:
		_sprites[cb] = sprite
		_echelles_base[cb] = sprite.scale
		_sol.add_child(sprite)
		# Mort finie : le personnage disparaît, son ombre et sa carte avec.
		sprite.disparu.connect(func() -> void:
			if is_instance_valid(ombre):
				ombre.visible = false
			var carte_cb: Control = _cartes.get(cb)
			if is_instance_valid(carte_cb):
				carte_cb.visible = false)
	else:
		var orbe := EnergyBoule.new()
		orbe.accent = ExpeStyle.accent_camp(cb.est_joueur())
		orbe.size = ORBE_TAILLE
		_orbes[cb] = orbe
		_echelles_base[cb] = orbe.scale
		_sol.add_child(orbe)
		# Placeholder de sprite, pas un élément interactif (EnergyBoule
		# est cliquable par défaut au Village) : souris ignorée.
		orbe.mouse_filter = Control.MOUSE_FILTER_IGNORE

# Apparence d'un combattant du camp JOUEUR : [niveau, cosmétique, coiffure,
# genre] — SOURCE UNIQUE du sprite et du portrait de file. Avatar : surcharges
# dev ShowRoom (`previsu_*`), -1/0 = comportement réel (Nv1, la dotation de
# départ). Autre allié : voir `previsu_genre_allies`.
func _apparence_allie(cb: CtbCombattant) -> Array[int]:
	var niveau := previsu_niveau_heros if previsu_niveau_heros > 0 else 1
	if cb == moteur.avatar():
		return [niveau, previsu_cosmetique_heros, previsu_coiffure_heros, previsu_genre_heros]
	return [niveau, 0, 0,
			previsu_genre_allies if previsu_genre_allies >= 0 else previsu_genre_heros]

# Hot-reload du VISUEL prévisualisé (ShowRoom UNIQUEMENT, retour Rhend :
# « t'es obligé de reload le combat ? ») : ↑/↓/H/V ne changent QUE le skin
# affiché, JAMAIS les stats (le palier ennemi prévisualisé ne touche pas
# `CtbPont.combattant_depuis_entite`, qui reste sur la Maîtrise réelle) — le
# moteur, les PV en cours, l'ordre d'initiative n'ont donc aucune raison de
# bouger. `pour_ennemi` borne le rafraîchissement à un camp : changer le
# costume du héros ne doit jamais retoucher l'ennemi, et réciproquement.
# Change de CRÉATURE (←/→) reste une reconstruction complète côté ShowRoom
# (`_lancer_duel`) : ça change les stats réelles, donc le combattant du
# moteur lui-même — pas un simple habillage.
func previsu_rafraichir_visuel(pour_ennemi: bool) -> void:
	if _sol == null:
		return
	for cb in moteur.combattants:
		if cb.est_joueur() == pour_ennemi:
			continue
		var carte: CarteCombattantCtb = _cartes.get(cb)
		for dico: Dictionary in [_ombres, _sprites, _orbes]:
			if dico.has(cb):
				var ancien: Node = dico[cb]
				_sol.remove_child(ancien)
				ancien.queue_free()
				dico.erase(cb)
		_construire_visuel(cb)
		# Réinsère juste AVANT la carte de CE combattant — ombre < sprite <
		# carte, comme à la construction initiale. Le reste de l'arbre (les
		# autres combattants) n'a pas bougé.
		if carte != null:
			if _ombres.has(cb):
				_sol.move_child(_ombres[cb], carte.get_index())
			var noeud := _noeud_bataille(cb)
			if noeud != null:
				_sol.move_child(noeud, carte.get_index())
	_placer_orbes()
	# La puce de file d'initiative de ce combattant porte le même portrait
	# que son sprite (`_portrait_pour`) : sans ce rafraîchissement, elle
	# resterait sur l'ancien palier/niveau après un hot-reload.
	_rafraichir_file()
	_appliquer_lumieres(true)   # les sprites reconstruits ont perdu leur teinte

func _construire() -> void:
	# Fond : décor RÉEL de Christophe, PLEIN ÉCRAN pour les deux camps
	# (`CombatFondScinde`, PARTAGÉ avec la vitrine ShowRoom — une seule
	# source, jamais deux copies qui divergent). La peau cyberpunk habille le
	# chrome PAR-DESSUS (panneaux opaques).
	# Conteneur ZOOMABLE de la scène de bataille (fond + sol + sprites) : le
	# zoom d'attaque façon Darkest Dungeon ne scale que lui — le chrome UI
	# (file, cartes, actions, FX) reste fixe par-dessus.
	_couche_scene = Control.new()
	_couche_scene.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_couche_scene.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_couche_secousse = Control.new()
	_couche_secousse.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_couche_secousse.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_couche_secousse)
	_couche_secousse.add_child(_couche_scene)
	# Brume noire de bordure du zoom-duel : AU-DESSUS de la scène zoomée (elle
	# ne zoome pas avec elle), SOUS tout le chrome ajouté ensuite.
	_brume_duel = ColorRect.new()
	_brume_duel.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_brume_duel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_brume_duel.color = Color.WHITE
	var mat_brume := ShaderMaterial.new()
	mat_brume.shader = SHADER_BRUME_DUEL
	mat_brume.set_shader_parameter("largeur", BRUME_DUEL_LARGEUR)
	mat_brume.set_shader_parameter("intensite", 0.0)
	_brume_duel.material = mat_brume
	_brume_duel.visible = false
	add_child(_brume_duel)
	# Bandes noires de la cinématique d'un coup (letterbox du GIF), au-dessus
	# de la scène zoomée — hauteur 0 hors cinématique (`_duel_ambiance_jouer`).
	for haut: bool in [true, false]:
		var bande := ColorRect.new()
		bande.color = Color.BLACK
		bande.mouse_filter = Control.MOUSE_FILTER_IGNORE
		bande.anchor_right = 1.0
		if not haut:
			bande.anchor_top = 1.0
			bande.anchor_bottom = 1.0
		add_child(bande)
		_bandes_cine.append(bande)
	CombatFondScinde.construire(_couche_scene, SOL_Y_FRAC)

	# Voile de lumière — posé APRÈS le décor, AVANT `_sol` (donc sous les
	# personnages) : ordre d'ajout = ordre de dessin. Part du niveau AMBIANT
	# PAR DÉFAUT (voir VOILE_TEINTE_DEFAUT/VOILE_ALPHA_DEFAUT ci-dessus) — le
	# jeu réel n'a plus besoin d'appeler quoi que ce soit pour être éclairé ;
	# `previsu_definir_voile` (ShowRoom) reste libre de le régler PAR-DESSUS.
	_voile_previsu = ColorRect.new()
	_voile_previsu.color = Color(VOILE_TEINTE_DEFAUT, VOILE_ALPHA_DEFAUT)
	_voile_previsu.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_voile_previsu.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_couche_scene.add_child(_voile_previsu)

	# Scène de bataille : SOL + emplacements des futurs sprites de personnages
	# (placeholder : boules de lumière — retour Rhend, chantier 10).
	_sol = Control.new()
	_sol.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_sol.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_sol.draw.connect(_dessiner_sol)
	_sol.resized.connect(_placer_orbes)
	_couche_scene.add_child(_sol)
	for cb in moteur.combattants:
		_construire_visuel(cb)
		# HUD compact (PV + statuts) SOUS LES PIEDS de CE combattant — chantier
		# UI_Concept2 (07/09/2026, le mockup fait foi) : plus de carte en
		# colonne latérale. Ajoutée APRÈS le sprite/orbe pour rester visible
		# par-dessus lui ; positionnée par `_placer_orbes()`.
		var carte := CarteCombattantCtb.new(cb)
		_cartes[cb] = carte
		_sol.add_child(carte)
	# Zones de CLIC des ennemis (ciblage à la souris) : invisibles, posées
	# sur l'emplacement du personnage, dormantes hors mode ciblage.
	for cb in moteur.combattants:
		if cb.est_joueur():
			continue
		var zone := Control.new()
		zone.size = Vector2(96, 116)
		zone.mouse_filter = Control.MOUSE_FILTER_IGNORE
		zone.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		zone.gui_input.connect(_sur_zone_input.bind(cb))
		zone.mouse_entered.connect(_sur_zone_survol.bind(cb, true))
		zone.mouse_exited.connect(_sur_zone_survol.bind(cb, false))
		_sol.add_child(zone)
		_zones_cible[cb] = zone
	_placer_orbes()

	# Panneau de stats détaillé, bas-gauche (chantier UI_Concept2) : lié à
	# l'« entité alliée en sélection » — un seul allié possible aujourd'hui,
	# voir `_entite_alliee_selectionnee` et `CombatPanneauStats`.
	_entite_alliee_selectionnee = moteur.avatar()
	_panneau_stats = CombatPanneauStats.creer(true)
	add_child(_panneau_stats)
	_panneau_stats.definir_combattant(_entite_alliee_selectionnee)
	# Pendant ennemi, bas-droite (UI_Concept4) : même widget, camp rouge.
	_panneau_stats_ennemi = CombatPanneauStats.creer(false)
	add_child(_panneau_stats_ennemi)
	_rafraichir_panel_ennemi()

	# File d'initiative compacte, HAUT-DROITE (chantier UI_Concept2 : rangée
	# HORIZONTALE de puces carrées façon portraits, plus de colonne de noms en
	# toutes lettres ni de gros panneau bordé — le mockup n'en a pas).
	# Repositionné À LA MAIN (`_repositionner_panneau_file`, pas un ancrage
	# posé une fois) : son contenu n'existe pas encore ici, il arrive via
	# `_rafraichir_file()` — un ancrage figé se serait retrouvé à agrandir la
	# boîte HORS ÉCRAN vers la droite au premier remplissage.
	# REFONTE 11/2026 (retour Rhend, mockup UI_Concept4 à l'appui) : portraits
	# nettement plus grands, la puce de TÊTE = le combattant qui joue (plus
	# grande, halo), les suivantes s'estompent avec la distance ; dessous, le
	# chevron sous la tête, « Tour : N » et le VRAI trait Cyber_Line de Christophe.
	_panneau_file = VBoxContainer.new()
	_panneau_file.add_theme_constant_override("separation", 3)
	_panneau_file.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_panneau_file)
	_file_box = HBoxContainer.new()
	_file_box.add_theme_constant_override("separation", FILE_SEPARATION_PX)
	_file_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_panneau_file.add_child(_file_box)
	# Pied de la file : enfants posés À LA MAIN (`_repositionner_panneau_file`).
	_pied_file = Control.new()
	_pied_file.custom_minimum_size = Vector2(0.0, FILE_PIED_HAUTEUR_PX)
	_pied_file.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_panneau_file.add_child(_pied_file)
	_ligne_file = NinePatchRect.new()
	_ligne_file.texture = CombatUiSkin.ligne_cyber(FILE_LIGNE_HAUTEUR_PX)
	# Seul le segment horizontal s'étire ; la descente et le cercle (≈ dernier
	# tiers de l'asset) gardent leurs proportions.
	_ligne_file.patch_margin_left = 2
	_ligne_file.patch_margin_right = int(_ligne_file.texture.get_width() * 0.36)
	_ligne_file.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_pied_file.add_child(_ligne_file)
	_chevron_file = TextureRect.new()
	_chevron_file.texture = CombatUiSkin.CHEVRON
	_chevron_file.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_chevron_file.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_chevron_file.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_pied_file.add_child(_chevron_file)
	_lbl_tour = ExpeStyle.label_mono("", 17, UIColors.CYBER_ACCENT)
	_pied_file.add_child(_lbl_tour)
	_repositionner_panneau_file()

	# Jauge MENACE, haut-centre (livraison 01/12/2026) — VISUELLE seulement,
	# valeur provisoire (voir MENACE_PROVISOIRE_* et CombatJaugeMenace).
	_jauge_menace = CombatJaugeMenace.new()
	add_child(_jauge_menace)
	_jauge_menace.definir(MENACE_PROVISOIRE_NIVEAU, MENACE_PROVISOIRE_PROGRESSION)

	# Boutons d'action (GIF « Tour_Allier ») : Control à positionnement LIBRE,
	# chaque bouton à SA place autour du héros dont c'est le tour, relié à son
	# corps par un trait (voir `_disposer_actions`). Attack / Block / Capacity
	# / MOD du GIF, + Objet à la place de « Move » (pas de mécanique de
	# déplacement ; les consommables de run, eux, existent).
	_rangee_boutons = Control.new()
	_rangee_boutons.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_rangee_boutons.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_rangee_boutons.draw.connect(_dessiner_liens_actions)
	add_child(_rangee_boutons)
	_btn_attaquer = _creer_bouton_action("ctb.attaquer", _sur_attaquer)
	_btn_defendre = _creer_bouton_action("ctb.defendre", _sur_defendre)
	_btn_objet = _creer_bouton_action("ctb.objet", _sur_objet)
	_btn_capacite = _creer_bouton_action("ctb.capacite", _sur_capacite)
	# MOD (GIF « Modul ») : ouvre CombatPanneauMod — UI seulement, ne consomme
	# pas le tour.
	_btn_mod = _creer_bouton_action("ctb.mod.bouton", _sur_mod)
	_montrer_actions(false)

	# Couche FX (dégâts flottants) au-dessus de tout le contenu de jeu.
	# Chiffres accrochés aux têtes, gerbes d'impact, secousse, hit-stop : voir
	# `CombatDegatsFx`.
	_fx = DEGATS_FX.new()
	add_child(_fx)

	# PAS de scanlines ici (retiré 17/09/2026, retour Rhend : « enlève le
	# [filtre scanlines] concernant les combats ») — le reste de la peau
	# cyberpunk (expédition, panneau de lancement, écrans de message) les
	# garde, voir ExpeStyle.scanlines.

	# Voile de transition (début / fin de bataille) — au-dessus de tout.
	_voile = ColorRect.new()
	_voile.color = Color(0, 0, 0, 1)
	_voile.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_voile.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(_voile)
	_voile_contenu = VBoxContainer.new()
	_voile_contenu.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	_voile_contenu.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_voile_contenu.grow_vertical = Control.GROW_DIRECTION_BOTH
	_voile_contenu.alignment = BoxContainer.ALIGNMENT_CENTER
	_voile.add_child(_voile_contenu)

	# Pause (haut-gauche) — AU-DESSUS de tout, voile compris : sa fenêtre doit
	# couvrir l'écran d'issue. Bouton masqué pendant le splash d'ouverture.
	_menu_pause = CombatMenuPause.new()
	_menu_pause.sauvegarde_permise = sauvegarde_permise
	_menu_pause.montrer_bouton(false)
	_menu_pause.ouvert_change.connect(_sur_pause)
	add_child(_menu_pause)
	_entrer_phase(Phase.INTRO)   # scène nue jusqu'au premier tour

# Sprite Spine RÉEL d'un ennemi si son entrée existe au registre — MÊME
# apparence/orientation que la ShowRoom (banc d'essai partagé, voir CLAUDE.md
# « la ShowRoom est un banc d'essai, pas une fin ») : sens d'export lu du
# registre (`echelle_x(entree, false)` — camp adverse regarde vers la
# GAUCHE), hauteur cible = son chara design (`hauteur_cible_px`). Le palier
# affiché suit la Maîtrise RÉELLE de la créature (`maitrise_actuelle`,
# 0=Commun..4=Légendaire — mêmes indices que les 5 skins de palier) : deux
# WorkBot au même combat peuvent donc ne pas avoir la même apparence si leur
# progression diverge. `previsu_palier_ennemi` (ShowRoom) force un palier au
# lieu de la Maîtrise réelle — -1 = comportement réel. null tant que la
# livraison Spine de cette créature n'existe pas (registre vide pour son id)
# — l'appelant retombe sur EnergyBoule, exactement comme avant ce branchement.
func _creer_sprite_ennemi(cb: CtbCombattant) -> SpriteSpinePersonnage:
	var entree := SpinePersonnagesData.par_id(cb.data.id)
	if entree.is_empty():
		return null
	var apparences := SpinePersonnagesData.apparences(entree)
	if apparences.is_empty():
		return null
	var sprite := SpriteSpinePersonnage.creer(str(entree.get("skel", "")),
			str(entree.get("atlas", "")),
			apparences[clampi(_palier_ennemi(cb), 0, apparences.size() - 1)],
			SpinePersonnagesData.hauteur_cible_px(entree))
	if sprite != null:
		sprite.orienter(SpinePersonnagesData.echelle_x(entree, false))
	return sprite

# Palier AFFICHÉ d'un ennemi (skin Spine ET portrait de file) : la Maîtrise
# réelle de la créature, sauf surcharge dev `previsu_palier_ennemi`
# (ShowRoom, jamais posée par le jeu réel). Centralisé pour que le sprite et
# le portrait ne puissent jamais afficher deux paliers différents.
func _palier_ennemi(cb: CtbCombattant) -> int:
	return previsu_palier_ennemi if previsu_palier_ennemi >= 0 \
			else int(GameData.get_entity(cb.data.id).get("maitrise_actuelle", 0))

# Portrait d'UN combattant pour sa puce de file d'initiative — même source
# que son sprite : le héros suit son niveau d'équipement prévisualisé/réel,
# l'ennemi son palier réel/prévisualisé (`_palier_ennemi`, PARTAGÉ avec
# `_creer_sprite_ennemi`). Camp joueur : fichier livré prioritaire
# (`CombatUiSkin.portrait_heros`, toujours null à ce jour — aucune livraison),
# sinon la vignette GÉNÉRÉE (`_portraits_generes`, voir _demarrer_generation_
# portrait). `null` si ni l'un ni l'autre n'est disponible — l'appelant
# (`_rafraichir_file`) retombe sur l'initiale du nom.
func _portrait_pour(cb: CtbCombattant) -> Texture2D:
	if cb.est_joueur():
		var livre := CombatUiSkin.portrait_heros(_apparence_allie(cb)[0])
		return livre if livre != null else _portraits_generes.get(cb)
	# Ennemi : le portrait GÉNÉRÉ d'abord (net, même cadrage que les alliés) ;
	# le fichier livré ne sert plus que de repli (génération en cours, headless).
	if _portraits_generes.has(cb):
		return _portraits_generes[cb]
	var entree := SpinePersonnagesData.par_id(cb.data.id)
	if entree.is_empty():
		return null
	return CombatUiSkin.portrait_ennemi(str(entree.get("nom", "")), _palier_ennemi(cb))

# Lance en tâche de fond la génération de la vignette « tête/cou/cheveux »
# d'un allié (retour Rhend 17/09/2026 — voir _portraits_generes ; `a` =
# `_apparence_allie(cb)`). Fire-and-
# forget : le rendu SubViewport est DIFFÉRÉ d'au moins une frame
# (CombatUiSkin.generer_portrait_heros), `_portrait_pour` retombe sur
# l'initiale en attendant ; une fois prête, on rafraîchit juste la file pour
# la faire apparaître, sans reconstruire l'écran. Mise en cache côté
# CombatUiSkin (niveau/cosmétique/coiffure) : gratuit dès la 2e fois pour la
# même apparence, y compris d'un combat à l'autre.
func _demarrer_generation_portrait(cb: CtbCombattant, a: Array[int]) -> void:
	var tex := await CombatUiSkin.generer_portrait_heros(a[0], a[1], a[2], self, a[3])
	if tex == null or not is_inside_tree():
		return
	_portraits_generes[cb] = tex
	_rafraichir_file()

# Même chose pour un ENNEMI, au palier affiché par son sprite.
func _demarrer_generation_portrait_ennemi(cb: CtbCombattant) -> void:
	var entree := SpinePersonnagesData.par_id(cb.data.id)
	if entree.is_empty():
		return
	var apparences := SpinePersonnagesData.apparences(entree)
	if apparences.is_empty():
		return
	var tex := await CombatUiSkin.generer_portrait(entree,
			apparences[clampi(_palier_ennemi(cb), 0, apparences.size() - 1)], self)
	if tex == null or not is_inside_tree():
		return
	_portraits_generes[cb] = tex
	_rafraichir_file()

# Panneaux du bas (GIF) : héros PLAQUÉ bas-gauche, ennemi bas-droite, chacun
# la moitié de l'écran, hauteur fixe (CombatPanneauStats.HAUTEUR) ; la liste
# d'actions (sous-menu) prend exactement la place du panneau héros.
func _repositionner_panel_stats() -> void:
	# GIF : panneau héros bas-GAUCHE, panneau ennemi bas-DROITE, chacun ~la
	# moitié de l'écran ; la liste d'actions prend EXACTEMENT la place du
	# panneau héros.
	var l := size.x * 0.495
	var h := CombatPanneauStats.HAUTEUR
	for p: Control in [_panneau_stats, _liste]:
		if p != null and is_instance_valid(p):
			p.size = Vector2(l, h)
			p.position = Vector2(0.0, size.y - h)
	if _panneau_stats_ennemi != null:
		_panneau_stats_ennemi.size = Vector2(l, h)
		_panneau_stats_ennemi.position = Vector2(size.x - l, size.y - h)

# Ennemi à montrer dans le panneau de droite (GIF) : au tour d'un ennemi,
# celui qui agit ; au tour du joueur, celui que la souris SURVOLE (le panneau
# disparaît quand elle le quitte) — rien sinon.
func _ennemi_affiche() -> CtbCombattant:
	if _acteur_actif != null and not _acteur_actif.est_joueur() and _acteur_actif.est_vivant():
		return _acteur_actif
	if _ennemi_survole != null and _ennemi_survole.est_vivant():
		return _ennemi_survole
	return null

func _rafraichir_panel_ennemi() -> void:
	if _panneau_stats_ennemi == null:
		return
	var cb := _ennemi_affiche()
	if cb != null:
		_panneau_stats_ennemi.definir_combattant(cb, _palier_ennemi(cb))
	_appliquer_chrome()
	_repositionner_panel_stats()

# Recale la file d'initiative en HAUT-DROITE sur SA taille minimale COURANTE
# (`reset_size()`) — appelé à chaque changement de contenu (`_rafraichir_
# file`), jamais un ancrage posé une fois : un Control hors d'un Container
# grandit toujours vers le bas-droite quand son contenu grossit, jamais vers
# une ancre, un panneau ancré à droite avant l'arrivée des chips finirait
# hors écran au premier remplissage.
func _repositionner_panneau_file() -> void:
	if _panneau_file == null:
		return
	_panneau_file.reset_size()
	_panneau_file.position = Vector2(size.x - _panneau_file.size.x - 8.0, 6.0)
	# Pied : chevron centré sous la puce de tête, trait de la tête au bord
	# droit, compteur de tour sous le segment horizontal du trait.
	var largeur := _panneau_file.size.x
	_chevron_file.size = Vector2(20, 18)
	_chevron_file.position = Vector2((FILE_PUCE_TETE_PX - _chevron_file.size.x) * 0.5, 5.0)
	_ligne_file.position = Vector2(FILE_PUCE_TETE_PX - 4.0, 0.0)
	_ligne_file.size = Vector2(maxf(largeur - FILE_PUCE_TETE_PX - 2.0, 1.0), FILE_LIGNE_HAUTEUR_PX)
	_lbl_tour.reset_size()
	_lbl_tour.position = Vector2(FILE_PUCE_TETE_PX + 6.0, 8.0)

# ─── Scène de bataille : emplacements, socles, éclairage ─────

# Pied du `rang`-ième membre d'un camp (0 = le plus près du centre) : les
# emplacements du GIF ; au-delà de trois, on prolonge la ligne au même pas.
func _pied_emplacement(rang: int, camp_joueur: bool) -> Vector2:
	var table: Array[float] = EMPLACEMENTS_ALLIES if camp_joueur else EMPLACEMENTS_ENNEMIS
	var x: float
	if rang < table.size():
		x = table[rang]
	else:
		x = table[table.size() - 1] + (table[table.size() - 1] - table[table.size() - 2]) \
				* float(rang - table.size() + 1)
	return Vector2(_sol.size.x * x, _sol.size.y * PIEDS_Y_FRAC)

# Ordre de dessin = profondeur : plus un pied est BAS à l'écran, plus il passe
# devant. Ombres au fond, puis (sprite, carte) du plus loin au plus proche,
# zones de clic tout au-dessus. Les z_index ne sont pas utilisés : le duel
# remonte l'attaquant par `move_child` (voir _duel_*).
func _trier_profondeur() -> void:
	var tries: Array = _pieds.keys()
	tries.sort_custom(func(a: CtbCombattant, b: CtbCombattant) -> bool:
		return (_pieds[a] as Vector2).y < (_pieds[b] as Vector2).y)
	for cb: CtbCombattant in tries:
		var ombre: Node = _ombres.get(cb)
		if ombre != null:
			_sol.move_child(ombre, _sol.get_child_count() - 1)
	for cb: CtbCombattant in tries:
		var noeud := _noeud_bataille(cb)
		if noeud != null:
			_sol.move_child(noeud, _sol.get_child_count() - 1)
		var carte: Node = _cartes.get(cb)
		if carte != null:
			_sol.move_child(carte, _sol.get_child_count() - 1)
	for cb: CtbCombattant in tries:
		var zone: Node = _zones_cible.get(cb)
		if zone != null:
			_sol.move_child(zone, _sol.get_child_count() - 1)

# Place chaque combattant sur son emplacement (formation en ligne du GIF) et
# pose un socle nu sur les emplacements inoccupés.
func _placer_orbes() -> void:
	# `resized` peut tirer PENDANT add_child(_sol), avant la création des orbes.
	if _sol == null or _sol.size.x <= 0.0 or (_orbes.is_empty() and _sprites.is_empty()):
		return
	# Resize pendant un duel : les positions d'origine capturées par le tween
	# seraient obsolètes — on coupe net, chacun sera replacé juste dessous.
	_duel_interrompre()
	_pieds.clear()
	var socles_libres: Array[Vector2] = []
	for camp_joueur in [true, false]:
		var membres: Array[CtbCombattant] = []
		for cb in moteur.combattants:
			if cb.est_joueur() == camp_joueur:
				membres.append(cb)
		var nb_emplacements := (EMPLACEMENTS_ALLIES if camp_joueur else EMPLACEMENTS_ENNEMIS).size()
		for i in range(membres.size(), nb_emplacements):
			socles_libres.append(_pied_emplacement(i, camp_joueur))
		for i in membres.size():
			var pied := _pied_emplacement(i, camp_joueur)
			_pieds[membres[i]] = pied
			var noeud := _noeud_bataille(membres[i])
			if noeud != null:
				noeud.position = _pos_depuis_pied(membres[i], pied)
			var ombre: CombatOmbrePortee = _ombres.get(membres[i])
			if ombre != null:
				ombre.position = pied
			var zone: Control = _zones_cible.get(membres[i])
			if zone != null:
				# La zone épouse le CORPS RENDU du personnage (retour Rhend
				# 14/10/2026). Plancher = ancienne taille, pour l'EnergyBoule.
				var spr: SpriteSpinePersonnage = _sprites.get(membres[i])
				var zw := 96.0
				var zh := 116.0
				if spr != null:
					zw = maxf(zw, spr.largeur_rendue_px() * 1.1)
					zh = maxf(zh, spr.hauteur_rendue_px() * 1.1)
				zone.size = Vector2(zw, zh)
				zone.position = pied - Vector2(zone.size.x * 0.5, zone.size.y - 12.0)
			var carte: CarteCombattantCtb = _cartes.get(membres[i])
			if carte != null:
				carte.definir_position(pied, _sol.size.y * CARTE_DECALAGE_BAS_FRAC)
	# Socles des emplacements vides : l'ombre de Christophe, sans personnage.
	while _socles_vides.size() < socles_libres.size():
		var socle := CombatOmbrePortee.creer(SOCLE_VIDE_LARGEUR_PX)
		if socle == null:
			break
		_sol.add_child(socle)
		_sol.move_child(socle, 0)
		_socles_vides.append(socle)
	for k in _socles_vides.size():
		_socles_vides[k].visible = k < socles_libres.size()
		if k < socles_libres.size():
			_socles_vides[k].position = socles_libres[k]
	_trier_profondeur()
	_sol.queue_redraw()

# Chevrons ▼ au-dessus des cibles (GIF : cyan = ciblable par le joueur, rouge
# = visée par un ennemi) — l'état vient de `_chevrons`, posé par la phase.
func _dessiner_sol() -> void:
	if _sol.size.x <= 0.0:
		return
	# Anneau au sol du combattant dont c'est le tour (GIF : grande ellipse
	# cyan sous le héros, rouge sous l'ennemi) — absent de la scène nue.
	var a := _acteur_actif
	if a != null and a.est_vivant() and _pieds.has(a) \
			and _phase != Phase.INTRO and _phase != Phase.CINEMATIQUE:
		var c: Color = ANNEAU_ACTIF_ALLIE if a.est_joueur() else ANNEAU_ACTIF_ENNEMI
		var largeur := maxf(SOCLE_VIDE_LARGEUR_PX, _largeur_visuelle(a)) * ANNEAU_ACTIF_LARGEUR
		_sol.draw_set_transform(_pieds[a] as Vector2, 0.0, Vector2(1.0, ANNEAU_ACTIF_APLATI))
		_sol.draw_arc(Vector2.ZERO, largeur * 0.5, 0.0, TAU, 64, Color(c, 0.22), 9.0, true)
		_sol.draw_arc(Vector2.ZERO, largeur * 0.5, 0.0, TAU, 64, Color(c, 0.95), 3.5, true)
		_sol.draw_set_transform(Vector2.ZERO)
	for cb: CtbCombattant in _chevrons:
		if not cb.est_vivant() or not _pieds.has(cb):
			continue
		var pied: Vector2 = _pieds[cb]
		var pointe_y := pied.y - _hauteur_visuelle(cb) - 12.0
		# L'icône est livrée pointe en HAUT → retournée verticalement, pointe
		# posée juste au-dessus de la tête.
		_sol.draw_set_transform(Vector2(pied.x, pointe_y), 0.0, Vector2(1.0, -1.0))
		_sol.draw_texture_rect(CombatUiSkin.RETICULE,
				Rect2(Vector2(-CHEVRON_CIBLE_TAILLE.x * 0.5, 0.0), CHEVRON_CIBLE_TAILLE),
				false, _chevrons[cb])
		_sol.draw_set_transform(Vector2.ZERO)

# Un personnage mort disparaît de la scène (l'ellipse d'emplacement reste) ;
# un sprite Spine joue son animation Death et TIENT la pose (pas de fondu) —
# idempotent, couvre tous les chemins de mort (attaque, DoT).
# Pendant un duel, les DEUX acteurs gardent leur alpha : le coup fatal doit se
# JOUER à l'écran (glissement + tenue) — le fondu du vaincu est réappliqué à
# la fin du duel (tween.finished → _rafraichir_orbes).
func _rafraichir_orbes() -> void:
	for cb: CtbCombattant in _orbes:
		if (_duel_tween != null and cb in _duel_acteurs) or cb in _impacts_en_attente:
			continue
		(_orbes[cb] as EnergyBoule).modulate.a = 1.0 if cb.est_vivant() else 0.10
	for cb: CtbCombattant in _sprites:
		# Coup fatal pas encore porté à l'écran : la mort attend l'impact.
		if not cb.est_vivant() and not cb in _impacts_en_attente:
			(_sprites[cb] as SpriteSpinePersonnage).jouer_mort()

# ─── Boucle de combat (pull-based, asynchrone) ───────────────

func _boucle() -> void:
	await _intro()
	while not moteur.termine and is_inside_tree():
		if _tour_a_annoncer:
			_tour_a_annoncer = false
			_rafraichir_tout()
			await _annoncer_tour()
			if not is_inside_tree():
				return
		_rafraichir_tout()
		var c := moteur.activer_suivant()
		_rafraichir_tout()   # les ticks DÉBUT (Saignement) sont déjà passés
		if moteur.termine:
			break
		if c == null:
			await _pause(0.5)   # activation consommée (mort au tick DÉBUT)
			continue
		_marquer_actif(c)
		var action: Dictionary
		if c.est_joueur():
			_montrer_actions(true, c)
			await _action_choisie
			if not is_inside_tree():
				return
			_montrer_actions(false)
			action = _action_en_attente
		else:
			# GIF « Tour_Ennemis » : l'ennemi s'avance (anneau rouge, panneau),
			# un temps, puis sa cible est désignée et son action annoncée.
			await _pause(PAUSE_AVANT_ENNEMI_S)
			if not is_inside_tree():
				return
			action = moteur.action_auto(c)
		# Temps fort « / NOM / » (GIF) avant l'exécution, pour les DEUX camps.
		await _annoncer_action(c, action)
		if not is_inside_tree():
			return
		moteur.jouer(action)
		# Le duel (les deux camps, depuis le 11/11/2026) peut durer (animation
		# d'attaque + gel) : l'activation suivante attend sa fin (sondage : un
		# tween tué n'émet pas finished).
		while _duel_tween != null and _duel_tween.is_valid() and is_inside_tree():
			await get_tree().process_frame
		# Le coup doit avoir PORTÉ à l'écran avant de passer à la suite.
		while not _impacts_en_attente.is_empty() and is_inside_tree():
			await get_tree().process_frame
		# … et le GESTE être allé à son terme : sans cela les boutons du tour
		# suivant apparaissaient pendant qu'un ennemi finissait de frapper.
		while facteur_delais > 0.0 and Time.get_ticks_msec() < _fin_geste_ms \
				and is_inside_tree():
			await get_tree().process_frame
		if not is_inside_tree():
			return
		_marquer_actif(null)
		_entrer_phase(Phase.ENNEMI)   # entre deux activations : ni panneau ni barre
		_rafraichir_tout()
		await _pause(PAUSE_ENTRE_ACTIVATIONS_S)
	if is_inside_tree():
		await _outro()

# ─── Actions du joueur ───────────────────────────────────────

func _creer_bouton_action(cle: String, rappel: Callable) -> Button:
	var b := CombatUiSkin.bouton(Translations.T(cle), 16, TAILLE_BOUTON_ACTION)
	b.pressed.connect(rappel)
	b.visible = false
	_rangee_boutons.add_child(b)
	return b

func _boutons_action() -> Array[Button]:
	return [_btn_attaquer, _btn_defendre, _btn_objet, _btn_capacite, _btn_mod]

# Ouvre (on) ou ferme le choix d'action du joueur. `acteur` = le combattant
# dont c'est le tour (l'avatar par défaut) : les boutons l'encadrent.
func _montrer_actions(on: bool, acteur: CtbCombattant = null) -> void:
	_fermer_liste()
	_fermer_panneau_mod()
	_action_ciblee = {}
	_mettre_cibles_en_avant(false)
	for b in _boutons_action():
		b.visible = on
		_poser_surbrillance(b, false)
	if on:
		var joueur := acteur if acteur != null else moteur.avatar()
		# Objet : GRISÉ si l'inventaire de run est vide ou absent (ShowRoom,
		# sandbox sans run réelle) ; Capacité : grisé sans compétence non
		# offensive (même langage que l'inventaire vide).
		var inv: Array = inventaire_fournisseur.call() if inventaire_fournisseur.is_valid() else []
		_btn_objet.disabled = inv.is_empty()
		_btn_capacite.disabled = _entrees_capacite(joueur).is_empty()
		_disposer_actions(joueur)
		_entrer_phase(Phase.COMMANDE)
	else:
		_liens_actions.clear()
		if _rangee_boutons != null:
			_rangee_boutons.queue_redraw()

# Surbrillance d'un bouton (celui d'où part le sous-menu ouvert, GIF) : il
# garde son style « survol » (halo) tant que son menu est ouvert.
func _poser_surbrillance(b: Button, on: bool) -> void:
	b.add_theme_stylebox_override("normal",
			CombatUiSkin._style_bouton("survol" if on else "normal"))

# Place chaque bouton visible à SA place du GIF autour de l'acteur (table
# DISPOSITION_ACTIONS, en multiples de sa hauteur rendue) et calcule son trait.
# Un bouton qui sortirait de l'écran y est ramené (allié collé au bord).
func _disposer_actions(acteur: CtbCombattant) -> void:
	_liens_actions.clear()
	if _sol == null or _sol.size.x <= 0.0 or not _pieds.has(acteur):
		if _rangee_boutons != null:
			_rangee_boutons.queue_redraw()
		return
	var pied: Vector2 = _pieds[acteur]
	var h := ORBE_TAILLE.y
	var sprite: SpriteSpinePersonnage = _sprites.get(acteur)
	var ancres := {}
	if sprite != null:
		if sprite.hauteur_rendue_px() > 0.0:
			h = sprite.hauteur_rendue_px()
		ancres["attaquer"] = sprite.position_os(SpriteSpinePersonnage.OS_ANCRE_ATTAQUE)
		ancres["objet"] = sprite.position_os(SpriteSpinePersonnage.OS_ANCRE_OBJET)
	var par_cle := {"attaquer": _btn_attaquer, "defendre": _btn_defendre,
			"objet": _btn_objet, "capacite": _btn_capacite, "mod": _btn_mod}
	for cle: String in DISPOSITION_ACTIONS:
		var b: Button = par_cle[cle]
		if not b.visible:
			continue
		var places: Array = DISPOSITION_ACTIONS[cle]
		b.size = TAILLE_BOUTON_ACTION
		var centre := pied + (places[0] as Vector2) * h
		centre.x = clampf(centre.x, ACTIONS_MARGE_ECRAN_PX + b.size.x * 0.5,
				_sol.size.x - ACTIONS_MARGE_ECRAN_PX - b.size.x * 0.5)
		b.position = centre - b.size * 0.5
		var arrivee: Vector2 = ancres.get(cle, Vector2.ZERO)
		if arrivee == Vector2.ZERO:
			arrivee = pied + (places[1] as Vector2) * h
		# Trait du GIF : souligne le bouton depuis son bord EXTÉRIEUR, déborde
		# un peu côté héros, puis part en diagonale vers le corps.
		var vers_heros := signf(arrivee.x - centre.x)
		if vers_heros == 0.0:
			vers_heros = 1.0
		var y := b.position.y + b.size.y + LIEN_SOUS_BOUTON_PX
		var depart := Vector2(centre.x - vers_heros * b.size.x * 0.5, y)
		var coude := Vector2(centre.x + vers_heros * (b.size.x * 0.5 + LIEN_DEBORD_PX), y)
		_liens_actions.append({"depart": depart, "coude": coude, "arrivee": arrivee,
				"bouton": b})
	if _rangee_boutons != null:
		_rangee_boutons.queue_redraw()

func _dessiner_liens_actions() -> void:
	if _rangee_boutons == null or _liens_actions.is_empty():
		return
	var couleur := CombatUiSkin.couleur_lien()
	for lien: Dictionary in _liens_actions:
		var b: Control = lien.get("bouton")
		if b != null and is_instance_valid(b) and not b.visible:
			continue   # bouton masqué (sous-menu ou panneau MOD ouvert) : son trait aussi
		var depart: Vector2 = lien["depart"]
		var coude: Vector2 = lien["coude"]
		var arrivee: Vector2 = lien["arrivee"]
		_rangee_boutons.draw_line(depart, coude, couleur, LIEN_EPAISSEUR_PX, true)
		_rangee_boutons.draw_line(coude, arrivee, couleur, LIEN_EPAISSEUR_PX, true)
		_rangee_boutons.draw_arc(arrivee, LIEN_RAYON_NOEUD_PX, 0.0, TAU, 16, couleur,
				LIEN_EPAISSEUR_PX, true)

# Garde commune des boutons : une activation joueur doit être ouverte (un
# press programmatique hors tour ne fait rien).
func _tour_joueur_ouvert() -> bool:
	return _btn_attaquer.visible or (_liste_bouton != null and _liste_bouton.visible) \
			or _btn_mod.visible

# ─── Sous-menus (GIF : « < / ATTACK / ») ─────────────────────

func _sur_attaquer() -> void:
	if _tour_joueur_ouvert():
		_ouvrir_liste(_btn_attaquer, Translations.T("ctb.attaquer"),
				_entrees_attaque(_acteur_ou_avatar()))

func _sur_capacite() -> void:
	if _tour_joueur_ouvert() and not _btn_capacite.disabled:
		_ouvrir_liste(_btn_capacite, Translations.T("ctb.capacite"),
				_entrees_capacite(_acteur_ou_avatar()))

func _sur_objet() -> void:
	if _tour_joueur_ouvert() and not _btn_objet.disabled:
		_ouvrir_liste(_btn_objet, Translations.T("ctb.objet"), _entrees_objet())

# Block (GIF) = Défendre : pas de sous-menu, l'action part tout de suite.
func _sur_defendre() -> void:
	if _tour_joueur_ouvert():
		_valider_action({"type": Enums.ActionCtb.DEFENDRE})

func _acteur_ou_avatar() -> CtbCombattant:
	return _acteur_actif if _acteur_actif != null and _acteur_actif.est_joueur() \
			else moteur.avatar()

# Attaque : l'attaque de base, puis les compétences OFFENSIVES du combattant.
func _entrees_attaque(cb: CtbCombattant) -> Array:
	var atk := cb.stat_finale("atk")
	var entrees: Array = [{
		"nom": Translations.T("ctb.attaque_base"),
		"info": "%s : %d" % [Translations.T("ctb.stats.dmg"), int(roundf(atk))],
		"desc": Translations.T("ctb.attaque_base_desc"),
		"jauge": Translations.T("ctb.liste.pret"),
		"points": 0, "pleins": 0, "dispo": true,
		"donnee": {"type": Enums.ActionCtb.ATTAQUER},
	}]
	for comp: CompetenceCtbData in cb.data.competences:
		if comp.effet != Enums.EffetCompetence.ATTAQUE_MULT:
			continue
		var info := "%s : %d   %s : %d" % [Translations.T("ctb.stats.dmg"),
				int(roundf(atk * comp.valeur)), Translations.T("ctb.liste.recharge"), comp.cooldown]
		if comp.crit_garanti:
			info += "   " + Translations.T("ctb.liste.crit_garanti")
		entrees.append(_entree_competence(cb, comp, info))
	return entrees

# Capacité : les compétences NON offensives (soins…).
func _entrees_capacite(cb: CtbCombattant) -> Array:
	var entrees: Array = []
	if cb == null:
		return entrees
	for comp: CompetenceCtbData in cb.data.competences:
		if comp.effet == Enums.EffetCompetence.ATTAQUE_MULT:
			continue
		var info := "%s : %d %%   %s : %d" % [Translations.T("ctb.liste.soin"),
				int(roundf(comp.valeur * 100.0)), Translations.T("ctb.liste.recharge"), comp.cooldown]
		entrees.append(_entree_competence(cb, comp, info))
	return entrees

func _entree_competence(cb: CtbCombattant, comp: CompetenceCtbData, info: String) -> Dictionary:
	var pret := cb.competence_prete(comp)
	var restant := cb.cooldown_restant(comp)
	var points := mini(comp.cooldown, 3)
	return {
		"nom": Translations.resource_name(comp, comp.id),
		"info": info,
		"desc": comp.lore_en if GameSettings.language == "en" and comp.lore_en != "" else comp.lore_fr,
		"jauge": Translations.T("ctb.liste.pret") if pret
				else Translations.T("ctb.liste.dans") % restant,
		"points": points,
		"pleins": points if pret else clampi(points - restant, 0, points),
		"dispo": pret,
		"donnee": {"type": Enums.ActionCtb.COMPETENCE, "competence": comp},
	}

# Objet : l'inventaire de run, doublons regroupés « ×n ».
func _entrees_objet() -> Array:
	var inv: Array = inventaire_fournisseur.call() if inventaire_fournisseur.is_valid() else []
	var groupes: Dictionary = {}   # id → {"objet": ConsommableData, "n": int}
	var ordre: Array[String] = []
	for o: ConsommableData in inv:
		if not groupes.has(o.id):
			groupes[o.id] = {"objet": o, "n": 0}
			ordre.append(o.id)
		groupes[o.id]["n"] += 1
	var entrees: Array = []
	for id in ordre:
		var objet := groupes[id]["objet"] as ConsommableData
		entrees.append({
			"nom": Translations.resource_name(objet, objet.id),
			"info": "", "desc": "",
			"jauge": "×%d" % int(groupes[id]["n"]),
			"points": 0, "pleins": 0, "dispo": true,
			"donnee": {"type": Enums.ActionCtb.OBJET, "objet": objet},
		})
	return entrees

# Le sous-menu remplace le panneau héros ; seul le bouton qui l'a ouvert reste
# (en surbrillance) ; tout le monde sauf l'acteur passe dans l'ombre (GIF).
func _ouvrir_liste(bouton: Button, titre: String, entrees: Array) -> void:
	_fermer_liste()
	_fermer_panneau_mod()
	_action_ciblee = {}
	_mettre_cibles_en_avant(false)
	for b in _boutons_action():
		b.visible = b == bouton
	_poser_surbrillance(bouton, true)
	_liste_bouton = bouton
	_rangee_boutons.queue_redraw()
	_liste = CombatPanneauListe.creer(titre, entrees)
	_liste.retour.connect(_sur_liste_retour)
	_liste.survol.connect(_sur_liste_survol)
	_liste.choisi.connect(_sur_liste_choisi)
	add_child(_liste)
	move_child(_liste, _panneau_stats.get_index() + 1)
	_repositionner_panel_stats()
	AudioManager.play_sfx("ui_select", -10.0)
	_entrer_phase(Phase.MENU)

func _fermer_liste() -> void:
	if is_instance_valid(_liste):
		_liste.queue_free()
	_liste = null
	if _liste_bouton != null:
		_poser_surbrillance(_liste_bouton, false)
	_liste_bouton = null

# « < » : retour à l'éventail complet.
func _sur_liste_retour() -> void:
	_montrer_actions(true, _acteur_ou_avatar())

# Survol d'une entrée (GIF : survoler « Shoot » éclaire les cibles
# possibles) — aperçu du ciblage tant que rien n'est encore choisi.
func _sur_liste_survol(e: Dictionary) -> void:
	if not _action_ciblee.is_empty():
		return
	if not e.is_empty() and _action_demande_cible(e.get("donnee", {})):
		_entrer_phase(Phase.CIBLAGE)
	else:
		_entrer_phase(Phase.MENU)

func _sur_liste_choisi(e: Dictionary) -> void:
	var action: Dictionary = (e.get("donnee", {}) as Dictionary).duplicate()
	if not _action_demande_cible(action):
		_valider_action(action)
		return
	var vivants := _ennemis_vivants()
	if vivants.size() <= 1:
		action["cible"] = vivants[0] if vivants.size() == 1 else null
		_valider_action(action)
		return
	_action_ciblee = action
	_mettre_cibles_en_avant(true)
	_entrer_phase(Phase.CIBLAGE)

func _action_demande_cible(action: Dictionary) -> bool:
	match int(action.get("type", -1)):
		Enums.ActionCtb.ATTAQUER:
			return true
		Enums.ActionCtb.COMPETENCE:
			return (action["competence"] as CompetenceCtbData).cible_requise()
		Enums.ActionCtb.OBJET:
			return (action["objet"] as ConsommableData).cible_requise()
	return false

# ─── MOD et pause ────────────────────────────────────────────

# Bouton MOD : ouvre/ferme le panneau de choix (GIF « Modul », au style du
# panneau Héros du QG). Pendant qu'il est ouvert, seul MOD reste à l'écran.
func _sur_mod() -> void:
	if not _btn_mod.visible:
		return
	if is_instance_valid(_panneau_mod):
		_fermer_panneau_mod()
		return
	_fermer_liste()
	_action_ciblee = {}
	_mettre_cibles_en_avant(false)
	for b in _boutons_action():
		b.visible = b == _btn_mod
	_poser_surbrillance(_btn_mod, true)
	_rangee_boutons.queue_redraw()
	_panneau_mod = CombatPanneauMod.new()
	_panneau_mod.mod_choisi.connect(func(_m: ModData) -> void: _rafraichir_tout())
	_panneau_mod.ferme.connect(_sur_panneau_mod_ferme)
	add_child(_panneau_mod)
	# Sous les FX, le voile et la pause ; au-dessus des boutons d'action.
	move_child(_panneau_mod, _rangee_boutons.get_index() + 1)

func _fermer_panneau_mod() -> void:
	if is_instance_valid(_panneau_mod):
		_panneau_mod.fermer()

func _sur_panneau_mod_ferme() -> void:
	_panneau_mod = null
	_poser_surbrillance(_btn_mod, false)
	# Toujours au tour du joueur : l'éventail complet revient.
	if _btn_mod.visible:
		_montrer_actions(true, _acteur_ou_avatar())

# Pause ouverte/fermée : l'horloge de fin de geste (`_fin_geste_ms`, en temps
# RÉEL) est décalée de la durée de la pause — sinon la boucle croirait le geste
# fini alors que l'animation, elle, était figée.
func _sur_pause(ouvert: bool) -> void:
	if ouvert:
		_pause_debut_ms = Time.get_ticks_msec()
	elif _fin_geste_ms > 0:
		_fin_geste_ms += Time.get_ticks_msec() - _pause_debut_ms

# ─── Ciblage ─────────────────────────────────────────────────

# Clic sur un ennemi : valide l'action qui attend sa cible (rien sinon —
# retour Rhend 14/10/2026 : seul le mode ciblage valide).
func _sur_cible_cliquee(cible: CtbCombattant) -> void:
	if not _ciblage_actif or _action_ciblee.is_empty() or not cible.est_vivant():
		return
	_ennemi_inspecte = cible   # tenu pendant la résolution du coup
	var action := _action_ciblee.duplicate()
	action["cible"] = cible
	_valider_action(action)

func _valider_action(action: Dictionary) -> void:
	_ennemi_survole = null
	AudioManager.play_sfx("ui_select", -8.0)
	# Objet : l'inventaire (chez l'appelant) est décrémenté AU MOMENT où
	# l'action est validée — le moteur reste agnostique.
	if int(action.get("type", -1)) == Enums.ActionCtb.OBJET \
			and sur_objet_utilise.is_valid():
		sur_objet_utilise.call(action["objet"])
	_action_ciblee = {}
	_action_en_attente = action
	_action_choisie.emit()

func _mettre_cibles_en_avant(on: bool) -> void:
	_ciblage_actif = on
	# Zones de clic de la scène : STOP seulement en mode ciblage ; hors
	# ciblage elles restent PASS (le survol montre le panneau ennemi, le clic
	# est ignoré par `_sur_cible_cliquee`).
	for cb: CtbCombattant in _zones_cible:
		(_zones_cible[cb] as Control).mouse_filter = Control.MOUSE_FILTER_STOP \
				if on and cb.est_vivant() else (Control.MOUSE_FILTER_PASS \
				if cb.est_vivant() else Control.MOUSE_FILTER_IGNORE)
	if not on:
		_cible_survolee = null
	if _sol != null:
		_sol.queue_redraw()

func _sur_zone_input(ev: InputEvent, cb: CtbCombattant) -> void:
	if ev is InputEventMouseButton and ev.button_index == MOUSE_BUTTON_LEFT and ev.pressed:
		_sur_cible_cliquee(cb)

# Survol d'un ennemi : son panneau (bas-droite) s'affiche TANT QU'IL EST SOUS
# la souris (GIF), et en ciblage il prend la teinte cyan.
func _sur_zone_survol(cb: CtbCombattant, actif: bool) -> void:
	if actif:
		_ennemi_survole = cb
		_cible_survolee = cb
	else:
		if _ennemi_survole == cb:
			_ennemi_survole = null
		if _cible_survolee == cb:
			_cible_survolee = null
	_rafraichir_panel_ennemi()
	if _phase == Phase.CIBLAGE:
		_entrer_phase(Phase.CIBLAGE)

# ─── Phases du tour : chrome, barres, éclairage (GIF) ────────

func _entrer_phase(p: Phase) -> void:
	_phase = p
	_appliquer_chrome()
	_appliquer_barres()
	# La cinématique pose ses PROPRES teintes (fantômes) : relancer ici un
	# fondu d'éclairage l'écraserait (il dure plus longtemps que l'entrée).
	if p != Phase.CINEMATIQUE:
		_calculer_lumieres()
		_appliquer_lumieres()
	if _sol != null:
		_sol.queue_redraw()

# Montre/masque un élément de chrome avec un fondu court (instantané sans
# délais — tests).
func _montrer(n: CanvasItem, on: bool) -> void:
	if n == null or not is_instance_valid(n):
		return
	var t: Tween = _tweens_chrome.get(n)
	if t != null and t.is_valid():
		t.kill()
	if facteur_delais <= 0.0 or not is_inside_tree():
		n.visible = on
		n.modulate.a = 1.0 if on else 0.0
		return
	if on:
		if not n.visible:
			n.modulate.a = 0.0
		n.visible = true
	elif not n.visible:
		return
	t = create_tween()
	t.tween_property(n, "modulate:a", 1.0 if on else 0.0, DUREE_CHROME_S)
	if not on:
		t.tween_callback(func() -> void: n.visible = false)
	_tweens_chrome[n] = t

# Chrome visible selon la phase (GIF) : rien pendant le splash, le bandeau de
# tour et la cinématique ; panneau héros au choix du joueur, remplacé par le
# sous-menu ; panneau ennemi au survol ou au tour ennemi ; bandeau « / NOM / »
# à l'exécution.
func _appliquer_chrome() -> void:
	if _panneau_stats == null:
		return
	var p := _phase
	var scene_nue := p == Phase.INTRO or p == Phase.CINEMATIQUE
	for n: CanvasItem in [_panneau_file, _jauge_menace]:
		_montrer(n, not scene_nue)
	if _menu_pause != null:
		_menu_pause.montrer_bouton(not scene_nue)
		_menu_pause.modulate.a = 0.45 if p == Phase.EXECUTION else 1.0
	_montrer(_panneau_stats, p == Phase.COMMANDE)
	_montrer(_liste, p == Phase.MENU or p == Phase.CIBLAGE)
	var ennemi := _ennemi_affiche()
	_montrer(_panneau_stats_ennemi, ennemi != null and (p == Phase.ENNEMI
			or p == Phase.COMMANDE or p == Phase.MENU or p == Phase.CIBLAGE))
	_montrer(_bandeau_action, p == Phase.EXECUTION)

# Barres de PV sous les pieds (GIF) : toutes pendant le choix du joueur ;
# celles de l'acteur et de sa cible quand l'action du JOUEUR part ; aucune au
# tour ennemi ni pendant la cinématique.
func _appliquer_barres() -> void:
	for cb: CtbCombattant in _cartes:
		var on := false
		match _phase:
			Phase.COMMANDE, Phase.MENU, Phase.CIBLAGE:
				on = true
			Phase.EXECUTION:
				on = _acteur_actif != null and _acteur_actif.est_joueur() \
						and (cb == _acteur_actif or cb == _cible_execution)
		(_cartes[cb] as CarteCombattantCtb).montrer_barre(on)

# Barre de la CIBLE d'un coup ou d'un soin (hors cinématique) : elle montre la
# part de PV emportée.
func _montrer_barre_de(cb: CtbCombattant) -> void:
	var carte: CarteCombattantCtb = _cartes.get(cb)
	if carte != null and _phase != Phase.CINEMATIQUE:
		carte.montrer_barre(true)

# Éclairage de chaque combattant selon la phase (voir Lumiere) + chevrons.
func _calculer_lumieres() -> void:
	_lumieres.clear()
	_chevrons.clear()
	var acteur := _acteur_actif
	for cb: CtbCombattant in moteur.combattants:
		var l := Lumiere.NORMALE
		match _phase:
			Phase.MENU:
				l = Lumiere.NORMALE if cb == acteur else Lumiere.SOMBRE
			Phase.CIBLAGE:
				if cb == acteur:
					l = Lumiere.NORMALE
				elif not cb.est_joueur() and cb.est_vivant():
					l = Lumiere.CIBLE_ALLIEE if cb == _cible_survolee else Lumiere.NORMALE
					_chevrons[cb] = CHEVRON_CIBLE_ALLIE
				else:
					l = Lumiere.SOMBRE
			Phase.EXECUTION:
				if cb == acteur:
					l = Lumiere.NORMALE
				elif cb == _cible_execution:
					var par_ennemi := acteur != null and not acteur.est_joueur()
					l = Lumiere.CIBLE_ENNEMIE if par_ennemi else Lumiere.NORMALE
					if par_ennemi:
						_chevrons[cb] = CHEVRON_CIBLE_ENNEMI
				else:
					l = Lumiere.SOMBRE
		_lumieres[cb] = l

# Pose la teinte de chaque personnage (fondu court ; `instantane` après une
# reconstruction). La cinématique gère ses propres teintes (fantômes) : rien
# ici tant qu'elle joue.
func _appliquer_lumieres(instantane := false) -> void:
	if not _duel_masques.is_empty():
		return
	for cb: CtbCombattant in moteur.combattants:
		var n := _noeud_bataille(cb)
		if n == null or not cb.est_vivant():
			continue
		var c: Color = TEINTES_LUMIERE[_lumieres.get(cb, Lumiere.NORMALE)]
		c.a = n.modulate.a
		if instantane or facteur_delais <= 0.0 or not is_inside_tree():
			n.modulate = c
		else:
			create_tween().tween_property(n, "modulate", c, DUREE_LUMIERE_S)

# Bandeau « / NOM / » de l'action qui part (GIF : bas-gauche cyan pour le
# joueur, bas-droite rouge pour l'ennemi), au chrome des panneaux de camp.
func _poser_bandeau_action(acteur: CtbCombattant, nom: String) -> void:
	if is_instance_valid(_bandeau_action):
		_bandeau_action.queue_free()
	var joueur := acteur.est_joueur()
	var p := PanelContainer.new()
	p.mouse_filter = Control.MOUSE_FILTER_IGNORE
	p.add_theme_stylebox_override("panel", CombatUiSkin.style_panneau_carte(joueur, true))
	p.size = BANDEAU_ACTION_TAILLE
	p.position = Vector2(0.0 if joueur else size.x - BANDEAU_ACTION_TAILLE.x,
			size.y - BANDEAU_ACTION_TAILLE.y - BANDEAU_ACTION_BAS_PX)
	var lbl := ExpeStyle.label_mono("/ %s /" % nom.to_upper(), BANDEAU_ACTION_POLICE,
			CombatUiSkin.couleur_lien().lightened(0.2) if joueur
			else UIColors.COMBAT_ACCENT_ENNEMI.lightened(0.15))
	lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	p.add_child(lbl)
	p.visible = false
	add_child(p)
	move_child(p, _rangee_boutons.get_index())
	_bandeau_action = p

func _nom_action(action: Dictionary) -> String:
	match int(action.get("type", -1)):
		Enums.ActionCtb.DEFENDRE:
			return Translations.T("ctb.defendre")
		Enums.ActionCtb.COMPETENCE:
			var comp := action["competence"] as CompetenceCtbData
			return Translations.resource_name(comp, comp.id)
		Enums.ActionCtb.OBJET:
			var objet := action["objet"] as ConsommableData
			return Translations.resource_name(objet, objet.id)
	return Translations.T("ctb.attaque_base")

# Temps fort entre le choix d'une action et son exécution (GIF : « / SHOOT / »,
# « / REPAIR / ») : bandeau, acteur et cible seuls éclairés, chevron rouge
# sur la cible d'un ennemi. Sans délais (tests) : passage immédiat.
func _annoncer_action(acteur: CtbCombattant, action: Dictionary) -> void:
	var cible: CtbCombattant = action.get("cible")
	_cible_execution = cible
	_poser_bandeau_action(acteur, _nom_action(action))
	_entrer_phase(Phase.EXECUTION)
	await _pause(DUREE_ANNONCE_ACTION_S)

func _ennemis_vivants() -> Array[CtbCombattant]:
	var out: Array[CtbCombattant] = []
	for cb in moteur.combattants:
		if not cb.est_joueur() and cb.est_vivant():
			out.append(cb)
	return out

# ─── Affichage ───────────────────────────────────────────────

func _rafraichir_tout() -> void:
	for cb: CtbCombattant in _cartes:
		(_cartes[cb] as CarteCombattantCtb).rafraichir()
	if _panneau_stats != null:
		_panneau_stats.rafraichir()
	_rafraichir_panel_ennemi()
	_rafraichir_file()
	_rafraichir_orbes()

# File d'initiative compacte : rangée HORIZONTALE de puces carrées façon
# portraits (chantier UI_Concept2 — remplace la colonne de noms en toutes
# lettres). Portrait RÉEL si `_portrait_pour(cb)` en trouve un (livraison
# « Turn_Icone_Ennemis », 16/09/2026 — FlameBot/WorkBot, 5 paliers chacun ;
# le héros n'a pas encore le sien), sinon repli sur l'initiale du nom. Ordre
# des N_FILE prochaines activations, recalculé après chaque action.
func _rafraichir_file() -> void:
	UIHelpers.clear_children_now(_file_box)
	var predits := _ordre_file()
	var surligne: CtbCombattant = _ennemi_affiche()   # ennemi qui joue ou survolé : ses puces prennent le halo
	for i in predits.size():
		var cb: CtbCombattant = predits[i]
		var chip := PanelContainer.new()
		var cote := FILE_PUCE_TETE_PX if i == 0 else FILE_PUCE_PX
		chip.custom_minimum_size = Vector2(cote, cote)
		chip.size_flags_vertical = Control.SIZE_SHRINK_END   # toutes posées sur le trait
		chip.mouse_filter = Control.MOUSE_FILTER_IGNORE
		# Cadre RÉEL de Christophe (Turn_back/Border), halo (Aura) sur la TÊTE
		# de file et sur les puces de l'ennemi surligné en scène — avec deux
		# WorkBot identiques, c'est le seul moyen de savoir lequel joue quand.
		var en_avant: bool = i == 0 or cb == surligne
		chip.add_theme_stylebox_override("panel",
				CombatUiSkin.style_chip_tour(cb.est_joueur(), en_avant))
		# Plus une activation est lointaine, plus sa puce s'estompe.
		if not en_avant and predits.size() > 2:
			chip.modulate.a = lerpf(1.0, FILE_ALPHA_QUEUE, float(i - 1) / float(predits.size() - 2))
		var portrait := _portrait_pour(cb)
		if portrait != null:
			var tr := TextureRect.new()
			tr.texture = portrait
			tr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
			tr.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
			tr.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
			tr.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
			chip.add_child(tr)
			var lisere := Panel.new()
			lisere.mouse_filter = Control.MOUSE_FILTER_IGNORE
			lisere.add_theme_stylebox_override("panel",
					CombatUiSkin.style_bordure_tour(cb.est_joueur()))
			chip.add_child(lisere)
		else:
			var initiale := CarteCombattantCtb.nom_ui(cb.data).left(1).to_upper()
			var lbl := ExpeStyle.label_mono(initiale, 22 if i == 0 else 17,
					ExpeStyle.accent_camp(cb.est_joueur()).lightened(0.35))
			lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
			lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
			lbl.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
			chip.add_child(lbl)
		_file_box.add_child(chip)
	if _lbl_tour != null:
		_lbl_tour.text = Translations.T("ctb.tour_compteur") % moteur.tour
	_repositionner_panneau_file()

# Ordre affiché par la file : le combattant QUI JOUE en tête (s'il y en a un),
# puis les prochaines activations prédites par le moteur — N_FILE puces en tout.
func _ordre_file() -> Array[CtbCombattant]:
	if _acteur_actif == null or not _acteur_actif.est_vivant():
		return moteur.prevoir_ordre(N_FILE)
	var ordre: Array[CtbCombattant] = [_acteur_actif]
	ordre.append_array(moteur.prevoir_ordre(N_FILE - 1))
	return ordre

func _marquer_actif(c: CtbCombattant) -> void:
	_acteur_actif = c
	_cible_execution = null
	if is_instance_valid(_bandeau_action):
		_bandeau_action.queue_free()
	_bandeau_action = null
	_rafraichir_file()   # la tête de file suit le combattant qui joue
	if c != null and c.est_joueur():
		# Allié actif : son panneau (bas-gauche) le suit.
		_entite_alliee_selectionnee = c
		if _panneau_stats != null:
			_panneau_stats.definir_combattant(c)
	elif c != null:
		_ennemi_inspecte = c
		_ennemi_survole = null
	# Anneau au sol du combattant dont c'est le tour (GIF : cyan pour un allié,
	# rouge pour un ennemi) ; l'ennemi actif fait un PAS EN AVANT (agrandi).
	for cb: CtbCombattant in _ombres:
		(_ombres[cb] as CombatOmbrePortee).definir_actif(cb == c,
				ANNEAU_ACTIF_ALLIE if cb.est_joueur() else ANNEAU_ACTIF_ENNEMI)
	for cb: CtbCombattant in moteur.combattants:
		var n := _noeud_bataille(cb)
		if n == null or not _echelles_base.has(cb):
			continue
		var base: Vector2 = _echelles_base[cb]
		var cible_echelle := base * (ACTIF_ENNEMI_ECHELLE
				if cb == c and not cb.est_joueur() else 1.0)
		if facteur_delais <= 0.0 or not is_inside_tree():
			n.scale = cible_echelle
		else:
			create_tween().tween_property(n, "scale", cible_echelle, DUREE_PAS_ACTIF_S) \
					.set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	if c != null and not c.est_joueur():
		_entrer_phase(Phase.ENNEMI)
	else:
		_rafraichir_panel_ennemi()
	if _sol != null:
		_sol.queue_redraw()   # anneau au sol du nouvel acteur

# ─── Retours visuels (signal structuré du moteur) ────────────

# Nœud de scène d'un combattant : sprite Spine s'il existe, sinon son orbe.
func _noeud_bataille(cb: CtbCombattant) -> CanvasItem:
	if _sprites.has(cb):
		return _sprites[cb]
	return _orbes.get(cb)

# Position du nœud pour poser ses PIEDS sur `pied` (le sprite Spine a son
# origine aux pieds ; l'orbe est un Control ancré en haut-gauche).
func _pos_depuis_pied(cb: CtbCombattant, pied: Vector2) -> Vector2:
	if _sprites.has(cb):
		return pied
	return pied - Vector2(ORBE_TAILLE.x * 0.5, ORBE_TAILLE.y - 10.0)

# Coupe net un duel en cours : chacun regagne instantanément son
# emplacement, la scène redevient nette — un nouveau duel repart de zéro.
func _duel_interrompre() -> void:
	if _duel_tween != null and _duel_tween.is_valid():
		_duel_tween.kill()
	_duel_tween = null
	for paire: Array in _duel_restaure:
		(paire[0] as CanvasItem).position = paire[1]
	_duel_restaure.clear()
	_duel_restaurer_ordre()
	_duel_ambiance_couper()
	if _couche_scene != null:
		DuelZoomFx.poser_echelle(Vector2.ONE, _couche_scene)
	if not _duel_acteurs.is_empty():
		_duel_acteurs = []
		_rafraichir_orbes()   # réapplique le fondu différé d'un vaincu du duel

# Zoom-DUEL (attaque du joueur seulement — recette dans `DuelZoomFx`) :
# glissement simultané des deux personnages vers le centre + punch-in de la
# scène, tenue le temps du coup, puis retour aux emplacements. Crit = zoom
# plus marqué.
# `converger` = false (TIR) : personne ne bouge — charger l'adversaire
# contredirait le geste — mais le punch-in reste, recentré sur la CIBLE :
# c'est là que le coup arrive, et c'est ce qu'il faut regarder.
func _duel_attaque(att: CtbCombattant, cible: CtbCombattant, crit: bool,
		converger: bool = true, avance_s: float = 0.0) -> bool:
	if facteur_delais <= 0.0 or _couche_scene == null or _sol == null:
		return false   # tests headless : aucun délai, aucun tween
	if not _pieds.has(att) or not _pieds.has(cible):
		return false
	_duel_interrompre()
	var noeud_att := _noeud_bataille(att)
	var noeud_cib := _noeud_bataille(cible)
	if noeud_att == null or noeud_cib == null:
		return false
	var centre := Vector2(_sol.size.x * 0.5, _sol.size.y * PIEDS_Y_FRAC)
	# Point regardé : le centre de l'écran en mêlée (les deux corps y viennent),
	# le MILIEU du couple tireur/cible en tir — personne ne bouge, et pivoter
	# sur la seule cible pousserait le tireur hors cadre quand elle est loin.
	var foyer: Vector2 = centre if converger \
			else ((_pieds[att] as Vector2) + (_pieds[cible] as Vector2)) * 0.5
	# Chacun reste de SON côté : le camp joueur à gauche, l'adverse à droite —
	# que ce soit l'un ou l'autre qui attaque (personne ne se retourne).
	var cote_att := -1.0 if att.est_joueur() else 1.0
	var pos_att := _pos_depuis_pied(att,
			centre + Vector2(cote_att * DuelZoomFx.ECART_PX * 0.5, 0.0))
	var pos_cib := _pos_depuis_pied(cible,
			centre + Vector2(-cote_att * DuelZoomFx.ECART_PX * 0.5, 0.0))
	# Rien à restaurer sans convergence : les positions ne sont pas touchées.
	_duel_restaure = [[noeud_att, noeud_att.position], [noeud_cib, noeud_cib.position]] \
			if converger else []
	# L'ATTAQUANT doit se dessiner PAR-DESSUS sa cible : son arme déborde de
	# son propre corps pendant le geste, et l'ordre d'ajout à `_sol` (joueur
	# ajouté avant les ennemis, cf. `_construire`) le mettait sinon TOUJOURS
	# derrière l'adversaire dès que la convergence les rapproche au centre —
	# le coup d'épée du héros disparaissait derrière l'ennemi (retour Rhend).
	if converger:
		_duel_ordre_restaure = [noeud_att, noeud_att.get_index()]
		_sol.move_child(noeud_att, _sol.get_child_count() - 1)
	_duel_acteurs = [att, cible]
	# Tenue DYNAMIQUE : la caméra zoome en DUREE_IN, l'animation d'attaque joue
	# le reste, puis sa DERNIÈRE IMAGE (épée au sol) est tenue TENUE secondes ;
	# le dézoom démarre alors et c'est à ce moment seulement que Relic repasse en Idle.
	var spr_att: SpriteSpinePersonnage = _sprites.get(att)
	var attente := 0.0
	if spr_att != null:
		# `avance_s` : le geste ne part qu'après ce délai (son élan chevauche la
		# fin de l'approche) — la tenue l'attend.
		attente = maxf(0.0, avance_s + spr_att.duree_attaque(not converger)
				- DuelZoomFx.DUREE_IN * facteur_delais)
	_duel_ambiance_jouer(att, cible, attente)
	_duel_att_tenu = spr_att   # relâché au dézoom (`_duel_relacher`)
	_duel_tween = DuelZoomFx.jouer(_couche_scene, foyer, noeud_att, pos_att, noeud_cib, pos_cib,
			crit, converger, facteur_delais, _duel_fin,
			attente + DuelZoomFx.TENUE * facteur_delais)
	return _duel_tween != null

# Fin du duel : ordre de dessin, positions et fondu du vaincu (différé
# jusque-là) reviennent à la normale.
func _duel_fin() -> void:
	_duel_restaure.clear()
	_duel_restaurer_ordre()
	_duel_tween = null
	_duel_acteurs = []
	_rafraichir_orbes()

# Ambiance du duel = la CINÉMATIQUE du coup (GIF « Tour_Allier », image 7 —
# supersède l'effacement des non-acteurs du 14/10/2026) : tout le chrome
# disparaît (phase CINEMATIQUE), des bandes noires entrent en haut et en bas,
# les non-acteurs deviennent des FANTÔMES rouges translucides (leurs ombres et
# toutes les barres s'effacent), la brume de bordure assombrit le décor. Même
# chronologie que `DuelZoomFx` (entrée, tenue, sortie) — mêmes constantes.
func _duel_ambiance_jouer(att: CtbCombattant, cible: CtbCombattant,
		attente_s: float) -> void:
	_duel_ambiance_couper()
	var f := facteur_delais
	_phase_avant_cine = _phase
	_entrer_phase(Phase.CINEMATIQUE)
	var fantomes: Array[CanvasItem] = []
	for cb: CtbCombattant in moteur.combattants:
		var carte: CanvasItem = _cartes.get(cb)
		if carte != null:
			_duel_masques.append(carte)
		if cb == att or cb == cible or not cb.est_vivant():
			continue
		var noeud := _noeud_bataille(cb)
		if noeud != null:
			fantomes.append(noeud)
		var ombre: CanvasItem = _ombres.get(cb)
		if ombre != null:
			_duel_masques.append(ombre)
	_duel_fantomes = fantomes
	var tw := create_tween()
	_duel_fx_tween = tw
	tw.set_parallel(true)
	for n: CanvasItem in _duel_masques:
		tw.tween_property(n, "modulate:a", 0.0, DuelZoomFx.DUREE_IN * f)
	for n: CanvasItem in fantomes:
		tw.tween_property(n, "modulate", TEINTE_FANTOME, DuelZoomFx.DUREE_IN * f)
	tw.tween_method(_regler_bandes_cine, 0.0, 1.0, DuelZoomFx.DUREE_IN * f)
	if _brume_duel != null:
		_brume_duel.visible = true
		tw.tween_method(_regler_brume, 0.0, 1.0, DuelZoomFx.DUREE_IN * f)
	tw.set_parallel(false)
	tw.tween_interval(attente_s)
	tw.tween_interval(DuelZoomFx.TENUE * f)
	tw.tween_callback(_duel_relacher)
	tw.set_parallel(true)
	tw.tween_method(_regler_bandes_cine, 1.0, 0.0, DuelZoomFx.DUREE_OUT * f)
	for n: CanvasItem in fantomes:
		var cb := _combattant_de(n)
		var c: Color = TEINTES_LUMIERE[_lumieres.get(cb, Lumiere.NORMALE)]
		tw.tween_property(n, "modulate", c, DuelZoomFx.DUREE_OUT * f)
	tw.set_parallel(false)
	# La brume RESTE pendant tout le dézoom et ne s'efface qu'une fois celui-ci
	# fini (retour Rhend 14/10/2026) — fondu court, après coup.
	if _brume_duel != null:
		tw.tween_method(_regler_brume, 1.0, 0.0, FONDU_BRUME_S * f)
	tw.finished.connect(_duel_ambiance_couper)

func _combattant_de(n: CanvasItem) -> CtbCombattant:
	for cb: CtbCombattant in moteur.combattants:
		if _noeud_bataille(cb) == n:
			return cb
	return null

# Bandes noires de la cinématique : `t` = 0 (absentes) → 1 (pleine hauteur).
func _regler_bandes_cine(t: float) -> void:
	if _bandes_cine.size() < 2:
		return
	var haut := size.y * BANDE_CINE_HAUT_FRAC * t
	var bas := size.y * BANDE_CINE_BAS_FRAC * t
	_bandes_cine[0].offset_top = 0.0
	_bandes_cine[0].offset_bottom = haut
	_bandes_cine[1].offset_top = -bas
	_bandes_cine[1].offset_bottom = 0.0

# Fin de la tenue : l'attaquant, resté sur la dernière image de son geste
# (épée au sol), reprend sa pose de repos — au moment du dézoom, pas avant.
func _duel_relacher() -> void:
	if _duel_att_tenu != null and is_instance_valid(_duel_att_tenu):
		_duel_att_tenu.reprendre_idle()
	_duel_att_tenu = null

func _regler_brume(v: float) -> void:
	if _brume_duel != null:
		(_brume_duel.material as ShaderMaterial).set_shader_parameter("intensite", v)

# Coupe net la cinématique : ombres et barres réaffichées, fantômes rendus à
# leur éclairage, bandes et brume retirées, chrome de la phase d'avant.
func _duel_ambiance_couper() -> void:
	if _duel_fx_tween != null and _duel_fx_tween.is_valid():
		_duel_fx_tween.kill()
	_duel_fx_tween = null
	_duel_relacher()
	var etait_cine := not _duel_masques.is_empty() or not _duel_fantomes.is_empty()
	for n in _duel_masques:
		if is_instance_valid(n):
			(n as CanvasItem).modulate.a = 1.0
	_duel_masques.clear()
	_duel_fantomes.clear()
	_regler_bandes_cine(0.0)
	if _brume_duel != null:
		_regler_brume(0.0)
		_brume_duel.visible = false
	if etait_cine and _phase == Phase.CINEMATIQUE:
		_entrer_phase(_phase_avant_cine)
	elif etait_cine:
		_appliquer_lumieres(true)

# Replace l'attaquant à son rang d'origine dans `_sol` une fois le duel fini
# (ou interrompu) — le z-order ne doit servir que le temps du geste, jamais
# devenir l'ordre permanent de la scène.
func _duel_restaurer_ordre() -> void:
	if _duel_ordre_restaure.is_empty():
		return
	var noeud := _duel_ordre_restaure[0] as CanvasItem
	var index: int = _duel_ordre_restaure[1]
	_duel_ordre_restaure = []
	if is_instance_valid(noeud) and _sol != null:
		_sol.move_child(noeud, index)

func _sur_evenement(e: Dictionary) -> void:
	if not is_inside_tree():
		return
	match str(e.get("type", "")):
		"tour":
			# Nouveau tour : annoncé par la boucle AVANT la prochaine activation
			# (jamais au milieu de l'action qui vient de le clore).
			_tour_a_annoncer = true
		"attaque":
			# Sprites Spine : l'attaquant joue son GESTE (Attack_CaC, ou
			# Attack_Shoot quand la compétence est un tir), la cible joue Hit
			# (ou Death si le coup tue — jouer_mort est prioritaire et
			# verrouille les animations suivantes).
			var a_distance: bool = int(e.get("animation",
					Enums.AnimationAttaque.MELEE)) == Enums.AnimationAttaque.DISTANCE
			var sprite_att: SpriteSpinePersonnage = _sprites.get(e["attaquant"])
			var cible := e["cible"] as CtbCombattant
			# Attaque du joueur avec duel : le geste est TENU sur sa dernière
			# image (épée au sol) pendant tout le zoom ; le repos ne revient
			# qu'au dézoom (`_duel_relacher`). Sinon : geste + Idle enchaîné.
			_duel_relacher()   # un geste tenu précédent ne doit pas écraser celui-ci
			# CHRONOLOGIE D'UN COUP (11/11/2026, retour Rhend : « tout se passe
			# d'un coup et se finit d'un coup ») — chaque temps a sa place :
			#   1. APPROCHE  — la caméra zoome, les corps convergent, la brume
			#                  tombe (DuelZoomFx.DUREE_IN) ;
			#   2. FRAPPE    — le geste ne part qu'après DUEL_DELAI_GESTE : son
			#                  élan chevauche la FIN de l'approche, l'arme
			#                  s'abat une fois les corps en place ;
			#   3. IMPACT    — à `delai_impact` du geste : contact gelé, son,
			#                  chiffre, réaction de la cible (`_resoudre_impact`) ;
			#   4. TENUE     — fin du geste + DuelZoomFx.TENUE sur sa dernière
			#                  image : le temps de LIRE le chiffre ;
			#   5. RETOUR    — dézoom et retour en place (DuelZoomFx.DUREE_OUT),
			#                  puis la brume se lève.
			# Mise en scène de duel UNIQUEMENT sur l'attaque du joueur —
			# les activations ennemies restent sobres (retour Rhend). Un TIR
			# ne fait converger personne : le zoom se recentre sur la cible.
			var attaquant := e["attaquant"] as CtbCombattant
			var avance := DUEL_DELAI_GESTE * facteur_delais
			# Mise en scène de duel pour LES DEUX CAMPS (Rhend 11/11/2026, commit
			# dev 5ade0c0 ; GIF « Tour_Ennemis » : le tour ennemi a aussi sa
			# cinématique) — sans convergence, le lance-flammes du FlameBot
			# crachait dans le vide à mi-écran de sa cible.
			var duel := _duel_attaque(attaquant, cible, bool(e["crit"]), not a_distance, avance)
			if not duel:
				avance = 0.0
			var duree_geste := 0.0
			if sprite_att != null and facteur_delais > 0.0:
				duree_geste = sprite_att.duree_attaque(a_distance)
			# La boucle n'ouvre pas l'activation suivante avant la fin du geste.
			_fin_geste_ms = Time.get_ticks_msec() + int((avance + duree_geste) * 1000.0)
			if avance > 0.0:
				get_tree().create_timer(avance, false).timeout.connect(
						_lancer_geste.bind(sprite_att, a_distance, duel))
			else:
				_lancer_geste(sprite_att, a_distance, duel)
			# La RÉACTION de la cible (Hit/Death, chiffre, son) attend l'instant
			# où le geste porte — sinon elle encaisse avant que l'arme ne touche.
			var delai := 0.0
			if sprite_att != null and facteur_delais > 0.0:
				delai = avance + sprite_att.delai_impact(a_distance)
			if delai > 0.0:
				_impacts_en_attente.append(cible)
				get_tree().create_timer(delai, false).timeout.connect(_impact_differe.bind(e))
			else:
				_resoudre_impact(e)
		"tick_statut":
			# Tick de DoT : distinct des coups (violet, préfixe du statut).
			_flotter(e["cible"] as CtbCombattant, "−%d %s" % [int(e["degats"]),
					str(e["nom"])], DEGATS_FX.Style.INFO, UIColors.POISON, 17)
		"statut_pose":
			var sd := e["statut"] as StatutCtbData
			# StatutCtbData partage les champs nom_affichage_* : même chemin
			# Translations que les combattants (pas de FR en dur).
			var nom := Translations.resource_name(sd, sd.id)
			_flotter(e["cible"] as CtbCombattant, "+ %s" % nom, DEGATS_FX.Style.INFO, UIColors.POISON, 15)
		"defense":
			_flotter(e["combattant"] as CtbCombattant,
					Translations.T("ctb.garde_pill"), DEGATS_FX.Style.INFO, UIColors.SHIELD, 17)
		"competence":
			# Annonce du lancement (chantier 16) — les dégâts éventuels
			# arrivent par l'événement « attaque » standard juste après.
			var comp := e["competence"] as CompetenceCtbData
			_flotter(e["utilisateur"] as CtbCombattant,
					"✦ %s" % Translations.resource_name(comp, comp.id), DEGATS_FX.Style.INFO,
					UIColors.CYBER_ACCENT_2, 16)
		"soin":
			_montrer_barre_de(e["cible"] as CtbCombattant)
			_flotter(e["cible"] as CtbCombattant,
					"+%d" % int(roundf(float(e["soin"]))), DEGATS_FX.Style.SOIN,
					UIColors.HEAL_COLOR, 26)
		"objet":
			# Consommable (chantier 7) : dégâts (Bombe) ou soin (Nano).
			if e.has("degats"):
				AudioManager.play_sfx("attack", -4.0)
				_flotter(e["cible"] as CtbCombattant, str(int(e["degats"])), DEGATS_FX.Style.COUP,
						UIColors.DMG_HEAVY_HERO, 30)
				_feel_impact(e["cible"] as CtbCombattant, 1.0, false,
						not (e["cible"] as CtbCombattant).est_vivant(), UIColors.DMG_HEAVY_HERO)
			elif e.has("soin"):
				_flotter(e["cible"] as CtbCombattant,
						"+%d" % int(roundf(float(e["soin"]))), DEGATS_FX.Style.SOIN,
						UIColors.HEAL_COLOR, 26)

# Départ du GESTE de l'attaquant (temps 2 de la chronologie d'un coup) : le
# souffle de l'arme part avec lui — le choc, lui, sonne à l'impact. `tenir` :
# dernière image gardée jusqu'au dézoom du duel (`_duel_relacher`).
func _lancer_geste(sprite_att: SpriteSpinePersonnage, a_distance: bool, tenir: bool) -> void:
	if not is_inside_tree():
		return
	AudioManager.play_sfx("attack", -9.0, randf_range(0.92, 1.08))
	if is_instance_valid(sprite_att):
		sprite_att.jouer_attaque(a_distance, tenir)

# Le coup PORTE : réaction de la cible, chiffre de dégâts, son. Appelé à
# l'instant d'impact du geste (`_impact_differe`), ou tout de suite quand il
# n'y a ni sprite ni délai (placeholder, tests headless).
func _resoudre_impact(e: Dictionary) -> void:
	var cible := e["cible"] as CtbCombattant
	_montrer_barre_de(cible)   # la traînée part une image plus tard (_rafraichir_tout)
	var sprite_cible: SpriteSpinePersonnage = _sprites.get(cible)
	if sprite_cible != null:
		if bool(e["mort"]):
			sprite_cible.jouer_mort()
		else:
			sprite_cible.jouer_hit()
	var degats := int(e["degats"])
	var crit := bool(e["crit"])
	var couleur: Color
	if cible.est_joueur():
		couleur = UIColors.DMG_HEAVY_ENEMY if crit else UIColors.DMG_BY_ENEMY
	else:
		couleur = UIColors.DMG_HEAVY_HERO if crit else UIColors.DMG_BY_HERO
	# Choc sourd au CONTACT (le souffle de l'arme est parti avec le geste).
	AudioManager.play_sfx("impact_crit" if crit else "impact",
			-3.0 if crit else -6.0, randf_range(0.94, 1.06))
	# Le chiffre grossit avec la part des PV max emportée : un gros coup se lit
	# à sa taille avant même d'être lu.
	var part := clampf(float(degats) / maxf(1.0, cible.stat_finale("pv_max")),
			0.0, DEGATS_PART_PLEINE) / DEGATS_PART_PLEINE
	var gabarit: Array = DEGATS_TAILLE_CRIT if crit else DEGATS_TAILLE
	var taille := int(gabarit[0]) + int(roundf(float(gabarit[1]) * part))
	var style: int = DEGATS_FX.Style.CRIT if crit else DEGATS_FX.Style.COUP
	_flotter(cible, str(degats), style, couleur, taille,
			Translations.T("ctb.crit_tag") if crit else "")
	var sens := 1.0 if (e["attaquant"] as CtbCombattant).est_joueur() else -1.0
	_feel_impact(cible, sens, crit, bool(e["mort"]), couleur,
			_sprites.get(e["attaquant"]))

# Feel d'un coup qui porte — CONTACT GELÉ (les deux corps se figent un instant
# sur l'image d'impact pendant que les effets, eux, éclatent), gerbe sur le
# torse, secousse caméra dans le sens du coup, voile bref sur un critique.
# Purement visuel, jamais attendu par la boucle ; rien en `facteur_delais = 0`.
func _feel_impact(cible: CtbCombattant, sens: float, crit: bool, mort: bool,
		couleur: Color, sprite_att: SpriteSpinePersonnage = null) -> void:
	if facteur_delais <= 0.0 or _fx == null or _sol == null:
		return
	_geler_contact([sprite_att, _sprites.get(cible)],
			GEL_MORT_S if mort else (GEL_CRIT_S if crit else GEL_COUP_S))
	if _noeud_bataille(cible) != null:
		_fx.eclat(_point_fx(cible, _hauteur_visuelle(cible) * 0.55), couleur, sens, crit)
	var subi := cible.est_joueur()
	var secousse: Array
	if crit:
		secousse = SECOUSSE_CRIT_SUBI if subi else SECOUSSE_CRIT
	else:
		secousse = SECOUSSE_COUP_SUBI if subi else SECOUSSE_COUP
	_fx.secouer(_couche_secousse,
			float(secousse[0]) + (SECOUSSE_MORT_PX if mort else 0.0),
			float(secousse[1]), sens)
	if crit:
		_fx.flash(UIColors.DMG_HEAVY_ENEMY if subi else Color.WHITE,
				0.20 if subi else 0.13)

# Hit-stop LOCAL : seuls les personnages du coup se figent sur l'image de
# contact — jamais `Engine.time_scale`, qui gelait aussi le chiffre, la gerbe
# et la caméra et se lisait comme un à-coup de framerate (11/11/2026).
func _geler_contact(sprites: Array, duree: float) -> void:
	var figes: Array[SpriteSpinePersonnage] = []
	for s: Variant in sprites:
		if s != null and is_instance_valid(s):
			(s as SpriteSpinePersonnage).figer(true)
			figes.append(s as SpriteSpinePersonnage)
	if figes.is_empty():
		return
	get_tree().create_timer(duree, false).timeout.connect(func() -> void:
		for s in figes:
			if is_instance_valid(s):
				s.figer(false))

func _impact_differe(e: Dictionary) -> void:
	_impacts_en_attente.erase(e["cible"])
	if not is_inside_tree():
		return
	_resoudre_impact(e)
	# PV, statuts et file suivent le coup, pas la fin du duel — mais UNE image
	# plus tard : la file d'initiative est reconstruite en entier, et l'image
	# d'impact (effets créés, animations lancées) est déjà la plus chargée.
	await get_tree().process_frame
	if is_inside_tree():
		_rafraichir_tout()

# Texte flottant AU-DESSUS DE LA TÊTE du combattant (retour Rhend 11/11/2026 —
# il naissait à hauteur de torse, décalé hors de la silhouette : « loin à
# droite »). L'ancre est RECALCULÉE à chaque frame par la couche FX : le
# chiffre suit sa cible pendant la convergence du duel, le zoom et la secousse.
func _flotter(cb: CtbCombattant, texte: String, style: int, couleur: Color,
		taille: int, etiquette := "") -> void:
	if _fx == null or _sol == null:
		return
	if _noeud_bataille(cb) == null and not _cartes.has(cb):
		return
	var sommet := _hauteur_visuelle(cb) + DEGATS_MARGE_TETE
	var ancre := func() -> Vector2: return _point_fx(cb, sommet)
	_fx.chiffre(ancre, cb, texte, style,
			couleur, taille, etiquette)

# Hauteur à l'écran de la silhouette d'un combattant (sprite Spine, sinon orbe).
func _hauteur_visuelle(cb: CtbCombattant) -> float:
	var spr: SpriteSpinePersonnage = _sprites.get(cb)
	if is_instance_valid(spr) and spr.hauteur_rendue_px() > 0.0:
		return spr.hauteur_rendue_px()
	return ORBE_TAILLE.y

func _largeur_visuelle(cb: CtbCombattant) -> float:
	var spr: SpriteSpinePersonnage = _sprites.get(cb)
	if is_instance_valid(spr) and spr.largeur_rendue_px() > 0.0:
		return spr.largeur_rendue_px()
	return ORBE_TAILLE.x

# Point situé `hauteur_px` au-dessus des PIEDS du combattant, à l'aplomb de son
# axe, dans l'espace de la couche FX. Part de la position RÉELLE du nœud (il
# peut être en plein duel, déplacé au centre) et traverse la transformation de
# la scène : suit donc le zoom et la secousse.
func _point_fx(cb: CtbCombattant, hauteur_px: float) -> Vector2:
	var pied: Vector2 = _pieds.get(cb, Vector2.ZERO)
	var noeud := _noeud_bataille(cb)
	if is_instance_valid(noeud):
		var p: Vector2 = noeud.position
		pied = p if _sprites.has(cb) \
				else p + Vector2(ORBE_TAILLE.x * 0.5, ORBE_TAILLE.y - 10.0)
	return _sol.get_global_transform() * (pied + Vector2(0.0, -hauteur_px)) \
			- _fx.global_position

# ─── Transitions de bataille (placeholder assumé) ────────────

# Fondu d'ouverture (carte → combat) + annonce d'embuscade le cas échéant.
# Splash RÉEL de Christophe (« ENNEMY DETECTED », UI_Concept1.png) : fond +
# circuit rouge + glyphe Artefact + lances, posés SOUS le texte (_voile_contenu
# reste au sommet de `_voile`) et retirés avec elle en fin d'intro — l'outro
# (victoire/défaite) réutilise `_voile` SANS ce décor. Tenue à DUREE_SPLASH_S
# fixe (retour Rhend 07/09/2026 : depuis AssetCache/BootWarmupScreen, la
# construction qui précède est quasi instantanée — CombatLoadingScreen, posé
# par l'appelant AVANT cette construction, ne masque donc plus qu'un flash de
# 1-2 frames et cède aussitôt la place à CE voile, qui devient de fait le
# splash visible ; sa durée fixe est ce que le joueur perçoit comme le temps
# d'affichage du splash). ⚠ Plus de titre « ⚔ COMBAT » ASCII : reliquat de
# l'ancienne peau cyberpunk d'avant la DA réelle de Christophe, redondant
# avec le texte déjà peint dans le splash — supprimé.
func _intro() -> void:
	var visuel := CombatUiSkin.splash_ennemi_detecte()
	_voile.add_child(visuel)
	_voile.move_child(visuel, 0)

	if embuscade:
		AudioManager.play_sfx("trap_appear", -4.0)
		var amb := ExpeStyle.label_mono(Translations.T("ctb.embuscade"), 26,
				UIColors.MECH_AMBUSH)
		amb.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		_voile_contenu.add_child(amb)
		var sous := ExpeStyle.label_mono(Translations.T("ctb.embuscade_sub"), 13,
				UIColors.MECH_AMBUSH.lightened(0.35))
		sous.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		_voile_contenu.add_child(sous)
	# Mécanique forte du Lieu (chantier 15) : annonce à l'ouverture — le
	# joueur sait sous quelle règle ce combat se joue.
	if annonce_mecanique != "":
		var meca := ExpeStyle.label_mono(Translations.T("ctb.mecanique_lieu")
				% Translations.T("meca." + annonce_mecanique), 15,
				UIColors.CYBER_ACCENT_2)
		meca.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		_voile_contenu.add_child(meca)
	await _pause(DUREE_SPLASH_S)
	if not is_inside_tree():
		return
	if facteur_delais > 0.0:
		var tw := create_tween()
		tw.set_parallel(true)
		tw.tween_property(_voile, "color:a", 0.0, DUREE_FONDU_SPLASH_S)
		tw.tween_property(visuel, "modulate:a", 0.0, DUREE_FONDU_SPLASH_S)
		await tw.finished
	else:
		_voile.color.a = 0.0
	visuel.queue_free()
	_voile.mouse_filter = Control.MOUSE_FILTER_IGNORE
	UIHelpers.clear_children_now(_voile_contenu)
	_rafraichir_tout()   # file, panneaux : déjà remplis, prêts sous le bandeau de tour
	await _annoncer_tour()

# Bandeau « Tour : N » (maquette 2 de Christophe, livraison 01/12/2026) : temps
# fort après le splash, puis à CHAQUE nouveau tour (`CtbMoteur.tour` — +1 quand
# tous les vivants ont joué), même compteur que le pied de la file
# d'initiative. Rien en `facteur_delais = 0` (tests).
func _annoncer_tour() -> void:
	if facteur_delais <= 0.0 or not is_inside_tree():
		return
	_marquer_actif(null)
	_entrer_phase(Phase.INTRO)   # GIF : la scène nue, seul le bandeau
	var bandeau := CombatUiSkin.bandeau_tour(
			Translations.T("ctb.tour_compteur") % moteur.tour)
	bandeau.modulate.a = 0.0
	add_child(bandeau)
	var tw := create_tween()
	tw.tween_property(bandeau, "modulate:a", 1.0, DUREE_FONDU_BANDEAU_TOUR_S)
	tw.tween_interval(DUREE_BANDEAU_TOUR_S * facteur_delais)
	tw.tween_property(bandeau, "modulate:a", 0.0, DUREE_FONDU_BANDEAU_TOUR_S)
	await tw.finished
	bandeau.queue_free()

# Fin de bataille : l'issue s'affiche AVANT le retour à la carte ;
# clic pour continuer (fermeture immédiate si facteur_delais = 0 — tests).
func _outro() -> void:
	_montrer_actions(false)
	_marquer_actif(null)
	# Le duel du coup FATAL se joue en entier avant l'écran d'issue (c'est le
	# moment le plus dramatique du combat) ; puis coupe-filet pour un état
	# final déterministe (scène nette, chacun à sa place, fondu du vaincu).
	if _duel_tween != null and _duel_tween.is_valid() and facteur_delais > 0.0:
		await _duel_tween.finished
		if not is_inside_tree():
			return
	while not _impacts_en_attente.is_empty() and is_inside_tree():
		await get_tree().process_frame
	if not is_inside_tree():
		return
	# Respiration : le coup fatal (chiffre, chute du vaincu) se lit AVANT que
	# l'écran d'issue ne tombe dessus.
	if facteur_delais > 0.0:
		await _pause(PAUSE_AVANT_ISSUE_S)
		if not is_inside_tree():
			return
	_duel_interrompre()
	_rafraichir_tout()
	var gagne := moteur.victoire_joueur
	AudioManager.play_sfx("summary_victory" if gagne else "summary_defeat", -4.0)
	_voile.mouse_filter = Control.MOUSE_FILTER_STOP
	# Issue : positif (victoire) vs rouge danger (défaite = mort en approche).
	var issue := ExpeStyle.label_mono(
			Translations.T("ctb.victoire" if gagne else "ctb.defaite"), 42,
			UIColors.CYBER_OK if gagne else UIColors.CYBER_DANGER)
	issue.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_voile_contenu.add_child(issue)
	# Récompenses du combat (chantier 6) — seulement si l'appelant les fournit.
	if gagne and recompenses_fournisseur.is_valid():
		var rec: Dictionary = recompenses_fournisseur.call()
		if not rec.is_empty() and (float(rec.get("xp", 0.0)) > 0.0
				or float(rec.get("euren", 0.0)) > 0.0):
			var recomp := ExpeStyle.label_mono(Translations.T("ctb.recompenses") % [
					int(roundf(float(rec.get("xp", 0.0)))),
					int(roundf(float(rec.get("euren", 0.0))))],
					16, UIColors.CYBER_BUTIN)
			recomp.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
			_voile_contenu.add_child(recomp)
		# Butin de matériaux du combat (chantier 14) — ligne SEULEMENT s'il
		# y en a. L'écran reste générique : `butin` = dict {id → qté} fourni
		# par l'appelant, noms résolus par Translations.
		var butin: Dictionary = rec.get("butin", {})
		if not butin.is_empty():
			var lb := ExpeStyle.label_mono(Translations.T("ctb.recompenses_butin")
					% Translations.noms_quantites(butin), 14, UIColors.CYBER_BUTIN)
			lb.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
			_voile_contenu.add_child(lb)
	var invite := ExpeStyle.label_mono(Translations.T("ctb.continuer"), 13,
			UIColors.CYBER_TEXTE_MUTED)
	invite.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_voile_contenu.add_child(invite)
	if facteur_delais > 0.0:
		var tw := create_tween()
		tw.tween_property(_voile, "color:a", 0.72, 0.5)
		await tw.finished
		if not is_inside_tree():
			return
		await _clic_sur_voile()
		if not is_inside_tree():
			return
	fermee.emit(_recap)

func _clic_sur_voile() -> void:
	while is_inside_tree():
		var ev: InputEvent = await _voile.gui_input
		if ev is InputEventMouseButton and ev.button_index == MOUSE_BUTTON_LEFT and ev.pressed:
			return

func _pause(secondes: float) -> void:
	if facteur_delais <= 0.0:
		await get_tree().process_frame
	else:
		await get_tree().create_timer(secondes * facteur_delais, false).timeout
