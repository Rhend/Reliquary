# Reliquary — Guide projet pour Claude Code

> Le jeu s'appelle **Reliquary** depuis le 2026-08-25, et le renommage est
> TERMINÉ depuis le 2026-08-27 : dossier local, dépôt GitHub
> (`Rhend/Reliquary`) et remote git portent tous ce nom.
>
> ⚠ Ce qui SUBSISTE de ce renommage : `project.godot:config/name` pilote
> `user://`, donc le changement de nom a DÉPLACÉ le dossier de sauvegarde de
> `app_userdata/IdleEvolution/` vers `app_userdata/Reliquary/`. Les parties
> d'avant le 2026-08-25 sont orphelines — c'était la décision, aucune migration
> n'a été écrite.

Idle RPG de complétion sous **Godot 4.7** (renderer **Mobile**, Vulkan —
anciennement GL Compatibility, voir note ci-dessous), GDScript, 1280×720.
Scène principale : `res://scenes/village/village.tscn`. Branche de travail : `dev`.

> ⚠ **Renderer passé de GL Compatibility à Mobile (24/09/2026)**, retour Rhend
> (« rendu pixelisé », crénelage sur les bords des meshes Spine — lame,
> highlights). Cause réelle CUMULÉE, deux problèmes distincts :
> 1. `window/size/mode` était en PLEIN ÉCRAN EXCLUSIF (4) — le mode vidéo réel
>    bascule alors à la résolution du projet (1280×720) et c'est le GPU/moniteur
>    qui réagrandit lui-même l'image (scaler matériel médiocre), quelle que soit
>    la résolution native du client. Passé en FULLSCREEN bordure retirée (3,
>    `GameSettings._apply_fullscreen` utilise `WINDOW_MODE_FULLSCREEN` au lieu de
>    `WINDOW_MODE_EXCLUSIVE_FULLSCREEN`) : le signal reste à la résolution native
>    du moniteur, c'est Godot qui agrandit le canevas 1280×720 lui-même
>    (`window/stretch/mode=canvas_items`, déjà en place).
> 2. Le crénelage des bords de mesh (Spine : lame, contours) est de l'aliasing
>    géométrique, pas un problème de résolution — GL Compatibility n'a AUCUNE
>    solution d'AA en 2D (`2D MSAA is not yet supported for GLES3` ET
>    `Screen-space AA is only available when using the Forward+ or Mobile
>    renderer`, les deux confirmés par le moteur lui-même). D'où le changement
>    de renderer vers **Mobile** (`renderer/rendering_method`), qui débloque
>    `anti_aliasing/quality/msaa_2d=2` (4×) + `screen_space_aa=1` (FXAA), tous
>    deux activés. Mobile reste un renderer Vulkan/D3D12/Metal (PAS OpenGL comme
>    Compatibility) : validé sur la machine de dev (Intel iGPU récent, driver
>    09/2025) — `Vulkan 1.4.325 - Forward Mobile` s'initialise sans repli, et les
>    17 shaders custom du projet (holo_*, cyber_scanlines, biome_background —
>    `combat_coupure_holo`/`raster_split_mask*` supprimés le 02/10/2026 avec le
>    fond scindé, voir plus bas) compilaient sans erreur (`ScreenshotTool`
>    en modes combat/holo/showroom/adventure/village/neons/flux). ⚠ Risque
>    RESTANT, pas testable depuis ce poste : une machine au driver Vulkan trop
>    vieux/absent pourrait ne plus lancer le jeu du tout (c'était précisément ce
>    que Compatibility évitait) — à surveiller si le jeu tourne un jour sur du
>    matériel non maîtrisé (salle de classe, jury). Alternative écartée :
>    supersampling manuel (SubViewport 2×) — restait en Compatibility mais coût
>    GPU garanti (×4 pixels) sur du matériel modeste, et demandait de réécrire la
>    gestion des clics/ciblage dans tout le projet (combat, HoloMap, UI).

## Règles d'or (à respecter dans toute modification)

- **Data-driven** : tout contenu de jeu = un `.tres` dans `data/` (jamais hardcodé).
- **Équilibrage** : uniquement dans `scripts/autoloads/Balance.gd` (class_name, pas autoload).
- **Communication inter-systèmes** : uniquement via `EventBus` (aucun référencement direct).
- **Strings magiques interdits** : types d'entités → `Enums.EntityType.*`, effets de
  bénédiction → `Enums.BlessEffect.*` (effets supportés : HEAL, XP_BONUS, HASTE — la
  Hâte stocke un modificateur de vitesse en attente ; il sera traduit en buff VIT
  temporaire par l'intégration du moteur CTB).
- **Noms affichés** : TOUJOURS via `Translations.entity_name(entity)` (et le lore via
  `Translations.entity_lore`, les effets de passifs via `Translations.effect_desc`).
  Champs sources : `nom_affichage_fr`/`nom_affichage_en`, `lore_fr`/`lore_en`
  (passifs : `name` + `nom_affichage_en`). Ne JAMAIS lire `nom_affichage_fr` en dur dans l'UI.
- **Noms par palier** : `noms_par_palier_fr`/`_en` (Dictionary palier→nom) dans les
  `.tres` — palier absent → hérite du palier inférieur défini le plus proche ; dict
  vide → `nom_affichage_*`. Nom à un palier précis : `Translations.entity_name_at(entity, tier)`
  (utilisé par le rituel d'ascension pour révéler le nouveau nom au morph).
- **Couleurs de rareté** : `UIColors.tier_color(tier)`. Toutes les couleurs dans UIColors.
- **UI d'expédition** (lancement, carte, recap, Game Over) : styles UNIQUEMENT via les
  tokens `UIColors.CYBER_*` + factories `ExpeStyle` (peau cyberpunk intérimaire,
  chantier 10) — zéro littéral de style ; rouge réservé à l'Artefact/danger. ⚠ Le
  COMBAT est SORTI de ce périmètre le 07/09/2026 : DA réelle de Christophe livrée
  (`CombatUiSkin`) — le rouge y est un choix de chara design assumé pour tout le camp
  adverse (boutons/panneaux/PV/portraits), pas une régression de la règle ci-dessus.
- **Textes UI** : via `Translations.T("clé")` (FR + EN) — pas de français en dur.
- **UI 100 % en code** : factories dans `UIHelpers` (class_name statique), widgets
  dans `scenes/village/widgets/`.
- **Pas de Luck** : la mécanique a été supprimée volontairement (2026-06). Ne pas réintroduire.
- **Préchauffe des assets lourds** (`BootWarmupScreen.gd`, 07/09/2026) : tout asset dont
  le premier chargement peut se sentir (skel/atlas Spine, calques de décor de combat,
  shaders composés, gros `.tres`…) doit être ajouté à
  `BootWarmupScreen._chemins_a_prechauffer()` — sinon ce coût n'est payé qu'au premier
  usage réel en jeu (ex. le premier combat), au lieu de l'écran de chargement du
  démarrage prévu pour ça. Réflexe à avoir dès qu'une livraison ajoute un nouveau
  personnage/décor/skin lourd, pas seulement à l'écriture d'un nouveau système. Le
  registre `SpinePersonnagesData` est déjà parcouru automatiquement (aucun ajout
  manuel nécessaire pour un nouveau personnage qui y est déclaré) — seuls les chemins
  câblés en dur (décor, shaders, chemins par défaut) demandent une ligne explicite.
  Voir aussi `AssetCache` (`scripts/autoloads/AssetCache.gd`), le cache mémoire de
  session qui rend cette préchauffe utile (sans lui, chaque combat rechargerait ces
  fichiers depuis le disque).
- **La ShowRoom EST le combat réel, fusionnée (09/2026)** — supersède l'ancien
  principe « banc d'essai, pas une fin » (acté 2026-08-27) : celui-ci demandait de
  répercuter à la main tout réglage de la vitrine vers `CombatCtbUi`, ce qui a
  fini par doubler le travail (retour Rhend : « c'est censé être la même UI »).
  `ShowRoom.gd` n'a PLUS sa propre reconstruction de décor/sprites/file : elle
  INSTANCIE le VRAI `CombatCtbUi` (`ShowRoom._lancer_duel`, faux combat héros
  RÉEL vs la créature choisie, aucune récompense câblée). Attaquer/Défendre/
  Compétence/cible sont les VRAIS boutons — plus aucune re-simulation du
  zoom-duel ou de la file d'initiative côté vitrine, `TestCombatUi.gd` couvre déjà
  ce rendu-là. Ne reste PROPRE À LA VITRINE (surcouche dev, jamais dans le vrai
  combat) que la navigation : ↑/↓ (palier prévisualisé — ⚠ depuis le 14/10/2026 les
  camps sont FIXES, plus de ←/→ : 3 alliés (avatar + 2 Relic femmes de test,
  `previsu_genre_allies`) contre 1 FlameBot + 2 WorkBot — surcharges
  `CombatCtbUi.previsu_palier_ennemi`/`previsu_niveau_heros`/`previsu_cosmetique_heros`,
  -1/0 = comportement réel, ignorées par le jeu), `H`/`V` (niveau/visage du héros),
  `B` (éclairage du décor via `CombatCtbUi.previsu_definir_voile`, jamais les
  personnages), `U` (cycle duel → décor Usine seul → décor Ville seule
  (orpheline depuis la fusion plein écran, voir plus bas — diagnostic
  uniquement) → duel, 10/2026 — PAS `Tab`, qui déplace le focus clavier entre
  les boutons d'action du vrai combat), et `F1` — un mémo des commandes
  ci-dessus, MASQUÉ par défaut pour que la vitrine n'ait l'air différent du vrai
  combat que si on le demande. Le mode LIBRE (toutes les créatures en rangées) a
  été SUPPRIMÉ : aucun équivalent possible dans un écran de combat réel, jugé par
  Rhend comme n'étant pas un doublon à préserver — pour comparer plusieurs
  paliers/costumes il faut maintenant naviguer au clavier dans le duel. ⚠ Dette
  restante à cette date : le décor (Usine, `CombatDecorFactory`, 28/08/2026 —
  PLEIN ÉCRAN pour les deux camps depuis le 02/10/2026, plus de notion de côté
  "adverse", voir CombatCtbUi plus bas) n'est TOUJOURS PAS dynamique selon le
  Lieu — un seul décor livré à ce jour, affiché pour TOUS les combats (a
  remplacé le placeholder `BiomeBackground("forest")`, lui-même déjà affiché
  sans distinction de Lieu — pas une régression, juste pas encore résolu). Le
  sprite des adversaires, lui,
  est BRANCHÉ (09/2026, avant la fusion) : `CombatCtbUi._creer_sprite_ennemi`
  pioche dans `SpinePersonnagesData` par id, générique à toute future créature —
  `EnergyBoule` ne reste qu'un repli pour une créature sans livraison Spine. Le
  miroir des ennemis est RÉGLÉ (voir `regarde_a_droite` ci-dessous).

## Architecture

| Rôle | Fichier |
|---|---|
| Source de vérité runtime (charge .tres → dict `entities`) | `scripts/autoloads/GameData.gd` |
| Constantes d'équilibrage (XP, combat, drops, cadence) | `scripts/autoloads/Balance.gd` |
| Bus de signaux (pattern Observer) | `scripts/autoloads/EventBus.gd` |
| Boucle idle (timer, rencontres, CycleStats, drops) | `scripts/systems/AdventureSystem.gd` |
| Progression de Maîtrise (XP, plafonds, évolution manuelle) | `scripts/systems/MasterySystem.gd` |
| Effets de passifs (bonus plats + conditionnels) | `scripts/systems/PassiveSystem.gd` |
| Moteur combat TOUR PAR TOUR CTB (Rework ch.1 : file d'initiative `K/VIT`, DoT data-driven, N-vs-N, signaux `ctb_*` ; ch.3 : malus d'embuscade, purge des statuts en fin de combat ; ch.5 : action DEFENDRE (`data/combat_ctb/config_ctb.tres`), signal structuré `evenement`, prédiction de file `prevoir_ordre(n)`) | `systems/combat_ctb/ctb_moteur.gd` + `ctb_combattant.gd` |
| UI de combat CTB JOUABLE (Rework ch.5 : écran scindé placeholder, file d'initiative N=6, Attaquer/Défendre + choix de cible, dégâts flottants, transitions et issue de bataille — pull-based sur un moteur démarré, `facteur_delais = 0` pour les tests ; ch.6 : issue enrichie XP/Euren via `recompenses_fournisseur` ; 07/2026 : CIBLAGE À LA SOURIS — l'ennemi se choisit en cliquant son PERSONNAGE dans la scène (zones de clic actives en mode ciblage seulement, anneau or par cible + réticule/chevron au survol — même or `SELECTION_GOLD` que les cartes) ou sa carte ; PLUS de boutons nominatifs de cible (invite + Annuler seuls) ; 08/2026 : fond scindé délégué à `CombatFondScinde` — SUPERSÉDÉ 02/10/2026, voir plus bas — SOURCE PARTAGÉE avec ShowRoom : les deux écrans ne peuvent plus diverger ; 07/09/2026 : chrome RÉEL de Christophe posé par-dessus — boutons d'action, panneau + barre de PV de chaque carte, cadre de la file d'initiative, réticule de ciblage en scène, curseur personnalisé, splash d'ouverture (voir `CombatUiSkin`) ; 09/2026 : surcharges `previsu_niveau_heros`/`previsu_cosmetique_heros`/`previsu_palier_ennemi` (défaut -1/0/-1 = comportement réel, jamais posées par le jeu) + `previsu_definir_voile(couleur)` + `previsu_rafraichir_visuel(pour_ennemi)` (HOT-RELOAD : remplace juste le sprite+l'ombre du camp visé via `_construire_visuel`, sans reconstruire l'écran ni toucher au moteur — les surcharges ci-dessus ne changent jamais les stats, seulement le skin) — SEULE concession à un appelant dev, posée pour que la ShowRoom (fusionnée, voir plus haut) puisse prévisualiser n'importe quel palier/niveau/costume sans dupliquer la construction du sprite ni du décor ; 02/10/2026 : **FOND PLEIN ÉCRAN, PLUS DE SÉPARATION AU SOL** (retour Rhend, « gros changement ») — `CombatFondScinde` ne compose plus deux décors (ville héros / Usine adverse écrêtée par `raster_split_mask.gdshader` + couture `CombatCoupureHolo`, tous SUPPRIMÉS) mais délègue tout à `CombatDecorFactory` CENTRÉ, sans masque : un seul fond pour les deux camps. `CombatDecorCity` (la ville) reste dans le dépôt, code + assets + tests intacts, mais n'est plus appelée par aucun écran de jeu — orpheline, prête pour un futur Lieu qui voudrait un fond "ville" (le jour où un sélecteur par Lieu s'écrit, c'est `CombatFondScinde` qui le portera, voir son en-tête). `CombatOmbrePortee.creer()` n'a plus de distinction de camp (toujours l'ombre Usine). En prime, ce changement a réglé un problème de PERF qui datait du 24/09/2026 (combat plafonné à ~20 fps, ~45 calques Ville+Usine empilés) : ~moitié moins de calques → plus besoin du downscale `SubViewport` qui compensait (et sa contrepartie floue réglée au ×1,35 le même jour) — SUPPRIMÉS avec le reste, voir l'historique git ; **14/10/2026** : formation en TRIANGLE (alliés/ennemis en miroir, `FORMATION_*`), seuls ATTAQUER et OBJET sont exposés (Défendre/compétences toujours gérés par le moteur, plus par l'UI), barre de PV sous les pieds retirée (PV dans `CombatPanneauStats`), zoom-duel à tenue DYNAMIQUE (durée du geste + gel `DuelZoomFx.TENUE`, brume de bordure, non-acteurs masqués — la boucle attend la fin du tween) ; **11/2026** : IMPACT SYNCHRONISÉ — la réaction de la cible (Hit/Death, chiffre, son, PV des panneaux) part à `SpriteSpinePersonnage.delai_impact()` (fraction `IMPACT_FRAC` du geste, aucun événement Spine livré), plus à t=0 (`_impacts_en_attente`, la boucle attend l'impact) ; boutons d'action ancrés sur le combattant DONT C'EST LE TOUR (repli sur une seule colonne près d'un bord d'écran) ; FEEL DES DÉGÂTS (11/11/2026, `CombatDegatsFx` = la couche `_fx`) — chiffre AU-DESSUS DE LA TÊTE, accroché à sa cible à chaque frame (suit duel/zoom), pop élastique, critique écrasé « tampon » + étiquette `ctb.crit_tag`, taille selon la part de PV emportée, gerbe d'impact additive, SECOUSSE caméra sur l'enveloppe `_couche_secousse` (jamais `_couche_scene` : son scale appartient au zoom-duel et à la parallaxe ; micro punch-in couvrant car le décor n'a aucune marge), hit-stop LOCAL `_geler_contact` (les deux sprites figés sur l'image d'impact via `figer()`, JAMAIS `Engine.time_scale` — il gelait aussi les effets et se lisait comme un lag), rien en `facteur_delais = 0` ; CHRONOLOGIE D'UN COUP en 5 temps (approche `DuelZoomFx.DUREE_IN` 0,09 s (valeur choisie par Rhend, comme `DUREE_OUT`) → geste retardé de `DUEL_DELAI_GESTE` + souffle → impact : choc `impact`/`impact_crit`, chiffre, réaction → tenue → retour `DUREE_OUT` 0,09 s), la boucle attend la FIN du geste (`_fin_geste_ms`) avant l'activation suivante, respirations `PAUSE_*`, textes flottants rastérisés à 2 gabarits fixes préchauffés (une taille de police inédite = à-coup) ; réglages = constantes `SECOUSSE_*`/`GEL_*`/`DEGATS_*` de CombatCtbUi ; l'IA adverse tire sa cible au HASARD parmi les joueurs vivants (`CtbMoteur._cible_auto` — aucun tirage à cible unique, suites seedées intactes ; le camp joueur en auto garde la première cible) ; FILE D'INITIATIVE refaite sur le mockup UI_Concept4 — la puce de TÊTE est le combattant QUI JOUE (plus grande, halo ; `_ordre_file` = acteur + `prevoir_ordre(N_FILE - 1)`), les suivantes s'estompent avec la distance, les puces de l'ennemi surligné en scène prennent le halo, portraits ennemis recadrés sur leur contenu peint, pied = chevron + « Tour : N » + VRAI asset `Cyber_Line` en NinePatch (`CombatUiSkin.ligne_cyber`)) ; **08/12/2026 — REFONTE SUR LES GIF DE CHRISTOPHE** (`assets/ui/Concept/GIF/`, retour Rhend : « reproduire les GIF image par image » — SUPERSÈDE le triangle, « seuls Attaquer et Objet », le surlignage collant et le contour de survol du 14/10) : **formation en LIGNE** (pieds à `PIEDS_Y_FRAC`, alliés `EMPLACEMENTS_ALLIES` vers la gauche, ennemis `EMPLACEMENTS_ENNEMIS` vers la droite, socles vides dessinés pour les places libres) ; **éventail FIXE de 5 boutons** autour de l'acteur (`DISPOSITION_ACTIONS` en multiples de sa hauteur rendue, trait souligné → diagonale → nœud) : Attaquer / Défendre (= Block, action immédiate) / Objet / Capacité (= Capacity, compétences NON offensives) / MOD — chaque bouton (sauf Défendre/MOD) ouvre un **sous-menu** `CombatPanneauListe` « < / TITRE / » (Attaquer = attaque de base + compétences offensives, Objet = inventaire groupé ×n) qui REMPLACE le panneau héros, seul le bouton d'origine reste ; **PHASES** (`enum Phase` INTRO/COMMANDE/MENU/CIBLAGE/EXECUTION/ENNEMI/CINEMATIQUE, `_entrer_phase`) pilotent chrome visible (`_appliquer_chrome`), barres de PV et **ÉCLAIRAGE** (`Lumiere`, `_calculer_lumieres`/`_appliquer_lumieres`) — l'ombre/la surbrillance ne teinte QUE les MODÈLES (`_noeud_bataille`), JAMAIS le décor (règle Rhend) ; seule exception assumée : la cinématique du duel (fantômes rouges `TEINTE_FANTOME`, bandes letterbox `_bandes_cine`, brume de bordure) ; **anneau actif** sous l'acteur (cyan allié / rouge ennemi, ennemi actif grossi `ACTIF_ENNEMI_ECHELLE`), chevrons de cible (blanc allié / rouge ennemi), bandeau « / NOM / » de l'action (`_annoncer_action`, `DUREE_ANNONCE_ACTION_S`, la boucle l'attend AVANT `moteur.jouer`) ; panneau ennemi = acteur ennemi au tour ennemi, sinon l'ennemi SURVOLÉ tant qu'il l'est, rien sinon ; le duel joue pour les DEUX camps ; contour de survol (`contour_survol.gdshader`) et champ `CompetenceCtbData.bouton_action` SUPPRIMÉS | `scenes/combat_ctb/CombatCtbUi.gd` + `CarteCombattantCtb.gd` + `CombatFondScinde.gd` |
| **DA réelle de combat** (livraison « Ui combat » de Christophe, 07/09/2026) : `assets/ui/Combat/*.png` (boutons, panneaux de carte, barre de PV, cadres de file d'initiative, splash d'ouverture) + `assets/ui/Icone/*.png` (réticule de ciblage, glyphe Artefact) + `assets/ui/UI_Cursor.png` — chaque famille est livrée en couches `_Back`/`_Border`/`_Aura` à FUSIONNER (mêmes dimensions par famille, jamais un fichier « fini » seul), `_composer()` les compose une fois en cache. Rouge = camp adverse assumé sur cet écran (voir plus haut). **Portraits de file d'initiative** — ⚠ REFONTE 11/2026 : TOUS les portraits (héros, alliés, ennemis) sont GÉNÉRÉS depuis le vrai sprite Spine à son apparence exacte (`CombatUiSkin.generer_portrait` : buste 256 px, MSAA + mipmaps, arme retirée, cache par squelette+apparence), cadrés par le champ `portrait_cadre: [x, y, côté]` du registre (fractions de la hauteur du corps — à régler à l'œil pour chaque NOUVELLE créature avec `SHOT_MODE=portraits`, défaut bipède sinon) ; un fichier livré pour le héros reste prioritaire, ceux des ennemis ne sont plus qu'un repli (génération en cours, headless). Historique : (livraison « Turn_Icone_Ennemis », 16/09/2026, `assets/ui/Combat/Turn_Icone/`) : BRANCHÉS — `CombatUiSkin.portrait_ennemi(nom, palier)`/`portrait_heros(niveau)`, appelés par `CombatCtbUi._portrait_pour` (même palier/niveau que le sprite affiché, `_palier_ennemi` PARTAGÉ avec `_creer_sprite_ennemi` — jamais deux paliers différents pour la même créature ; rafraîchis par `previsu_rafraichir_visuel`, le hot-reload de la ShowRoom). Un fichier par créature × palier, nommé sur le NOM du registre (`FlameBot`/`WorkBot`), pas l'id bestiaire — seuls les ENNEMIS sont livrés à ce jour, `portrait_heros` anticipe la convention pour Relic et dégrade proprement (repli sur l'initiale) tant que le fichier n'existe pas. `Panel_Separator_*` et `Cyber_Line` sont BRANCHÉS (09/2026) : panneau de stats `CombatPanneauStats` (bas-gauche allié, bas-DROITE ennemi depuis le 13/10/2026 — l'ennemi montré : voir la refonte GIF du 08/12 dans la ligne CombatCtbUi ; ⚠ REFAIT LE 08/12/2026 en 4 colonnes des GIF — identité « Nom / Niv. N / » + PV, « / Stats / » 2×2 avec ▲/▼, « / MOD actif / » (allié) ou « / Capacités / » (ennemi), « / Statuts / » ; REFONTE 11/2026 : trois blocs séparés par un filet — identité (nom, pastille de rang à la couleur du palier, BARRE de PV + valeur), 4 stats réelles DMG/CRIT/PROT/SPEED en grand (colorées si un bonus de run les modifie), effets en pastilles avec stacks et durée ; panneau ennemi en MIROIR, hauteur fixe ; DODGE/DIST/Ammo RETIRÉS, aucune mécanique derrière) et traits bouton→personnage (géométrie procédurale, couleur de l'asset). Défendre et Compétences n'ont pas d'os d'ancrage (Relic : seulement `Jnt_UI_Combat_Attack`/`_Object`) → ancre procédurale de repli, `ACTIONS_LIMITEES_AUX_OS` supprimé le 13/10/2026. Seul `Icone_Sapiens` reste non branché (aucun usage identifié). **Livraison « Nouveau UI plus beau » (01/12/2026)** : maquettes `assets/ui/Concept/1..17.png` (+ les anciens `UI_Concept1..4`, déplacés là) — dossier en `.gdignore`, RÉFÉRENCE seulement (≈30 Mo, jamais importé ni exporté). `Panel_*` redessinés (mêmes noms, repris tels quels) ; `Arrow_3/4` = ▲/▼ de stat modifiée dans `CombatPanneauStats` ; `Cyber_Turn` = bandeau « Tour : N » après le splash ET à chaque nouveau tour (`CombatUiSkin.bandeau_tour`, `CombatCtbUi._annoncer_tour`). **TOUR (règle Rhend 08/12/2026)** = `CtbMoteur.tour`, +1 quand TOUS les combattants vivants ont joué au moins une fois (événement `tour`) — ≠ `nb_activations`. GIF de Christophe `Concept/GIF/` (Tour_Allier, Tour_Ennemis, Modul — diaporamas, à découper en images pour les lire) = référence du déroulé. **Barre de PV sous les pieds REMISE** (08/12) : fine, sans chiffres, traînée de perte, visible pendant le choix du joueur / sur la cible d'un coup ou d'un soin, cachée au tour ennemi (`CarteCombattantCtb.montrer_barre`). **Jauge MENACE** (`CombatJaugeMenace`, haut-centre) : méta-progression = alerte d'Architect, plus haute ⇒ ennemis plus forts — VISUELLE seulement, valeur `MENACE_PROVISOIRE_*`. **Pause** (`CombatMenuPause`, haut-gauche) : met l'arbre en pause (minuteurs du combat en `process_always = false`), Options = `SettingsOverlay`, Sauvegarder GRISÉ pendant une expédition (écritures suspendues, chantier 9) et dans ShowRoom/sandbox (`CombatCtbUi.sauvegarde_permise`). **MOD** (bouton de l'éventail + `CombatPanneauMod`, données `data/mods/*.tres` — `ModData`/`ModsConfigData`) : UI SEULEMENT, aucune stat touchée, MOD actif = état de session, possession = placeholder de `config_mods.tres`. ⚠ Panneau MOD REFAIT le 08/12/2026 au style du panneau Héros du QG (retour Rhend : la 1ʳᵉ version était « dégueulasse ») : cadre JRPGPanel à droite, silhouette `Mod_Body_Base` grisée + calque du MOD, 8 emplacements reliés au corps, fiche d'aperçu (identité, STATISTIQUES, CAPACITÉS UNIQUES repliables), section MODS en cartes. ⚠ **COUCHE `_Aura` EN PREMIER** : c'est un halo flou plus GRAND que le `_Back` — `_composer()` recadre sur la 1ʳᵉ couche, donc l'Aura passe dessous (`[aura, back, border]`), sinon elle remplit le panneau de cyan. Sans usage : `Icone_Bullet` (munitions), icônes de MOD ennemis. L'état « ciblable » (or) reste PROCÉDURAL (aucune texture livrée, c'est un état de jeu) | `scripts/autoloads/CombatUiSkin.gd` |
| Économie de récompense (Rework ch.6) : NIVEAU du héros (XP totale cumulée dans `GameData.player.heros_xp`, niveau DÉRIVÉ, bonus plats injectés par le pont héros AVANT les %) + Euren (`player.euren`, crédité à la SORTIE d'expédition seulement — défaite = rien) + MODULES (ch.12 : `player.modules`, +1 par PREMIÈRE arrivée sur chaque Fin d'étage — max 3/raid, 0 en assaut — crédités à la sortie, mêmes rails ; Euren et Modules se DÉPENSENT via `depenser_euren`/`depenser_modules`). class_name statique, pas autoload ; courbe/gains/multiplicateurs dans `data/progression/*.tres` (provisoires, à calibrer) | `scripts/autoloads/ProgressionHeros.gd` |
| Sprite Spine ANIMÉ du personnage principal (« Relic », export WIP de Christophe — **5 animations depuis la livraison « costumes » du 24/08/2026** : `Idle` en boucle, `Attack_CaC` sur son action, `Attack_Shoot` sur une compétence à DISTANCE, `Hit` quand il est touché, `Death` à sa mort — pose finale TENUE, pas de fondu ; `jouer_attaque(a_distance)` RETOMBE sur la mêlée quand l'export ne porte pas le tir, les ennemis n'ayant pas `Attack_Shoot`) dans la scène de bataille CTB. Le GESTE voyage dans l'événement `attaque` (`Enums.AnimationAttaque`, posé par `CompetenceCtbData.animation`) : PUREMENT visuel, le moteur ne s'en sert jamais pour résoudre quoi que ce soit. TOUTE attaque — joueur COMME ennemi depuis le 11/11/2026 (retour Rhend : sans convergence le lance-flammes du FlameBot crachait dans le vide ; supersède « activations ennemies sans effet de caméra ») — déclenche un zoom-DUEL façon Darkest Dungeon (les deux personnages convergent au centre, chacun restant du côté de son camp, constantes `CombatCtbUi.DUEL_*` ; capture d'une riposte ennemie : `SHOT_MODE=showroom_coup` → `_shot_coup_ennemi.png`) ; un TIR garde le punch-in mais ne fait converger PERSONNE — il pivote sur le MILIEU du couple tireur/cible, pivoter sur la seule cible poussant le tireur hors cadre. ⚠ Le sprite du héros se fabrique par `creer_heros()` (apparence lue du registre) et JAMAIS par `creer()` sans apparence : l'export « costumes » n'a plus de skin « default » — un squelette sans skin se monte, s'anime et ne dessine RIEN. Vérif runtime + assets : `godot --headless --path . res://tools/verif_spine.tscn` (une SCÈNE : `--script` ne charge pas les autoloads, dont GameData dont dépend le registre). Runtime **spine-godot GDExtension** dans `bin/` (versionné : windows + linux seulement, branche Spine 4.3, buildé pour Godot 4.6.3 mais forward-compatible — vérifié OK sous 4.7.2 — source officielle EsotericSoftware ; si l'extension refuse de charger, chercher d'abord un résidu `bin/windows/~*.TMP` laissé par une copie verrouillée, pas un problème d'ABI). Assets : `assets/personnages/relic/` (**6 pages d'atlas** depuis la livraison « Vêtement full » du 02/09/2026, `Relic.png` … `Relic_6.png` — chaque ligne de page du `.atlas` doit nommer le `.png` RÉEL du dossier ; certaines livraisons nomment les leurs « Test_Aniamtion*.png » au lieu du nom réel — à vérifier et recorriger à CHAQUE intégration, celle du 02/09 arrivait déjà correctement nommée). ⚠ ÉCHELLE : elle se déduit de la hauteur MESURÉE du squelette (`_hauteur_source` : `get_bounds` de la pose), JAMAIS de la taille déclarée par l'export — la livraison « cheveux » du 25/08/2026 annonçait 573 unités pour un Relic qui en mesure 2917, soit un héros ~5× trop grand devant les monstres ; garde-fou : TestShowRoom mesure la hauteur rendue de chaque personnage du registre (`hauteur_rendue_px()`). ⚠ TAILLE RELATIVE (chara design, acté 09/2026, SUPERSÈDE l'ancienne cible UNIQUE `HAUTEUR_CIBLE_PX` ; ajustement du 07/09/2026) : les entités n'ont plus toutes la même hauteur — `HAUTEUR_ETALON_PX` (WorkBot, 0 % — **PLACEHOLDER 260 px** (220 → 260 le 08/12/2026, formation en ligne des GIF) en attendant le vrai chiffre de Christophe) modulé par `SpinePersonnagesData.taille_relative_pct` par entrée (Relic -4 %, FlameBot +32 %, `hauteur_cible_px()` fait le calcul) — Relic est désormais SOUS l'étalon WorkBot (ordre Relic < WorkBot < FlameBot, plus WorkBot < Relic < FlameBot). Testé sciemment PAS comme un simple ratio d'unités Spine brutes entre squelettes : ce ratio a été essayé et ABANDONNÉ, il inversait l'ordre voulu (les unités natives d'un export ne reflètent aucune intention de gabarit — Relic mesurait MOINS d'unités que WorkBot alors qu'il doit rendre plus grand). C'est donc un chiffre de DESIGN explicite par entrée, jamais déduit ; Christophe n'a rien à changer dans ses exports (voir `ChristopheAnimationWIP/SPECS_SPINE.md` §5). ⚠ L'importeur Spine ne rejoue PAS toujours l'import d'un `.skel`/`.atlas` remplacé (`--import` ne signale que les `.png`) : si l'inspection montre l'ANCIEN squelette, supprimer `.godot/imported/<nom>.{skel,atlas}-*` puis réimporter. Dossier de dépôt artiste `ChristopheAnimationWIP/` = zone d'échange NON importée (`.gdignore`) — intégrer = copier dans `assets/` + corriger l'atlas. Le script ne référence JAMAIS les classes Spine par leur type (ClassDB uniquement) : sans extension, `creer()` rend null et l'UI garde son placeholder EnergyBoule | `scenes/combat_ctb/SpriteSpinePersonnage.gd` |
| Pont bestiaire existant → combattant CTB (stats telles quelles via `GameData.get_effective_stats`) + pont HÉROS réel (ch.4 : source unique d'agrégation plats + % additifs, reconstruite de l'ancien combat_player — mappings et « laissé derrière » documentés en tête de fichier) | `systems/combat_ctb/ctb_pont.gd` |
| Carte d'expédition free-roam (Rework ch.2 : génération Delaunay connexe seedable, brouillard « absent », 3 étages, Extraire/Continuer, signaux `expe_*` ; ch.3 : nœuds Combat/Attaque surprise = VRAIS combats CTB — run suspendue, PV persistants, défaite = fin immédiate ; ch.7 : TOUS les nœuds réels — Bénédiction = affixe positif de run, Piège = affixe négatif, Coffre = consommables de run (action OBJET en combat, inventaire dans ExpeRun via `consommer()`), purge systématique en fin de run, pools dans `config_noeuds.tres`) | `systems/expedition/expe_run.gd` + `expe_carte.gd` (config + pools : `data/expedition/`) |
| Flux de jeu RÉEL de l'expédition (Rework ch.8) : « Partir en expédition » ouvre la HoloMap → clic Lieu → `ExpeLancementPanel` (destination + palier) → `Village.lancer_expedition()` → `ExpeditionScreen` (écran de jeu, persistance ACTIVE, combats à la main) → recap → retour au QG. Destination → pool : `data/expedition/destinations.tres` (`ExpeDestinationsData`, provisoire : tout sur `pool_defaut`). Vue de carte partagée écran de jeu ↔ sandbox : `ExpeCarteView` — ch.10 : NAVIGATION PAR CHEMIN (clic sur tout nœud découvert atteignable via des nœuds RÉSOLUS — `ExpeRun.chemin_vers`/`atteignables`, trajet séquencé `DELAI_PAS`, nœud inaccessible atténué + non cliquable) ; 07/2026 : BROUILLARD « HACK » — topologie ENTIÈRE affichée d'emblée (positions + liaisons), seuls les nœuds découverts (N+1) montrent leur nature (glyphe par type via `glyphe_noeud`), au-delà = nœud CHIFFRÉ (glyphe hexa défilant, liaison pointillée, jamais cliquable — le contrat d'entrée est inchangé), hiérarchie courant (réticule hexa) > atteignable (halo pulsé) > résolu (✓ éteint) > chiffré, légende en pied de carte ; nœud Combat = MAGENTA (même langage que le camp adverse en combat) | `scenes/expedition/ExpeditionScreen.gd` + `ExpeLancementPanel.gd` + `ExpeCarteView.gd` |
| Peau cyberpunk INTÉRIMAIRE du pipeline expédition (Rework ch.10 — la DA finale appartient à Christophe) : TOKENS de couleur `UIColors.CYBER_*` + factories `ExpeStyle` (police mono système, panneaux à bordure néon, boutons, chips, scanlines sobres `cyber_scanlines.gdshader`). AUCUN littéral de style dans l'UI d'expédition — remplacer la peau = changer ces deux points. Rouge = Artefact/danger UNIQUEMENT (`CYBER_DANGER`) ; palette de rareté inchangée (source des couleurs de palier) | `scripts/autoloads/ExpeStyle.gd` + tokens dans `UIColors.gd` |
| Décor de ville en PLANS PARALLAXÉS (08/2026, ⚠ ORPHELIN depuis le 02/10/2026 — plus aucun écran de jeu ne l'appelle, voir « FOND PLEIN ÉCRAN » dans la ligne CombatCtbUi ; code/assets/tests intacts, servira au premier Lieu qui voudra un fond "ville") : le découpage de Christophe (Fond, 5, 4, 3, Sol — même canevas 4770×2655) sert enfin à quelque chose. Deux effets, tous deux réglés dans la table `PLANS` : **profondeur** — pendant le zoom-duel, chaque plan COMPENSE le `scale` du bloc parent au prorata de sa distance (`échelle posée = (1 + (zoom−1) × profondeur) / zoom` ; sol à 1 suit les personnages, skyline à ~0 reste immobile ; zoom 1 → compensation 1, donc no-op hors duel et dans la ShowRoom) — et **défilement** droite→gauche des plans 3/4/5, d'autant plus lent qu'ils sont loin (RUBAN de copies jointives replié par `fmod` ; vérifié sur la livraison : plans 4/5 à bords transparents, plan 3 à écart gauche/droite 0.0003 — le raccord est fait pour boucler). Le SOL et les fonds de ciel ne défilent PAS (les personnages sont posés sur le sol ; les fonds doivent couvrir en permanence). Les calques néon partagent profondeur ET vitesse de leur immeuble, sinon les enseignes se décrochent de leur façade. Le rectangle de chaque plan est CALCULÉ (`_cadre` : reproduit le cadrage de KEEP_ASPECT_COVERED, puis applique `REDUCTION_PLANS` autour de la ligne de sol) — scaler le nœud rétrécirait son cadre et COVERED recouperait dessus, d'où une arête verticale franche de chaque côté de l'écran | `scenes/combat_ctb/CombatDecorCity.gd` |
| **Enseignes néon VIVANTES** (27/08/2026) : un point lumineux court le long du tube de chaque enseigne, comme sur la DA du QG. ⚠ SUPERSÉDÉ 29/08/2026 : Christophe livrait chaque plan en DEUX images de même cadrage (façade nue / façade avec enseignes) dont la DIFFÉRENCE isolait les enseignes — il livre désormais chaque enseigne DÉJÀ DÉCOUPÉE (calque transparent partout sauf sur le néon, alpha plein sur le tube + halo diffus autour), et un même immeuble peut porter plusieurs calques (`_Neon`, `_Neon_2`…) pour des enseignes livrées en plusieurs passes. L'extraction se fait donc désormais par SEUIL SUR LE CANAL ALPHA du calque, plus de diff ni de façade nue requise. Le reste de la mécanique est inchangé : chaque composante connexe est une enseigne, et son CONTOUR EXTÉRIEUR est déjà le tracé — les enseignes creuses (grand cadre rouge, globe filaire, triangle suspendu) sont des bandes fines dont le pourtour suit le néon, les panneaux pleins donnent le tour de leur cadre, soit le chenillard d'une vraie enseigne. AUCUNE squelettisation. Extraction hors ligne (2 passes : localisation au 1/4 puis contour fin dans chaque boîte), bakée dans `data/decor/neons_cite.tres` (25 enseignes : 19 plan 4, 6 plan 3 — `Background_City_Plan_3_Immeuble_01_Neon_2` est analysé mais n'a produit AUCUN tracé, du texte néon en traits trop fins pour le plancher de taille calibré sur les enseignes-tubes ; enregistré quand même, vide, pour le contrôle d'obsolescence — voir `bake_neons_cite.gd`). Au runtime, `NeonRunners.poser()` met un nœud dans CHAQUE copie du ruban : le sprite portant déjà `scale = affiché/source`, les points travaillent dans les pixels de l'image ET héritent gratuitement du défilement, du repli, du zoom-duel et de la brume — rien n'a été recâblé. Rendu additif, phase/vitesse tirées d'un RNG seedé par calque (reproductible, donc testable), et les enseignes trop petites à l'écran écartées par taille RENDUE, jamais par numéro de plan. ⚠ Le point NE COURT PAS en permanence : chaque enseigne suit son propre CYCLE d'allumage (`intensite_cycle` — période 6-15 s, 22-45 % allumée, fondus de 0,45 s, déphasage tiré par enseigne → ~un tiers d'actives à un instant donné) plus 12 % de tubes définitivement morts. En continu, l'œil lit une horloge et le décor paraît mécanique. ⚠ Le tracé est RECENTRÉ sur le tube au bake : le contour brut suit le bord extérieur de la forme, HALO PEINT COMPRIS, et le point courait visiblement à côté de l'enseigne. On sonde vers l'intérieur et on s'arrête au pixel le PLUS LUMINEUX (médiane sur les sommets) — chercher un maximum de lumière plutôt qu'une demi-épaisseur géométrique rend la mesure insensible à l'épaisseur du halo, qui varie d'une enseigne à l'autre. TestNeonsCite mesure le résultat : ≥ 80 % des sommets doivent tomber sur du néon allumé (91-92 % sur la livraison actuelle). ⚠ Le CŒUR du point est blanchi (`COEUR_BLANC`) : de la couleur de son tube, il est invisible sur un néon déjà saturé — mesuré, il fallait amplifier la différence 6× pour l'apercevoir ; un chenillard réel se repère parce qu'il est surexposé. Dégradation propre : bake absent/périmé/tracé dégénéré → décor strictement inchangé, sans point. Calibrage : `SHOT_MODE=neons` (ScreenshotTool) sort témoin + captures + diff amplifiée | `scenes/combat_ctb/NeonRunners.gd` + `scripts/resources/NeonsCiteData.gd` + `tools/bake_neons_cite.gd` |
| **ShowRoom** (vitrine dev des assets Spine, FUSIONNÉE avec `CombatCtbUi` le 09/2026 — voir « La ShowRoom EST le combat réel » ci-dessus) : `scenes/showroom/ShowRoom.tscn` (racine `Control`, plus `Node2D` depuis la fusion), atteinte par le bouton dev « ShowRoom » du hub (`Village.DEBUG_SHOWROOM_BTN`, Échap revient au QG via la static `ShowRoom.scene_retour`) ou lancée seule (Échap quitte alors) ; n'écrit JAMAIS la sauvegarde (`SaveManager.load_save()` appelé en LECTURE seule pour le héros réel quand lancée seule — même garde que `SandboxExpe._avatar_choisi`). Mode DUEL (défaut) = `ShowRoom._lancer_duel` monte un `CtbMoteur` factice (héros RÉEL via `CtbPont.combattant_depuis_heros` vs la créature du registre courante via `CtbPont.combattant_depuis_entite`, `_entity_id_pour` faisant le pont id-registre↔id-GameData en sens INVERSE de `SpinePersonnagesData.par_id`) et instancie le VRAI `CombatCtbUi` dessus — reconstruit ENTIÈREMENT au premier lancement et à chaque changement de CRÉATURE (`←/→`, `_lancer_duel` : ça change les stats réelles, donc le combattant du moteur lui-même). `↑/↓`/`H`/`V` (palier prévisualisé, niveau/costume du héros) ne changent QUE le skin affiché, jamais les stats — HOT-RELOAD via `CombatCtbUi.previsu_rafraichir_visuel(pour_ennemi)` : remplace juste le sprite+l'ombre du combattant concerné (factorisé dans `CombatCtbUi._construire_visuel`, appelé aussi par la construction initiale — zéro logique dupliquée) sans reconstruire l'écran ni toucher au moteur/à l'état du combat en cours (retour Rhend : « t'es obligé de reload le combat ? »). Mode USINE = simple bascule de visibilité (décor de l'Usine seul, `CombatDecorFactory`, masques retirés), le duel n'est PAS détruit. Navigation propre à la vitrine (surcharges dev sur `CombatCtbUi`, ignorées par le jeu réel — voir plus haut) : `←/→` créature (reconstruction), `↑/↓` palier prévisualisé (hot-reload), `H` niveau d'équipement du héros (hot-reload, 1..6), `V` accessoire de visage (hot-reload, jeux `cosmetiques` du registre), `B` éclairage (`CombatCtbUi.previsu_definir_voile`, 4 niveaux Nuit/Studio/Jour/Blanc, défaut Studio), `U` cycle duel → Usine → Ville (⚠ 14/10/2026 : plus de ←/→, camps fixes — voir « La ShowRoom EST le combat réel »), `F1` mémo des commandes ci-dessus (MASQUÉ par défaut). Le reste — Attaquer/Défendre/Compétence/ciblage, file d'initiative, zoom-duel, animations — est le VRAI `CombatCtbUi`, zéro code dupliqué ; son rendu est couvert par `TestCombatUi.gd`, `TestShowRoom.gd` ne teste plus que le câblage propre à la vitrine (surcharges transmises, reconstruction, bascule Usine, voile). Mode LIBRE (toutes les créatures en rangées comparatives) SUPPRIMÉ à la fusion — pas d'équivalent en combat réel. Contenu lu du registre `data/personnages/spine_personnages.tres` (`SpinePersonnagesData`) : **un monstre livré = une entrée, rien d'autre à toucher**. Captures : `SHOT_MODE=showroom` (ScreenshotTool) | `scenes/showroom/ShowRoom.gd` |
| Assets Spine des ENNEMIS (08/2026) : `assets/personnages/ennemis/<id>/` — FlameBot + WorkBot livrés. MÊME contrat d'animation que Relic (`Idle`/`Attack_CaC`/`Hit`/`Death`), et les 5 PALIERS sont des **skins Spine** `<Nom>_Nv1`…`_Nv5` (Nv1 = Commun … Nv5 = Légendaire) commutées par `set_skin_by_name` + `set_slots_to_setup_pose` (sans le 2ᵉ appel la pose garde l'ancienne apparence). ⚠ **WorkBot « avec Rig » (livraison du 15/10/2026)** ne suit plus ce modèle : 178 slots découpés, socle `WorkBot_Global` + `WorkBot_Level` (`skins_base`) CUMULÉ avec une skin par palier `WorkBot_Nv_1`…`_Nv_5` (`prefixe_skin` — noter le `_` avant le chiffre), slots suffixés `_Nv_<n>` parfois mutualisés (`_Nv_2_3_4_5`) → entrée `niveaux: 5` + `prefixe_skin`, même purge de slots que Relic (`SpinePersonnagesData.apparences`). ⚠ **FlameBot « Anim V1 » (11/11/2026)** est passé au MÊME modèle découpé (262 slots, `FlameBot_Global` + `FlameBot_Level` + `FlameBot_Nv_1`…`_Nv_5`) ET ses animations ne suivent plus les noms du contrat : clips `FB_*`, raccordés par le champ `animations` de SON entrée du registre (nom du contrat → clip, ou LISTE de clips enchaînés : attaque = `FB_Attack_Before_Flamme` → `FB_Attack_Flamme` → `FB_Attack_After_Flamme`, 2,67 s, impact à `impact_attaque_s` 1,17 s = départ de la flamme ; Hit = `FB_Hit` → `FB_Hit_After` ; `SpriteSpinePersonnage._clips`). L'`Attack_CaC` encore présent dans son export est une coquille vide (2 timelines), `FB_Idle_Artefact` (repos lumières rouges) n'est PAS branché (aucun état « porteur d'Artefact » côté combat). L'échelle se mesure toujours sur le 1er palier (`mesure` de l'apparence) : ses paliers hauts gagnent bras de soudure/tuyaux qui gonflaient les bornes de 15 %. `creer()` prend skel/atlas/**apparence**/hauteur, Relic restant le défaut. Inspecter une livraison : `godot --headless --path . res://tools/inspect_spine_ennemis.tscn` (scène, même raison que verif_spine). Les apparences d'une entrée passent par `SpinePersonnagesData.apparences(entree, cosmetique)` : `variantes` (liste nommée) > `niveaux` (slots `_Nv<n>`) > `prefixe_skin` (5 paliers en skins) > apparence unique — un appelant n'a jamais à savoir laquelle ; il passe le Dictionary produit à `SpriteSpinePersonnage.definir_apparence()`. **RELIC — livraison « costumes » du 24/08/2026** : il n'a PAS une skin par apparence. Ses skins se CUMULENT (`skins_base` = corps `Men_Global` + équipement `Men_Level`/`Men_Level_Hit` + vêtement, plus UN jeu de `cosmetiques` — les accessoires de visage « Random », mutuellement exclusifs) en une skin composée (`SpineSprite.new_skin` + `add_skin`), et ses **6 paliers d'équipement sont portés par des SLOTS** suffixés `_Nv1`…`_Nv6` (`R_H_Idle_Tete_Nv3`, et des pièces mutualisées `…_Nv4/5`, `…_Nv1_2_3` — lecture : `SpriteSpinePersonnage.niveaux_du_slot`). Poser un niveau = PURGER la skin composée des slots des autres niveaux (`remove_attachment`) : vider les slots ne suffirait PAS, une animation qui repose un attachement le retrouverait dans la skin et rallumerait la pièce. Les versions masculine/féminine N'ONT PAS été livrées ; le jour où elles arrivent, remplir `variantes` dans le `.tres` suffit. **SENS D'EXPORT** (`regarde_a_droite`, 27/08/2026) : le registre décrit L'ASSET, l'appelant décide de la MISE EN SCÈNE. Christophe dessine CHAQUE CAMP PRÊT À L'EMPLOI — Relic vers la DROITE, FlameBot et WorkBot vers la GAUCHE : posés à leurs ancrages (joueur 0.25, adverse 0.75) ils se font face SANS AUCUN MIROIR. Le code appliquait pourtant un `scale = Vector2(-1, 1)` en dur à TOUT ennemi, ce qui les retournait DOS à Relic — bug signalé par Christophe, corrigé le 27/08/2026. ⚠ **Ne JAMAIS lire le sens sur l'ARME** : le FlameBot porte son canon en travers du corps, pointé vers l'arrière-droite, alors que sa TÊTE (masque en V, optiques) regarde à gauche — c'est cette confusion qui a produit le bug. Le REGARD donne le sens. Désormais `SpinePersonnagesData.echelle_x(entree, doit_regarder_a_droite)` donne le signe (+1 partout aujourd'hui) et `SpriteSpinePersonnage.orienter(signe)` ne touche que le SIGNE de `scale.x` (une taille posée par l'appelant survit). Une livraison qui changerait de sens = une ligne sur SON entrée, zéro code. **Ennemis branchés au combat réel (09/2026)** : `CombatCtbUi._creer_sprite_ennemi` cherche l'id du combattant (`CombattantCtbData.id`, = id GameData, ex. `creature_flamebot`) dans le registre via `SpinePersonnagesData.par_id` (accepte l'id GameData ET l'id court du registre — pas de préfixe `creature_` à dupliquer), pose l'apparence au palier de la **Maîtrise RÉELLE** de la créature (`GameData.get_entity(id).maitrise_actuelle`, mêmes indices que les 5 skins de palier) et appelle `orienter()` comme la ShowRoom. C'est GÉNÉRIQUE à toute future créature/Lieu : `{}` (registre sans entrée pour cet id) → repli automatique sur le placeholder `EnergyBoule`, aucune liste d'ids en dur à tenir à jour. Le héros de combat est monté au **Nv1 (Commun, la dotation de départ)** par `SpriteSpinePersonnage.creer_heros(niveau)` : brancher le niveau RÉEL sur l'équipement du joueur se fait à cet appel, et nulle part ailleurs | `scripts/resources/SpinePersonnagesData.gd` |
| Hub hexagonal + panneaux JRPG (panneau `PANEL_FRACTION`, hub scalé `HUB_PANEL_SCALE`) | `scenes/village/Village.gd` |
| Contenu des panneaux (statiques, `build(host)`) | `scenes/village/panels/` |
| Alarme & assauts de Lieutenants (Rework ch.11) : 6 slots (un par Lieutenant détruit, PREMIER kill seulement — état dans `GameData.player.lieutenants_vaincus`), effets data-driven par niveau (`data/expedition/alarme.tres` : +5 % PV/ATK ennemis par slot + affixes permanents aux paliers 4/5/6), appliqués à la CRÉATION de chaque ennemi (ExpeRun, même endroit que le pont bestiaire — PV re-remplis au pv_max final) ; 6/6 → `EventBus.alarme_sonnee` (déclencheur Pyramide, message différé au retour QG — la 7ᵉ expédition est hors scope) ; jauge diégétique 6 slots sur la HoloMap (`HoloHud._jauge_alarme`, rouge = son métier). ASSAUT : débloqué par Lieu quand ses 3 strates sont complétées (`GameData.expe_completions`, marquées par ExpeRun à la COMPLÉTION seule — extraction/défaite non), option ABSENTE avant (jamais grisée, `ExpeLancementPanel`), expédition d'1 étage, Fin d'étage → nœud BOSS (Lieutenant du Lieu + 2 sbires du pool, `destinations.tres.lieutenants_par_lieu` — 6 placeholders), AUCUNE extraction, palier dédié `palier_assaut.tres` (hors strates), recap distinct, re-kill = récompenses normales sans re-slot | `scripts/autoloads/Alarme.gd` + `scripts/resources/AlarmeConfigData.gd` (config : `data/expedition/alarme.tres`, lieutenants : `data/expedition/lieutenants/`) |
| Sauvegarde (debounce 2 s, flush à la fermeture, écriture atomique) + sanction de mort (Rework ch.9) : flush de RÉFÉRENCE au lancement d'expédition puis écritures SUSPENDUES pendant la run (`suspendre_ecritures`/`reprendre_ecritures` — fermer la fenêtre en run ne sauve rien), `recharger()` (Game Over = ré-application de la dernière sauvegarde), compteur de reconstruction **R-XXX MÉTA-PERSISTANT** (`user://ReliquaryMeta.json`, séparé de la partie, init R-001, plafond d'affichage R-999, `nom_reconstruction()` = source UNIQUE du formatage, appliqué à l'entité hero → tous les affichages) | `scripts/autoloads/SaveManager.gd` |
| Quartiers / bâtiments + bonus de village (Chantier 4 ; ch.12 : coûts refondus en EUREN + MODULES — courbe unique data-driven `data/progression/couts_batiments.tres`, plus JAMAIS de ressource de biome ; ROUTES SUPPRIMÉES, quartiers de base ouverts d'emblée) | `scripts/systems/VillageBuildings.gd` |
| Économie du QG (Rework ch.12 ; ordre fixe ch.13) : objets de Lieutenants (« Sceau », accordé au PREMIER kill dans `GameData.marquer_lieutenant_vaincu` — `player.objets_lieutenants` trace la provenance par Lieu, annulé par Game Over comme le slot d'Alarme) + 6 VOIES à ORDRE FIXE 1→6 (1 Sceau LIBRE interchangeable = 1 voie, ouverture MANUELLE `GameData.ouvrir_voie_suivante()`, compteur persisté `player.voies_ouvertes` int — VOIE 1 = Atelier/Forge, `atelier_ouvert()` déverrouille hex + panneau ; voies 2-6 placeholders vides) ; compteur « quartiers restaurés » source UNIQUE : `GameData.nb_voies_ouvertes()` (la DA s'y branchera). Équipement de DÉPART (ch.13) : `GameData.appliquer_equipement_depart()` sur partie neuve seulement (config `data/progression/equipement_depart.tres`). UI : hex VOIES du hub → `VoiesPanel` (Sceaux possédés/libres + 6 voies ordonnées, la suivante mise en avant) | `scripts/autoloads/GameData.gd` + `scenes/village/panels/VoiesPanel.gd` |
| Forge : palier d'équipement (XP, sans ingrédient) + arbre de nœuds + bonus (Chantier 5) | `scripts/systems/ForgeSystem.gd` |

Autoloads (ordre dans project.godot) : UIColors, EventBus, AudioManager, Translations,
GameData, CycleData, SaveManager, GameSettings, MasterySystem,
AdventureSystem, PassiveSystem, VillageBuildings, ForgeSystem, MasteryRegistry, BiomeMechanics, TooltipOverlay.

⚠ REWORK COMBAT en cours (branche ReworkCombat) : l'ancien moteur temps réel
(CombatResolver / CombatPlayer / CombatScene) a été SUPPRIMÉ. Le moteur CTB
(`systems/combat_ctb/`, sandbox `scenes/combat_ctb/SandboxCtb.tscn`) est branché
aux nœuds d'expédition free-roam depuis le chantier 3 (sandbox
`scenes/expedition/SandboxExpe.tscn` — ExpeRun reçoit avatar + pool + config
combat à la construction). Depuis le CHANTIER 8, l'expédition est BRANCHÉE AU
JEU RÉEL : « Partir en expédition » (panneau ou hub) ouvre la HoloMap, un clic
sur un Lieu ouvre le panneau de lancement (palier de profondeur — effets réels
depuis les ch.14/15 : butin et mécaniques fortes par palier ; PROGRESSION
VERROUILLÉE 07/2026 : un palier n'est PROPOSÉ que si la strate précédente du
Lieu est complétée — les 3 étages bouclés, `GameData.strate_completee`,
extraction/défaite ne comptent pas ; palier verrouillé = ABSENT, jamais grisé,
avec l'indice 🔒 de déblocage), et la run se joue dans `ExpeditionScreen` avec persistance
ACTIVE (XP/Euren déclenchent la sauvegarde — écritures SUSPENDUES pendant la
run depuis le ch.9, flushées à la sortie). Retour au QG à toute sortie
normale ; DÉFAITE (ch.9) = GAME OVER : message « R-XXX est détruit... »
(`EcranMessage`), incrément du compteur méta, rechargement de la dernière
sauvegarde (= l'état du lancement — l'XP créditée pendant la run est perdue),
message « Reconstruction de R-XXX+1 complète. », retour au QG. Fermer le jeu
en pleine run n'est PAS mourir : rien n'est écrit, pas d'incrément — à la
réouverture, l'état est celui du départ, run non entamée.
L'ancienne boucle idle (`AdventureSystem`) n'a PLUS AUCUN point d'entrée UI
(elle est morte avec son moteur : rencontres non résolues) — le système reste
chargé pour ses utilitaires (drops de biome, zones, résumé de cycle) et
`_resolve_victory` / `_resolve_unique_victory` sont conservés pour
réintégration future. L'XP de niveau et l'Euren sont RÉELS depuis le
chantier 6 (XP créditée à chaque victoire, Euren à la sortie), TOUS les
nœuds sont réels depuis le chantier 7 (affixes de run, consommables).
CHANTIER 14 (butin, acté 07/2026) : les expéditions droppent des MATÉRIAUX —
ressources fréquente/rare du BIOME du Lieu (BiomeData), par victoire (bornes
et chances PAR PALIER de profondeur, `data/expedition/butin.tres`), par
coffre (paquet fréquent) et boss d'assaut (rare GARANTIE ×2 à chaque kill —
source fiable d'ingrédients de Forge : la rare EST l'ingrédient des
keystones). Accumulé dans la run (RNG dédié `rng_butin`, dérivé de la
graine), crédité à la SORTIE seulement (rails Euren — défaite = rien),
lignes recap + écran d'issue via `Translations.noms_quantites`. AUCUN drop
d'équipement (une seule voie de progression d'objet : la Forge).
CHANTIER 15 (mécaniques fortes, acté 07/2026) : les mécaniques de biome
(`mecanique_forte_id` : ambush/poison/endurcissement) sont ACTIVES en
combat CTB, gate = PALIER de profondeur (Enceinte/Noyau/Assaut — le tier de
biome, ancien gate, est gelé ch.12 ; la Périphérie reste sans mécanique).
Moteur : hooks GÉNÉRIQUES `modif_degats_camp` (après crit, avant Défendre)
et `statut_on_hit_camp` (jet seulement si règle — séquences seedées sans
règle intactes) ; réglages `data/expedition/mecaniques_biomes.tres`
(`MecaniquesBiomesData`) appliqués par ExpeRun à chaque combat ; annonce à
l'intro de combat + ligne au panneau de lancement. BiomeMechanics (ancienne
boucle) n'est PAS réutilisé.
⚠ CHANTIER 17 (Lieux secondaires) SUPPRIMÉ le 07/09/2026 (table rase du
bestiaire Dark Fantasy, voir « Biomes / Lieux » plus bas) : Collines / Ville
Fantôme / Cimetière n'existent plus, `data/progression/voies.tres` est vide,
`TestLieuxSecondaires` a été retiré. Le mécanisme lui-même (une voie peut
révéler un Lieu, `VoiesConfigData.lieux_par_voie`) reste en place et
générique, prêt pour de futurs Lieux secondaires — aucun code à réécrire, il
suffira de remplir le dict.
CHANTIER 16 (compétences, acté 07/2026) : l'action COMPETENCE est RÉELLE —
`CompetenceCtbData` portées par le COMBATTANT (`CombattantCtbData.
competences` ; l'IA ne les joue jamais → runs auto/simulateur inchangés),
cooldown en ACTIVATIONS du lanceur (posé à l'usage, décrément à l'ouverture
de ses activations), effets typés `Enums.EffetCompetence` (ATTAQUE_MULT =
pipeline d'attaque complet × valeur — déclenche le zoom-duel ;
SOIN_PCT_PV_MAX = gestion des PV persistants, clampé). Une compétence
d'attaque déclare aussi son GESTE (`animation` : `Enums.AnimationAttaque`,
MELEE par défaut) — PUREMENT visuel, relayé tel quel dans l'événement
`attaque` : il n'y a AUCUNE notion de portée ou de distance dans le CTB, il
ne change ni dégâts ni ciblage. Dotation du héros data-driven
`data/progression/competences_heros.tres` (Frappe lourde ×1.6 cd 3, Second
souffle 25 % cd 4, **Attaque critique ×1 cd 0 — critique GARANTI
(`CompetenceCtbData.crit_garanti`, le jet de crit reste tiré pour ne pas décaler
les suites seedées) — 11/11/2026**, **Tir de lame ×1.25 cd 2 — le déclencheur du geste
`Attack_Shoot`** ; toutes provisoires), appliquée par CtbPont au
transitoire. UI (08/12/2026, GIF de Christophe — SUPERSÈDE « seules Attaquer
et Objet » du 14/10 et le champ `bouton_action`, supprimé) : AUCUN bouton par
compétence — les compétences OFFENSIVES (`ATTAQUE_MULT`) sont listées dans le
sous-menu « Attaquer » sous l'attaque de base, les autres dans « Capacité »
(grisé s'il n'y en a aucune), avec recharge en points ; Défendre a de
nouveau son bouton (Block) ; événements
`competence`/`soin`. Outil : `tools/SimulateurEquilibrage.tscn` (N runs
auto par Lieu × palier → rapport — SIM_RUNS/SIM_POLITIQUE/SIM_HEROS). Le camp joueur en expédition
= VRAI héros (ch.4 : `CtbPont.combattant_depuis_heros()`, stats effectives
équipement compris, transitoire construit au lancement) ; le sandbox a une
checkbox Héros réel / avatar factice (`avatar.tres`, conservé pour les
tests) et charge la sauvegarde s'il est lancé seul (`SaveManager.est_chargee()`),
en restant DÉBRANCHÉ des déclencheurs de sauvegarde (outil dev, jamais
d'écriture). Laissé derrière par le pont héros (documenté dans ctb_pont.gd) :
bonus de familiarité par ennemi, modificateurs de cycle, effets de règle
Forge, poison passif on-hit. Règle générale : un système remplacé est
SUPPRIMÉ, pas laissé en doublon. Chantier 5 : les combats d'expédition
(jeu réel comme sandbox) sont JOUÉS À LA MAIN par défaut (`CombatCtbUi` ;
sandbox : checkbox « Combat auto » ; ExpeditionScreen : hook de test
`combat_auto`, jamais exposé en UI — le ScreenshotTool et les tests pilotent
ExpeRun directement, toujours en auto).
CHANTIER 12 (rework économique du QG, acté 06/07/2026) : modèle
domaine/housing — Euren + MODULES remplacent les ressources silotées pour
les COÛTS DE BÂTIMENTS (périmètre strict : Forge/équipement et drops de
ressources non touchés, les anciennes ressources existent toujours mais ne
sont plus jamais demandées par un bâtiment). Le QG n'a PLUS de palier de
rareté propre côté accès ; les ROUTES sont supprimées (chemins des
quartiers de base présents d'emblée) ; le gate de drop d'AdventureSystem
est supprimé. « Évoluer biomes » est SUPPRIMÉ (les Lieux n'évoluent plus —
décision actée) ; le panneau Expéditions est REBRANCHÉ (hex EXPÉDITIONS →
panneau, consultation + Évoluer créatures ; hex CARTE → HoloMap directe ;
le départ en expédition reste sur la HoloMap).
⚠ SUPERSÉDÉ 07/2026 — EXPÉDITIONS = PORTE UNIQUE : l'hex CARTE est
SUPPRIMÉ (`MENU_ITEMS`, `_go_map`, clés `menu.map`/`hex_tt.map`) — il
doublonnait le bouton de départ du panneau, soit trois chemins vers la
même HoloMap. L'hex EXPÉDITIONS ouvre le panneau, qui porte dans
l'ordre : bouton de départ (SEUL accès à la HoloMap) + sous-titre
`adv.start_sub`, description `adv.desc`, section QUARTIER, section
BIOMES. Le QUARTIER s'achète EN LIGNE dans le panneau via
`BuildingPanel.compact_card(building_id, icone)` (rendu de bâtiment
UNIQUE du projet : nom, palier, effets, coût Euren/Modules, bouton
Améliorer) ; les pièces sont lues de `Village.DISTRICTS["adventure"]`,
donc ajouter une pièce suffit à la faire apparaître. Le mini-hub spatial
(boule d'énergie → District → pièce → `BuildingPanel.build`) est
CONSERVÉ et partage le même état (`VillageBuildings`) : deux chemins,
une seule source de vérité. `_on_resources_changed_refresh` inclut
« adventure » (sinon les coûts affichés ne suivraient pas les soldes).
CHANTIER 13 (supersède deux arbitrages du ch.12, acté 06/07/2026) :
l'ÉQUIPEMENT COMPLET Commun est présent dès la PARTIE NEUVE (dotation
data-driven `data/progression/equipement_depart.tres`, appliquée par
SaveManager.load_save UNIQUEMENT sans sauvegarde existante — VS : 3 slots
réels arme/anneau/armure, les 3 autres sont des placeholders vides ; le
rattrapage `reconcile_equipment_unlocks` est SUPPRIMÉ, il aurait repris la
dotation à chaque chargement). Les VOIES s'ouvrent dans un ORDRE FIXE 1→6 :
1 Sceau LIBRE (interchangeable — `objets_lieutenants` garde la provenance
par Lieu) = 1 voie, `GameData.ouvrir_voie_suivante()` ; la VOIE 1 est
l'ATELIER/FORGE — l'hex Forge est ABSENT (jamais grisé) tant qu'elle n'est
pas ouverte (`GameData.atelier_ouvert`, filtre `Village._hex_disponible` +
verrou de défense dans ForgePanel) ; quartiers de base d'emblée = Avatar et
Expéditions SEULEMENT. La progression d'équipement passe par la Forge,
débloquée au premier Sceau.

Forge (Chantier 5) : l'équipement évolue par XP (MasterySystem, buffer DÉSACTIVÉ pour
l'équipement) — PLUS d'ingrédient pour le palier (`recettes_evolution` est mort). Le
passage de palier ouvre une strate de l'arbre + octroie des points (lot + conversion de
l'XP excédentaire). Les nœuds (`data/forge_trees/*.tres`, `ForgeTreeData`) s'achètent aux
points sous connexité + gate de strate ; seuls les keystones consomment l'ingrédient rare
du biome. Bonus % par stat via l'agrégateur additif ; effets de règle fournis au combat.
UI : `ForgePanel` (palier/points) + `ForgeTreeOverlay` (arbre spatial).

Audio : tout passe par `AudioManager` (autoload). Bruitage ponctuel =
`AudioManager.play_sfx("nom", volume_db)` ; sons nommés générés en procédural
dans `_build_library()` (provisoire, remplaçables par des fichiers). Bus
`Music`/`SFX` créés au runtime (pas de default_bus_layout.tres).

## Conventions spécifiques

- **Panels ↔ Village** : HeroPanel/AdventurePanel/ForgePanel reçoivent le nœud Village
  (`host`) et n'utilisent QUE son API publique : `rp_content`, `make_evolve_btn()`,
  `show_banner()`, `village_tier()`, `adv_selected_biome_id`,
  `start_selected_expedition()`, `panel_ui_state()`, `launch_evolution_ritual()`.
- **Rafraîchir un panneau ouvert** = `_refresh_active_panel()` — JAMAIS `_open_panel()`
  (comportement toggle : il le fermerait).
- **Sections repliables** : `UIHelpers.collapsible_section(titre, couleur, ouvert,
  host.panel_ui_state())` pour que l'état survive aux reconstructions.
- Fins de combat CTB : `EventBus.ctb_victoire` / `ctb_defaite` portent le recap
  `{victoire, nb_activations, pv_restants, ennemis_vaincus}` (loot/XP calculés en
  aval par l'expédition, hors moteur) ; le résumé de cycle porte `hero_id`.
- Règles CTB actées (06/07/2026) : mort au tick DÉBUT = activation consommée ;
  DoT figé à la pose (ATK courante = futur paramètre de .tres si besoin) ;
  stacks_max dépassé = remplacement du plus ancien ; AUCUN tick post-victoire ;
  statuts purgés en fin de combat ; PV persistants entre les nœuds d'expédition ;
  attaque surprise (« ? » d'expédition) = combat CTB avec malus d'initiative
  ×1.5 (première horloge du camp joueur) ; crit_chance clampée [0;1] AU JET
  seulement (la donnée peut déborder) ; DEFENDRE (ch.5, valeur provisoire
  06/07) = dégâts d'ATTAQUE subis −50 % (`config_ctb.tres`) jusqu'à la
  PROCHAINE activation du défenseur (garde baissée à l'ouverture de son
  activation), DoT jamais réduits, ordre contractuel ATK → mitigation DEF →
  crit → Défendre → plancher MIN_DAMAGE → arrondi, IA sans Défendre.
- Évolution : TOUJOURS manuelle (action joueur via `MasterySystem.evolve_entity`).
- L'XP s'accumule au-delà des plafonds (jamais perdue) ; plafond créature dépend du
  tier du biome + de la zone (`Balance.CREATURE_CAP_*`).
- Paliers : Commun(0) → Peu Commun(1) → Rare(2) → Épique(3) → Légendaire(4) → Unique(5).
  Créatures max T4, équipements max T2 (`Balance.ENTITY_MAX_TIER`).
- Zones : Surface(0) / Profondeur(1, biome Rare+) / Abysse(2, biome Légendaire+) —
  zone FIXE par cycle, déterminée au lancement.

## Tests et validation

```bash
# Les 3 suites (chacune quitte avec un code ≠ 0 en cas d'échec) :
godot --headless --path . res://tests/TestScriptsLoad.tscn      # compile tous les scripts
godot --headless --path . res://tests/TestCombatCtb.tscn        # moteur CTB tour par tour (64)
godot --headless --path . res://tests/TestCombatUi.tscn         # écran de combat CTB jouable (33)
godot --headless --path . res://tests/TestRecompenses.tscn      # économie de récompense XP + Euren (48)
godot --headless --path . res://tests/TestExpeNoeuds.tscn       # nœuds réels : affixes + consommables (24)
godot --headless --path . res://tests/TestExpeCarte.tscn        # carte d'expédition + navigation par chemin (53)
godot --headless --path . res://tests/TestExpeCombat.tscn       # combat CTB ↔ nœuds d'expédition + ponts (45)
godot --headless --path . res://tests/TestExpeditionFlow.tscn   # boucle expédition (28)
godot --headless --path . res://tests/TestFluxExpedition.tscn   # flux de jeu réel QG→HoloMap→expédition→crédits persistés + Game Over (65)
godot --headless --path . res://tests/TestGameOver.tscn         # sanction de mort : compteur R-XXX, rechargement, suspension (26)
godot --headless --path . res://tests/TestAlarme.tscn           # Alarme + assauts de Lieutenants : strates, boss, slots, deltas (73)
godot --headless --path . res://tests/TestEconomieQG.tscn       # économie du QG : Modules, Sceaux, voies ordonnées, panneaux (65)
godot --headless --path . res://tests/TestVillageBuildings.tscn # bâtiments : coûts Euren+Modules, bonus (55)
godot --headless --path . res://tests/TestEquipementDepart.tscn # équipement de départ Commun + pont CTB (27)
godot --headless --path . res://tests/TestHoloPicking.tscn      # picking des zones d'expédition sur la HoloMap (70)
godot --headless --path . res://tests/TestButin.tscn            # butin de matériaux d'expédition (23)
godot --headless --path . res://tests/TestMecaniquesBiomes.tscn # mécaniques fortes de biome en CTB (21)
godot --headless --path . res://tests/TestCompetences.tscn      # compétences du héros en CTB + geste d'attaque (28)
godot --headless --path . res://tests/TestShowRoom.tscn         # vitrine Spine (= CombatCtbUi fusionné) : registre, aller-retour QG, éclairage, costumes de Relic, échelle, bake des silhouettes, sens d'export (132)
godot --headless --path . res://tests/TestNeonsCite.tscn        # enseignes néon vivantes : bake à jour, tracés sur la lumière, cycle, traînée, montage (59)

# Boot rapide sans erreur :
godot --headless --path . --quit-after 30
```

- CI GitHub Actions (`.github/workflows/tests.yml`) lance ces 3 suites à chaque push.
- Après l'ajout d'un `class_name` — y compris quand il arrive via `git pull` sur une
  autre machine — lancer `godot --headless --path . --import` (ou Projet → Recharger
  le projet dans l'éditeur). Le cache `.godot/global_script_class_cache.cfg` est local
  et non versionné ; sans ça : « Parse Error: Could not find type … ».
- **Après CHAQUE livraison d'asset Spine, RE-BAKER LES SILHOUETTES** :
  `godot --path . res://tools/mesurer_silhouettes.tscn` (**sans** `--headless` : l'outil
  doit RENDRE pour compter des pixels). L'échelle d'un personnage se déduit de sa
  silhouette RÉELLE, bakée dans `data/personnages/silhouettes.tres` — `get_bounds`
  compte des régions d'atlas transparentes (FlameBot : +41 %, WorkBot : +32 %) et
  l'arme, ce qui mettait les personnages à des tailles différentes à l'écran.
  TestShowRoom ÉCHOUE si un bake ne correspond plus à son squelette (mêmes rails
  que TestHoloXlsx pour l'instantané de la carte).
- **Après CHAQUE livraison d'un PLAN DE VILLE, RE-BAKER LES TRACÉS DE NÉONS** :
  `godot --headless --path . --script res://tools/bake_neons_cite.gd` (~1 s ;
  `--headless` convient, l'outil ne lit que des images). Les tracés sont
  extraits de la DIFFÉRENCE entre la façade nue et la façade à enseignes : un
  plan relivré sans re-bake décollerait tous les points de leurs enseignes, en
  silence et joliment — le pire mode de panne. TestNeonsCite ÉCHOUE si le MD5
  d'un `.png` source ne correspond plus au bake ; au runtime, un cadrage qui a
  changé suffit à faire retirer les points (le décor reste correct, sans eux).
- TOUJOURS lancer TestScriptsLoad après un refactor : il détecte les identifiants
  disparus (constantes, signaux) dans tous les scripts, autoloads chargés.
- `GameData._validate_entities()` warne au boot si un `.tres` est incomplet.
- **Simuler des clics dans un test headless** : la fenêtre racine fait **64×64 px**
  (la taille du projet est ignorée) → tout clic au-delà tombe hors fenêtre et le
  picking GUI échoue silencieusement. Faire d'abord
  `get_tree().root.size = Vector2i(1280, 720)`, puis `root.push_input(ev)`
  (motion + press + release) fonctionne.

## Sauvegarde

- `user://ReliquarySave.json` (`%APPDATA%/Godot/app_userdata/Reliquary/`),
  `SAVE_VER = 14` (ch.13 : voies dict→compteur, migration v13→v14), versions acceptées 11+. À chaque écriture l'ancienne sauvegarde
  devient `.bak` (rechargé automatiquement si la principale est illisible) ; un
  fichier illisible est copié en `.corrupt` au lieu d'être écrasé en silence.
- `save()` REFUSE d'écrire si `load_save()` n'a jamais tourné alors qu'une
  sauvegarde existe — un outil/test qui émet des signaux de progression sans
  passer par le Village ne peut plus détruire la progression du joueur.
- Étendre : nouvelle donnée joueur → `GameData.player` (auto) ; nouveau flag d'entité
  → `SaveManager.PERSISTED_FLAGS` ; nouvel état système → `_save_systems()/_load_systems()`.
- MÉTA-persistance (chantier 9) : `user://ReliquaryMeta.json` — compteur de
  reconstruction R-XXX, SÉPARÉ de la partie (le Game Over recharge la sauvegarde,
  le compteur ne recule jamais). Écrit à chaque incrément (atomique, .bak propre).
- Ne JAMAIS écrire la sauvegarde dans un test : déconnecter les listeners de
  SaveManager (voir le pattern dans l'historique des tests d'intégration).
  EXCEPTIONS : `TestFluxExpedition` (chantier 8), `TestGameOver` (chantier 9)
  et `TestAlarme` (chantier 11), dont l'objet est le round-trip réel — ils
  METTENT DE CÔTÉ les fichiers réels au démarrage (renommés `.avant_test`,
  fichier méta compris) et les RESTAURENT avant de quitter.
- Nom du héros = compteur de reconstruction R-XXX (chantier 9) : JAMAIS de
  formatage `R-%03d` ailleurs que `SaveManager.nom_reconstruction()` — le nom
  est appliqué à l'entité hero (nom_affichage_*), tout le reste en découle.

## ⚠ Flags de dev à désactiver avant release

- `Balance.ECLOSION_CLIC_VALUE = 25` → remettre à 1 (accélère l'éclosion pour les tests).
- `Village.DEBUG_TIER_BUTTONS = true` → boutons Tier ± en bas à gauche (modifient
  réellement GameData.village).
- `Village.DEBUG_SHOWROOM_BTN = true` → bouton « ShowRoom » en haut à gauche du hub
  (→ `scenes/showroom/ShowRoom.tscn`, Échap ramène au QG via `ShowRoom.scene_retour`).
  Outil d'atelier, pas du contenu de jeu → remettre à false avant release.
- `Village.DEBUG_BOOT_COMBAT = true` → le jeu s'ouvre DIRECTEMENT sur un combat
  (11/11/2026) : à la fin de la préchauffe du premier lancement, bascule sur la
  ShowRoom (`BootWarmupScreen.prechauffe_terminee`, émis avant le fondu) ; Échap
  ramène au QG, une seule fois par session ; ignoré en headless et quand le
  Village n'est pas la scène courante (tests, ScreenshotTool).
- `HoloMap3D.FLICKER_NEON = false` → grésillement des néons désactivé volontairement
  (idée validée, application à retravailler ; le shader `holo_neon` garde le code).
- `holo_decor.PROP_NEON` (true par défaut) → false = props artistes de la holomap
  dessinés BRUTS (lignes plates sans shader néon) pour calibrer la DA. Le néon des
  props = `_mat_prop` (émission moitié des enseignes, sans cœur blanc).

## Biomes / Lieux

⚠ **Table rase du 07/09/2026** (pivot Cyberpunk pris en charge de plus en plus
par Christophe) : tout le bestiaire et les Lieux « Dark Fantasy » de l'ancien
jeu (Forêt Sombre/Marécage Putride/Montagne + secondaires Collines/Ville
Fantôme/Cimetière, leurs 9 créatures, leurs 6 Lieutenants, leurs ingrédients/
fragments/passifs uniques/pièges/bénédictions/ressources) ont été SUPPRIMÉS —
plus aucune trace en `data/`. Seul un Lieu réel existe désormais :

| Lieu | Mécanique forte | Ressource fréquente | Ressource rare |
|---|---|---|---|
| Usine (`biome_usine`) | aucune assignée pour l'instant | Ferraille (`res_ferraille`) | Puce (`res_puce`) |

Bestiaire de l'Usine (`data/creatures/`) : `creature_flamebot` et
`creature_workbot` — les fiches de STATS du pont bestiaire→CTB (ancien modèle
`CreatureData`/GameData, distinct des fiches Spine VISUELLES de
`SpinePersonnagesData` documentées plus haut, non reliées à ce jour). Pool
d'expédition unique `data/expedition/pool_defaut.tres` (déjà « provisoire »
avant la table rase — juste rebranché sur ces deux ids). Lieutenant unique
`lieutenant_usine` (`data/expedition/lieutenants/`).
⚠ **Il y aura 6 Lieux au total à terme** (Rhend) : en attendant que les 5
autres soient designés, TOUS les nœuds de la HoloMap pointent vers l'Usine
(l'auteur du gabarit Excel gère ce mapping lui-même, rien à faire côté code
— voir plus bas, aucun id de biome n'est en dur dans le lecteur HoloMap).
`data/progression/voies.tres` (`lieux_par_voie`) est VIDE : les voies 2-4 se
comportent comme 5-6 (placeholder) tant qu'aucun Lieu secondaire n'existe.
Équipement de départ (arme/anneau/armure, VS ch.13) conservé mais RENOMMÉ
neutre (« Arme »/« Anneau »/« Armure », lore vidé). ⚠ `EquipmentData.
biome_source_id` est VIVANT (piège de la table rase : d'abord vidé par
erreur) — `ForgeSystem.node_ingredient_cost` s'en sert pour trouver
`ressource_rare_id` du Lieu source et facturer l'ingrédient d'un keystone ;
les 3 slots pointent maintenant sur `biome_usine` (Ferraille/Puce).

Progression d'un biome (mécanique GELÉE depuis ch.12, « Évoluer biomes »
supprimé — conservée ici pour mémoire, aucun Lieu n'y passe plus) : T0
découverte → T1 Peu Commun : équipement obtenu → T2 Rare : mécanique forte →
T4 Légendaire : biome secondaire révélé.

## Carte holographique (HoloMap3D)

Carte 3D data-driven lue d'un gabarit Excel (`Carte Holo/carte_holomap.xlsx`) par
`scenes/holomap3d/HoloXlsxMap.gd` (ZIPReader + XMLParser, zéro dépendance). `HoloMap3D.gd`
orchestre ; rendu découpé en modules `build/holo_*.gd` — pattern `static func famille(h)`
avec `h` = le nœud HoloMap3D passé **NON typé** (sinon cycle preload↔class_name) ; **toute
locale issue de `h.*` doit être typée explicitement**. Modules : `holo_geo` (helpers purs),
`holo_env` (ambiance), `holo_ville` (voirie/bâti/ponts/autoroutes), `holo_decor` (décor +
prison), `holo_sureleve` (ouvrages surélevés + croix rouge), `holo_props` (props .glb de
l'artiste → arêtes dures néon, sauf objet `fond` = plaque sombre opaque (`_mat_prop_fond`) ;
échelle dynamique proportionnelle au toit (`PROP_EMPRISE_TOIT`) ; assets dans
`assets/props/holomap/`, specs et nommage dans `Carte Holo/SPECS_ASSETS.md` ; secours
procédural conservé si le .glb manque ; vérifier un .glb reçu : `tools/inspect_glb.gd`).

**Apparence = couleur de FOND** (nearest-match d'un centroïde de `_FAMILLES`). **Hauteur /
forme / altitude / ID = texte de la cellule.** Bordures medium/thick = séparateurs neutres
(regroupement en blocs 4-connexes). Un ID alphabétique dans une case → la zone devient un
LIEU explorable (tier/nom/lore/découverte viennent de l'entité visée par l'ID).

Feuille **Carte** : bâtiment `3A4253`, route `D6248F`, eau `17C3C3`, parc `5E7349`,
sport `D2B48C`, cimetière `6B7A8F`, usine `8B5E3C`, casse `B0560F`, supermarché `E8A23D`,
colline `C8A86A`, parking `B5B5B8`, **prison `5A5E66`** (enceinte + miradors + cour +
champ de force), commissariat `2B5A9E`, **grand parc urbain `3FA06B`** (émeraude vif,
≠ parc-arbres olive : pelouse animée + allées + bassin + kiosques), **université
`9E3B5A`** (campus : corps + ailes + amphi-dôme + esplanade + panneaux), **musée
`6B4A8E`** (colonnade + fronton + verrière + hologrammes d'exposition).

Feuille **Surélevé** (ouvrages en hauteur, altitude = chiffre tapé dans la cellule) :
pont `9FB2C4`, autoroute `D6248F`, **passerelle `7FD8A0`**, **héliport `F2D43D`**,
**spots `BFF0FF`**, **téléphérique `E8843D`**, **antennes `B89CE8`**, **enseignes `F58FD4`**.

**Picking des Lieux (HoloLocation3D)** : la collision d'un lieu = DEUX boîtes
(corps de zone au ras du décor + petite boîte autour du pin) — JAMAIS une
colonne pleine sol→pin : l'air entre toit et pin capterait le rayon et volerait
le survol/clic des zones situées derrière dès que la caméra s'abaisse
(régression corrigée 07/2026, gardée par `tests/TestHoloPicking.tscn` — survol,
persistance souris immobile, réveil ch.12, angle bas, Village réel).

**Règles verticalité :**
- Altitude **TOUJOURS saisie par l'auteur**, jamais déduite.
- **Classification PAR FEUILLE** (`_SURELEVE_ONLY` / `_CARTE_ONLY` passés à `_classer`) :
  une couleur surélevé-only ne peut pas être classée sur la Carte (sinon une case bâtie
  peinte dans une teinte proche deviendrait un trou qui scinde le bloc). Toujours raisonner
  par feuille en ajoutant une couleur.
- **Validation croisée Surélevé ↔ Carte** (`HoloXlsxMap._valider_verticalite`, index bâti
  `bati_sous()`) : héliport (carré ≥ 4×4, bâti dessous, toit assez large, altitude = sommet),
  passerelle (altitude cohérente + porte percée par bâtiment relié), spots / antennes (bâti
  dessous). Les spots **forcent le toit plat** du bâti (`toit_plat`, honoré dans `holo_ville.batiments`).
- **CROIX ROUGE `E02020`** (réservée au feedback, l'auteur ne la peint jamais) : posée
  à chaque contrainte violée (endroit + altitude fautifs), plutôt qu'une correction
  silencieuse. C'est la convention universelle de signalement.
- **Tailles minimales DURES (Carte)** : chaque apparence spécifique a une emprise
  minimale (`HoloXlsxMap._TAILLES_MIN`, consignée dans la feuille « Contraintes
  tailles » du gabarit — ex. usine 2×4, prison 3×3, stade/grand parc/université/musée
  4×4). En dessous — ou prison NON rectangulaire, stade plus allongé que 3:2 — le bloc
  n'est PAS rendu : `_valider_tailles_min` le retire de sa famille et pose une croix
  rouge à la place (jamais de version simplifiée). Les autres conseils de forme
  (usine allongée, université/musée plus larges que profonds) restent souples.

⚠ Le `.xlsx` peut être re-sauvegardé par Excel/OneDrive en arrière-plan (octets qui
changent en cours de session) → `git checkout --` le fichier avant de comparer des
compteurs de classification. Test du lecteur + validation : `tests/TestHoloXlsx.tscn`.

**Build sans .xlsx (instantané baké)** : le gabarit Excel est un outil d'AUTORING —
il n'est JAMAIS exporté (`Carte Holo/*` exclu dans `export_presets.cfg` ; le joueur
ne doit ni le voir ni pouvoir le modifier). Le build charge à la place
`data/holomap/carte_holomap.snapshot` (état parsé figé, versionné, embarqué via
`include_filter` `*.snapshot`). `HoloXlsxMap.charger()` : xlsx présent (dev) → parse
live ; absent (build) → `charger_snapshot()`. **Après CHAQUE édition de la carte,
re-baker** : `godot --headless --path . --script res://tools/bake_holomap.gd` —
TestHoloXlsx (CI) échoue si l'instantané n'est plus à jour.
