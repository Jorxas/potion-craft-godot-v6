class_name Data
extends RefCounted
## Données de jeu réglables (aucune logique, aucun texte affiché : les noms sont dans lang/*.json,
## clés ing_<id>, item_<id>, rec_<id>, rec_<id>_fx, species_<id>, sp_<id>, up_<id>).
## Reprend les valeurs de la version 3 ; ajouts v6 signalés « v6 ».

# ------------------------------------------------------------------ Économie
const ECON := {
	"start_money": 30,
	"quality_price": {"perfect": 1.3, "good": 1.0},   # multiplicateur du prix en rayon
	"quality_pay": {"perfect": 1.2, "good": 1.0},     # multiplicateur du paiement d'une commande
	"order_patience": 300.0,                           # s de patience APRÈS acceptation
	"shelf_buyer_every": [25.0, 45.0],
	"free_order_every": [40.0, 70.0],
	"first_order": 14.0,                               # v6 : mode libre dès le début
	"complaint_delay": 40.0,
	"max_complaints": 5,
	# v6.3 (tests) : argent infini par défaut pour essayer toutes les fonctions (marchand, caisse, améliorations).
	# Mettre false pour retrouver l'économie normale, ou lancer avec « -- --argent=normal ».
	"infinite_money": true,
	"infinite_amount": 999999,
}

const UPGRADES := [
	{"id": "renovation", "at": 5, "cost": 50},
	{"id": "ownership", "at": 10, "cost": 110},
	{"id": "city", "at": 15, "cost": 180},
]

const CLONE := {"duration": 300.0}

# ------------------------------------------------------------------ Ingrédients (au chaudron)
# sources : fountain · garden · merchant (marchand ambulant) · crate (caisse commandée au registre) · hybrid
const ING := {
	"eau": {"color": 0x7fc8ff, "liquid": true, "states": ["whole"], "sources": ["fountain"]},
	"champignon": {"color": 0xff8fb0, "model": "mushroom", "states": ["whole", "cut"], "sources": ["garden", "crate"], "price": 4},
	"mousse": {"color": 0x6fbf5a, "model": "moss", "states": ["whole"], "sources": ["garden", "crate"], "price": 3},
	"baie": {"color": 0x9b5cff, "model": "berry", "states": ["whole"], "sources": ["garden", "crate"], "price": 3},
	"menthe": {"color": 0x7dffb0, "model": "mint", "states": ["whole"], "sources": ["garden", "crate"], "price": 3},
	"racine": {"color": 0xe8d6a8, "model": "root", "states": ["whole", "cut"], "sources": ["garden", "crate"], "price": 3},
	"piment": {"color": 0xff6a3a, "model": "pepper", "states": ["whole", "cut"], "sources": ["garden", "crate"], "price": 4},
	"cristal": {"color": 0x9fe6ff, "model": "crystal", "states": ["whole", "crushed"], "sources": ["merchant", "crate"], "price": 6},
	"ecaille": {"color": 0xffb454, "model": "scale", "states": ["whole"], "sources": ["merchant", "crate"], "price": 9},
	"plume": {"color": 0x5fd1c9, "model": "feather", "states": ["whole", "crushed"], "sources": ["merchant", "crate"], "price": 10},
	"miroir": {"color": 0xd8e6ff, "model": "shard", "states": ["whole", "crushed"], "sources": ["merchant", "crate"], "price": 8},
	"ardente": {"color": 0xffa040, "model": "mint", "states": ["whole"], "sources": ["hybrid", "crate"]},
	"lichen": {"color": 0xc8f080, "model": "lichen", "states": ["whole"], "sources": ["hybrid", "crate"]},   # v6
}
const ING_ORDER := ["champignon", "mousse", "baie", "menthe", "racine", "piment", "cristal", "ecaille", "plume", "miroir", "ardente", "lichen"]

# Objets d'inventaire non versés au chaudron (graines, fioles vides)
const ITEMS := {
	"graine_menthe": {"color": 0x7dffb0, "seed": "menthe", "price": 2},
	"graine_racine": {"color": 0xe8d6a8, "seed": "racine", "price": 2},
	"graine_piment": {"color": 0xff6a3a, "seed": "piment", "price": 2},
	"graine_champignon": {"color": 0xff8fb0, "seed": "champignon", "price": 2},   # v6 (spores)
	"graine_mousse": {"color": 0x6fbf5a, "seed": "mousse", "price": 2},           # v6
	"graine_baie": {"color": 0x9b5cff, "seed": "baie", "price": 2},               # v6
	"graine_ardente": {"color": 0xffa040, "seed": "ardente"},
	"graine_lichen": {"color": 0xc8f080, "seed": "lichen"},                       # v6
	"fiole": {"color": 0xdde8ff, "price": 1},
}

# ------------------------------------------------------------------ Approvisionnement (v6)
## Marchand ambulant : passe régulièrement DANS la boutique (minéraux, composants rares, fioles, graines).
const MERCHANT := {
	"first_visit": 50.0, "every": [150.0, 190.0], "stay": 80.0,
	"goods": [
		{"id": "cristal", "qty": 1, "price": 6}, {"id": "miroir", "qty": 1, "price": 8},
		{"id": "ecaille", "qty": 1, "price": 9}, {"id": "plume", "qty": 1, "price": 10},
		{"id": "fiole", "qty": 3, "price": 3},
		{"id": "graine_menthe", "qty": 1, "price": 2}, {"id": "graine_racine", "qty": 1, "price": 2},
		{"id": "graine_piment", "qty": 1, "price": 2}, {"id": "graine_champignon", "qty": 1, "price": 2},
		{"id": "graine_mousse", "qty": 1, "price": 2}, {"id": "graine_baie", "qty": 1, "price": 2},
	],
}
## Caisse de livraison commandée au registre : frais fixes, délai.
## v6.3 : TOUT se commande (sauf l'eau, gratuite à la fontaine), classé par catégorie (cat) :
## plantes (y compris les hybrides), minéraux et composants rares, graines, fioles vides, potions finies.
## Une ligne « potion_<recette> » livre une bouteille bouchée de cette potion (qualité « bonne »),
## rangée sur l'étagère à potions (ou posée près de la caisse si l'étagère est pleine).
const CRATE_CATS := ["plants", "rare", "seeds", "bottles", "potions"]
const CRATE := {
	"fee": 4, "delay": 45.0,
	"goods": [
		{"id": "champignon", "qty": 2, "price": 7, "cat": "plants"}, {"id": "mousse", "qty": 2, "price": 5, "cat": "plants"},
		{"id": "baie", "qty": 2, "price": 5, "cat": "plants"}, {"id": "menthe", "qty": 2, "price": 5, "cat": "plants"},
		{"id": "racine", "qty": 2, "price": 5, "cat": "plants"}, {"id": "piment", "qty": 2, "price": 7, "cat": "plants"},
		{"id": "ardente", "qty": 1, "price": 9, "cat": "plants"}, {"id": "lichen", "qty": 1, "price": 9, "cat": "plants"},
		{"id": "cristal", "qty": 1, "price": 7, "cat": "rare"}, {"id": "miroir", "qty": 1, "price": 9, "cat": "rare"},
		{"id": "ecaille", "qty": 1, "price": 10, "cat": "rare"}, {"id": "plume", "qty": 1, "price": 11, "cat": "rare"},
		{"id": "graine_menthe", "qty": 1, "price": 3, "cat": "seeds"}, {"id": "graine_racine", "qty": 1, "price": 3, "cat": "seeds"},
		{"id": "graine_piment", "qty": 1, "price": 3, "cat": "seeds"}, {"id": "graine_champignon", "qty": 1, "price": 3, "cat": "seeds"},
		{"id": "graine_mousse", "qty": 1, "price": 3, "cat": "seeds"}, {"id": "graine_baie", "qty": 1, "price": 3, "cat": "seeds"},
		{"id": "graine_ardente", "qty": 1, "price": 8, "cat": "seeds"}, {"id": "graine_lichen", "qty": 1, "price": 8, "cat": "seeds"},
		{"id": "fiole", "qty": 4, "price": 4, "cat": "bottles"},
		{"id": "potion_soin", "qty": 1, "price": 24, "cat": "potions"}, {"id": "potion_lumiere", "qty": 1, "price": 21, "cat": "potions"},
		{"id": "potion_givre", "qty": 1, "price": 27, "cat": "potions"}, {"id": "potion_feu", "qty": 1, "price": 36, "cat": "potions"},
		{"id": "potion_transfo", "qty": 1, "price": 45, "cat": "potions"}, {"id": "potion_clonage", "qty": 1, "price": 60, "cat": "potions"},
		{"id": "potion_vitalite", "qty": 1, "price": 54, "cat": "potions"}, {"id": "potion_feufollet", "qty": 1, "price": 57, "cat": "potions"},
	],
}


static func crate_good(id: String) -> Dictionary:
	for g in CRATE.goods:
		if g.id == id:
			return g
	return {}
## Réserve de secours : jamais bloqué sans fiole ni argent (2 fioles, au plus une fois toutes les 120 s).
const EMERGENCY_BOTTLES := {"qty": 2, "cooldown": 120.0}

# ------------------------------------------------------------------ Recettes à étapes ordonnées
# Types : pour (verser : eau ou potion), prep (découper/écraser), add, heat_on, heat_off, heat (X s),
# stir (X s, sens, chauffe exigée), bottle. actor : "player" ou "both" (joueur, sort ou clone).
static func _s(type: String, o: Dictionary = {}) -> Dictionary:
	var d := {"type": type, "actor": "both" if type in ["stir", "heat_on", "heat_off", "heat"] else "player"}
	d.merge(o, true)
	return d


static var RECIPES := {
	"soin": {"color": 0xff5f7a, "inclusion": 0x8fff8a, "price": 16, "steps": [
		_s("pour", {"ing": "eau"}), _s("heat_on"), _s("add", {"ing": "mousse", "state": "whole"}), _s("prep", {"ing": "racine", "state": "cut"}),
		_s("add", {"ing": "racine", "state": "cut"}), _s("stir", {"dur": 3.0, "dir": "cw", "heat": true}), _s("heat_off"), _s("bottle")]},
	"lumiere": {"color": 0xc8ff5a, "inclusion": 0xffffff, "price": 14, "steps": [
		_s("pour", {"ing": "eau"}), _s("prep", {"ing": "champignon", "state": "cut", "alt": "lichen"}),
		_s("add", {"ing": ["champignon", "lichen"], "state": {"champignon": "cut", "lichen": "whole"}}),
		_s("stir", {"dur": 3.0, "dir": "any", "heat": false}), _s("bottle")]},
	"givre": {"color": 0x9be8ff, "inclusion": 0xffffff, "price": 18, "steps": [
		_s("pour", {"ing": "eau"}), _s("prep", {"ing": "cristal", "state": "crushed"}), _s("add", {"ing": "cristal", "state": "crushed"}),
		_s("add", {"ing": "menthe", "state": "whole"}), _s("stir", {"dur": 4.0, "dir": "cw", "heat": false}), _s("bottle")]},
	"feu": {"color": 0xff5a2a, "inclusion": 0xffd060, "price": 24, "steps": [
		_s("pour", {"ing": "eau"}), _s("heat_on"), _s("prep", {"ing": "piment", "state": "cut", "alt": "ardente"}),
		_s("add", {"ing": ["piment", "ardente"], "state": {"piment": "cut", "ardente": "whole"}}),
		_s("add", {"ing": "ecaille", "state": "whole"}), _s("stir", {"dur": 4.0, "dir": "ccw", "heat": true}), _s("heat_off"), _s("bottle")]},
	"transfo": {"color": 0x5fd1c9, "inclusion": 0xff9bf0, "price": 30, "steps": [
		_s("pour", {"ing": "eau"}), _s("prep", {"ing": "plume", "state": "crushed"}), _s("add", {"ing": "plume", "state": "crushed"}),
		_s("add", {"ing": "baie", "state": "whole"}), _s("stir", {"dur": 3.0, "dir": "ccw", "heat": false}), _s("bottle")]},
	"clonage": {"color": 0xb8c8ff, "inclusion": 0xffffff, "price": 0, "drink": true, "steps": [
		_s("pour", {"ing": "eau"}), _s("heat_on"), _s("prep", {"ing": "miroir", "state": "crushed"}), _s("add", {"ing": "miroir", "state": "crushed"}),
		_s("stir", {"dur": 3.0, "dir": "cw", "heat": true}), _s("add", {"ing": "menthe", "state": "whole"}), _s("stir", {"dur": 3.0, "dir": "ccw", "heat": true}),
		_s("heat_off"), _s("bottle")]},
	# v6 : potions fabriquées à partir d'une autre potion (versée depuis une bouteille débouchée)
	"vitalite": {"color": 0xff9a4a, "inclusion": 0xffe9a0, "price": 36, "steps": [
		_s("pour", {"ing": "eau"}), _s("heat_on"), _s("pour", {"potion": "soin"}), _s("add", {"ing": "menthe", "state": "whole"}),
		_s("stir", {"dur": 3.0, "dir": "cw", "heat": true}), _s("heat_off"), _s("bottle")]},
	"feufollet": {"color": 0x7affd8, "inclusion": 0xfff0a0, "price": 38, "steps": [
		_s("pour", {"ing": "eau"}), _s("pour", {"potion": "lumiere"}), _s("add", {"ing": "baie", "state": "whole"}),
		_s("prep", {"ing": "cristal", "state": "crushed"}), _s("add", {"ing": "cristal", "state": "crushed"}),
		_s("stir", {"dur": 4.0, "dir": "ccw", "heat": false}), _s("bottle")]},
}
const RECIPE_ORDER := ["soin", "lumiere", "givre", "feu", "transfo", "clonage", "vitalite", "feufollet"]

# ------------------------------------------------------------------ Jardin : espèces et fusions
# seed_back : la récolte rend une graine (on peut toujours replanter gratuitement) ; regrow : repousse sur place.
const SPECIES := {
	"menthe": {"yield": {"menthe": 3}, "color": 0x7dffb0, "stage_time": 22.0, "regrow": 1},
	"racine": {"yield": {"racine": 2}, "color": 0xe8d6a8, "stage_time": 24.0, "seed_back": true},
	"piment": {"yield": {"piment": 2}, "color": 0xff6a3a, "stage_time": 24.0, "seed_back": true},
	"champignon": {"yield": {"champignon": 2}, "color": 0xff8fb0, "stage_time": 26.0, "seed_back": true},
	"mousse": {"yield": {"mousse": 2}, "color": 0x6fbf5a, "stage_time": 24.0, "seed_back": true},
	"baie": {"yield": {"baie": 3}, "color": 0x9b5cff, "stage_time": 24.0, "seed_back": true},
	"ardente": {"yield": {"ardente": 2}, "color": 0xffa040, "stage_time": 22.0, "hybrid": true, "seed_back": true},
	"lichen": {"yield": {"lichen": 2}, "color": 0xc8f080, "stage_time": 26.0, "hybrid": true, "seed_back": true},
}
const FUSIONS := [
	{"a": "menthe", "b": "piment", "out": "graine_ardente"},
	{"a": "champignon", "b": "mousse", "out": "graine_lichen"},   # v6
]
const FUSIBLE := ["menthe", "piment", "racine", "champignon", "baie", "mousse"]

# ------------------------------------------------------------------ Sorts (menu G ou voix V : même validation)
const SPELLS := [
	{"id": "aqua", "target": "jug", "cooldown": 4.0, "range": 14.0, "icon": "~"},
	{"id": "couteau", "target": "knife", "cooldown": 4.0, "range": 14.0, "icon": "/"},
	{"id": "cuillere", "target": "spoon", "cooldown": 4.0, "range": 14.0, "icon": "U"},
	{"id": "melange", "target": "stir", "cooldown": 6.0, "range": 8.0, "icon": "@"},
	{"id": "rangement", "target": "tidy", "cooldown": 10.0, "range": 30.0, "icon": "*"},
]

# ------------------------------------------------------------------ Clients
const ADVENTURERS := [
	{"role": "warrior", "names": ["Garran", "Hilda", "Brecc"], "color": 0x8a4a2a, "wants": ["soin", "feu", "soin", "vitalite"]},
	{"role": "ranger", "names": ["Fenna", "Ivo", "Corin"], "color": 0x3f6a3a, "wants": ["lumiere", "givre", "lumiere", "feufollet"]},
	{"role": "mage", "names": ["Aldwin", "Selka", "Mirev"], "color": 0x4a3a8a, "wants": ["transfo", "feu", "lumiere", "feufollet", "vitalite"]},
]
const ORDER_PAY := {"soin": 26, "lumiere": 22, "givre": 28, "feu": 32, "transfo": 38, "vitalite": 48, "feufollet": 50}
const BUYER_NAMES := ["Agathe", "Basile", "Clémence", "Jorn", "Ilse", "Pim", "Odile", "Fritz"]


static func ing_states(id: String) -> Array:
	return ING[id].states if ING.has(id) else ["whole"]


static func recipe(id) -> Dictionary:
	return RECIPES.get(id, {})
