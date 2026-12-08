# ============================================================
# ModData — Un MOD du héros (livraison « Nouveau UI plus beau » de Christophe,
# 01/12/2026 ; GIF « Modul »). Un MOD est une posture de combat : il monte
# certaines stats, en baisse d'autres, et ouvre des capacités uniques.
#
# ⚠ UI SEULEMENT à cette date (retour Rhend 08/12/2026 : « les mécaniques MOD
# vont être intégrées petit à petit, crée déjà l'UI ») : AUCUN système ne lit
# ces données pour résoudre quoi que ce soit. `stats_hausse`/`stats_baisse`
# sont des CLÉS de stat affichées (`ctb.stats.<clé>`), pas des valeurs ; les
# capacités ne sont que des noms. Brancher la mécanique = donner du sens à
# ces champs côté moteur, l'UI (CombatPanneauMod) n'a rien à changer.
# ============================================================
class_name ModData
extends Resource

@export var id: String = ""
@export var nom_affichage_fr: String = ""
@export var nom_affichage_en: String = ""
# Clés de stat (`dmg`, `prot`, `prec`, `crit`, `speed`) — libellé via
# Translations « ctb.stats.<clé> », flèche ▲ (hausse) / ▼ (baisse).
@export var stats_hausse: PackedStringArray = []
@export var stats_baisse: PackedStringArray = []
# Capacités uniques ouvertes par le MOD (noms seulement, même ordre FR/EN).
@export var capacites_fr: PackedStringArray = []
@export var capacites_en: PackedStringArray = []
# Icônes de MOD (UI_Icone_<Mod>_Ally/Ennemy_WIP) : allié = camp joueur.
@export var icone_allie: Texture2D
@export var icone_ennemi: Texture2D
# Partie de la silhouette qui s'allume quand le MOD est survolé
# (UI_Combat_Mod_Body_<Mod>, même canevas que Mod_Body_Base). Optionnelle :
# Equilibrium n'en a pas été livré.
@export var silhouette: Texture2D

func capacites() -> PackedStringArray:
	return capacites_en if GameSettings.language == "en" and not capacites_en.is_empty() \
			else capacites_fr
