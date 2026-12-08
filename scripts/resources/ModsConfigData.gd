# ============================================================
# ModsConfigData — Catalogue des MODs du héros + état PROVISOIRE de possession
# (data/mods/config_mods.tres). Voir ModData : UI seulement à cette date.
#
# `ordre` = ordre d'affichage du panneau MOD (celui du GIF « Modul »).
# `possedes` / `actif_defaut` : PLACEHOLDERS en attendant la vraie progression
# des MODs (ni sauvegarde ni déblocage n'existent encore) — un MOD absent de
# `possedes` est listé mais éteint et non sélectionnable, comme sur le GIF.
# ============================================================
class_name ModsConfigData
extends Resource

@export var ordre: Array[ModData] = []
@export var possedes: PackedStringArray = []
@export var actif_defaut: String = ""

func par_id(id: String) -> ModData:
	for m in ordre:
		if m.id == id:
			return m
	return null

func possede(id: String) -> bool:
	return possedes.has(id)
