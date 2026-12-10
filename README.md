# Potion Craft — La boutique et son jardin (version 6, Godot)

Cette version reprend dans **Godot 4.7** le jeu de la version 3 (`demo-vision-personnelle/`, « L'Apothicaire
d'Astréval »), en **mode libre uniquement**. On fait tourner une apothicairerie : fabriquer les potions, les
vendre au comptoir et sur le rayon, cultiver le jardin de derrière. On ne sort jamais dans la ville. La rue reste
visible par les fenêtres et la porte, mais c'est un décor. Il n'y a plus d'histoire.

Le projet a été créé à partir d'une copie de `potion-craft-vr/` (Godot 4.7, rendu Mobile, configuration OpenXR
conservée). Les dossiers `potion-craft-vr/`, `demo/`, `demo-laboratoire-endormi/` et `demo-vision-personnelle/`
n'ont pas été modifiés (voir §6).

---

## v6.3 — tout se commande au registre, argent infini pour les tests (10 décembre 2026)

- **Le jeu se suffit à lui-même** : le jardin donne les plantes gratuitement (une graine rendue à chaque
  récolte), Dorn le marchand ambulant passe régulièrement dans la boutique, et la caisse du registre livre tout.
- **Commande au registre classée par catégorie** (onglets) : Plantes (y compris menthe ardente et
  lichen-lanterne), Minéraux et raretés, Graines (y compris les graines hybrides), Fioles vides, **Potions
  finies**. Le panier garde les quantités de toutes les catégories ; le compteur de l'onglet indique combien de
  lots y sont choisis.
- **Livraison sur le comptoir, rangement magique** : le coursier se place devant le comptoir et y pose la caisse
  (plus au sol). Un clic l'ouvre : chaque objet en sort et s'envole tout seul, en tournant, jusqu'à sa place :
  ingrédients dans leur bocal, fioles dans la caisse à bouteilles, graines dans le **nouveau coffret à graines**
  (près de la porte du jardin, un sachet visible par espèce en stock), potions finies sur l'étagère à potions.
  Le stock augmente à l'arrivée de chaque objet ; on n'a rien à ranger soi-même.
- **Potions finies commandées** : elles arrivent bouchées (qualité « bonne ») sur l'étagère à potions, ou à
  côté de la caisse si l'étagère est pleine.
- **Argent infini (provisoire, pour tester)** : activé par défaut (`Data.ECON.infinite_money = true`). La caisse
  affiche « ∞ écus (argent infini, test) », rien ne la débite, et les trois améliorations s'achètent tout de
  suite au registre. Pour retrouver l'économie normale : mettre `infinite_money` à `false` dans
  `game/core/data.gd`, ou lancer avec `godot --path . -- --argent=normal`. Les tests automatiques gardent
  l'économie normale (ils vérifient les débits), sauf le scénario `money`.
- Tests : nouveau scénario `money` ; `supply` vérifie que tout est commandable, la caisse posée sur le
  comptoir, le rangement à l'arrivée et la livraison de potions et de graines. `--test=all` : 124 contrôles,
  0 échec. Captures de la livraison : `godot --path . -- --test=delivery --shots=DOSSIER`.

## v6.2 — éclairage stable (10 décembre 2026)

- **Gants magiques** : le sorcier n'a pas de bras — plus de main de peau ni de manche, seulement des gants
  violets flottants à revers doré (PC et VR).
- **Couteau** tenu par le manche, lame vers l'avant (avant : la main tenait la lame).
- **Porte d'entrée** : le soubassement de pierre ne barre plus le bas de la porte.
- **Hotte au-dessus du chaudron** fermée (on voyait au travers par-dessous).
- **Étagère à potions** (derrière le chaudron) ouverte : ce n'est plus un bloc qui ressemble à une armoire fermée.
- **Armoire à ingrédients** : bocaux remontés au-dessus de l'établi (1,0 / 1,45 / 1,9 m) et prise possible
  depuis le devant de l'établi (portée 2,9 m) ; sacs et caisse en bas.
- **Mur est** (ancien miroir) : tableau, étagère de livres et flacons, appliques.
- **Formules vocales FR et DE** : les deux langues sont toujours acceptées ; sans reconnaisseur allemand
  Windows, le reconnaisseur français est utilisé avec les formules allemandes écrites « à la française ».
  Test : 5/5 formules reconnues dans chaque langue. Pour une meilleure reconnaissance allemande : Windows →
  Heure et langue → Langue → Deutsch → Options → « Reconnaissance vocale ».
- **Vraie cause du « la lumière s'éteint quand je bouge la souris »** : la « vignette de confort » était un voile
  noir plein écran à 55 % affiché à chaque mouvement de souris / flèches → l'image perdait la moitié de sa
  luminosité puis revenait. Retirée (et son option dans les Réglages). Test de non-régression : `--test=lightpan`.
- **Plus de lumière qui « s'allume / s'éteint »** : l'ambiance et la lampe de l'établi ne dépendent plus
  de la zone du joueur (boutique / jardin / rue). Avant, franchir une porte faisait sauter la lumière.
  Le clavier n'y était pour rien (déplacement lu par position physique : WASD = ZQSD, QWERTZ OK).
- **Rayons de soleil retirés** (projecteurs des fenêtres + faisceaux additifs).
- Feu du chaudron : scintillement doux (plus de valeur aléatoire à chaque image), allumage progressif.
- Lampe : transitions douces (rénovation, dégâts).

## v6.1 — changements (10 décembre 2026)

- **Luminosité** baissée (exposition, soleil, lumière ambiante et rayons des fenêtres) et réglable :
  Réglages → « Luminosité ».
- **Miroir retiré.**
- **Carafe** : à la fontaine, on remplit en cliquant ou en maintenant le clic (filet d'eau visible) ; la carafe se
  place sous le robinet ; maintenir le clic en visant un objet qui ne reçoit pas de liquide (fontaine, planche…)
  ne renverse plus rien (avant, la carafe se vidait). En VR, tenir la carafe sous le robinet suffit à viser la
  fontaine ; gâchette = remplir. On ne renverse qu'en versant dans le vide.
- **Affichage dans le casque** : anticrénelage MSAA 4x et pleine résolution 3D en VR ; matières procédurales
  anti-scintillement (les motifs fins se lissent au loin) ; le panneau d'interface VR est petit et en bas du
  champ de vision pendant le jeu, et revient en grand face au joueur quand un menu, le grimoire ou un dialogue
  est ouvert ; texte du panneau sans flou de mipmaps.
- Nouveau scénario de test `jug` (5 contrôles). Suite complète : 110 / 110 en français.
- `AGENTS.md` (reprise par un autre agent / un autre casque) et `lancer_vr.cmd`.

---

## 1. Ouvrir et lancer

**Avec l'éditeur** : ouvrir `project.godot` dans **Godot 4.7.2** (version utilisée pour le développement), puis
lancer le projet (F5). Au premier lancement, Godot importe les fichiers, ce qui prend quelques secondes.

**En ligne de commande** (depuis ce dossier) :

```
godot --path .                       jouer (écran d'accueil, choix de la langue)
godot --path . -- --lang=de          démarrer en allemand
godot --path . --xr-mode on          essayer avec un casque OpenXR (voir §7)
```

La langue se change aussi sur l'écran d'accueil et dans le menu pause. Le choix est mémorisé.

**Scénarios de vérification** (voir §6) :

```
godot --headless --path . --fixed-fps 60 -- --test=all
godot --headless --path . --fixed-fps 60 -- --test=recipes        (un seul scénario)
godot --path . --gpu-index 1 -- --test=perf                       (mesure avec affichage, carte n° 1)
```

---

## 2. Commandes (clavier + souris)

| Touche | Action |
|---|---|
| **ZQSD** (AZERTY) / **WASD** (QWERTY, QWERTZ) | marcher. **Maj** : courir |
| **souris** | regarder. Cliquer dans la scène capture la souris ; on peut aussi utiliser les **flèches** |
| **clic** | agir sur ce que vise le réticule : prendre, poser, couper, écraser, parler, acheter, planter, récolter… |
| **maintenir le clic** | verser (cruche, bouteille débouchée), remuer (cuillère au-dessus du chaudron : faire tourner la souris), appliquer une potion à la marionnette |
| **A** (AZERTY) / **Q** (QWERTY, QWERTZ) | poser ce qu'on tient. Les outils retournent à leur place, les bouteilles au râtelier |
| **C** | retirer / remettre le bouchon |
| **F** | boire (seule la potion de clonage se boit) |
| **B** | grimoire : recettes (bouton « Préparer »), jardin et fusions, sorts, journal |
| **L** | registre du comptoir : comptes, commande d'une caisse, améliorations |
| **G** | menu des sorts. **V** : prononcer un sort (écoute de 6 s) |
| **I** | inventaire |
| **H** | aide (commandes, règles, crédits) |
| **R** | recentrer la vue. **Tab** : curseur libre |
| **1 à 9**, **Espace**, **Entrée** | choisir une réponse, faire avancer un dialogue |
| **Échap** / **P** | pause (langue, réglages, recommencer). Réglages : volumes, sensibilité, champ de vision, résolution 3D, ombres détaillées |
| **F3** | compteur de performances |

Le jeu lit les touches par leur **position** sur le clavier. Les déplacements tombent donc sous les mêmes doigts
quelle que soit la disposition. Les textes du jeu affichent le nom réel de la touche « poser » selon le clavier
(A en AZERTY).

---

## 3. Par rapport à la version 3

### Conservé, à l'identique dans les règles

- **La boutique et tout l'artisanat.** Recettes à étapes ordonnées, avec **un seul moteur de validation** pour
  le joueur, le clone et les sorts (`game/core/craft.gd`). On y trouve :
  - découpe au couteau et broyage au pilon, visibles étape par étape ;
  - chauffe au levier, sens et vitesse du mélange ;
  - qualité (parfaite / bonne), mélanges gâchés et vanne de vidange ;
  - mise en bouteille, bouchons, versement.
- **Huit recettes**, dont **deux qui demandent une autre potion** : « Élixir de vitalité » (on verse une potion
  de soin) et « Feu follet » (on verse une potion de lumière). La bouteille est débouchée puis versée dans le
  chaudron en maintenant le clic. Une potion versée hors de son étape est refusée.
- **Variantes d'ingrédients.** Le lichen-lanterne peut remplacer le champignon (lumière) et la feuille ardente
  le piment (feu).
- **Coin d'essai** : la marionnette montre l'effet de chaque potion, le brasero s'allume avec l'élixir de feu, un
  levier remet tout à zéro.
- **Le clone** (potion de clonage, touche F). Il remue dans le bon sens et gère la chauffe, avec les mêmes règles
  que le joueur.
- **Les sorts** : Aqua, Couteau, Cuillère, Mélange, Rangement. On les lance au menu (G) ou à la voix (V) ; les
  deux passent par la même validation.
- **Le jardin derrière la porte du fond** : six parcelles, plantation (choix de la graine), arrosoir rempli au
  puits, croissance en trois stades, récolte (la graine est rendue), et un greffoir qui fusionne deux graines.
- **Les clients** entrent par la porte de la rue.
  - Commande au comptoir, sans urgence avant acceptation. Paiement à la livraison, jamais deux fois.
  - Acheteurs du rayon de vente : une bouteille, un paiement.
  - Une mauvaise livraison compte une plainte ; le client lésé revient se plaindre plus tard (40 s).
  - Confiance et plaintes ; à 5 plaintes, représailles puis Game Over (avec les causes) et « Recommencer ».
- **Les trois améliorations** (rénovation, achat du bâtiment, enseigne de la ville). L'inspecteur de la guilde
  vient les proposer ; on peut aussi les acheter plus tard au registre.
- **Les volets** s'ouvrent sur la rue : façades, étals, passants, lumière qui entre.

### Supprimé

- **Tout l'extérieur jouable.** Le joueur est arrêté sur le seuil de la porte d'entrée ; les clients, eux, la
  franchissent. Les fenêtres sont infranchissables. La rue, l'avenue, le marché, la guilde, la porte de la ville
  et la forêt de la v3 n'existent plus comme lieux. Il reste une rue de décor, vue de l'intérieur.
- **Le jardin est clos** : murs de la boutique, clôture et haie. Le paysage au-delà est un décor.
- **Toute l'histoire** : Éliane, la mère, la lettre, le médaillon, l'expédition, la potion de souvenirs, les
  chapitres et la fin. Le jeu est en mode libre dès le départ. Les textes ont été régénérés pour ne garder que
  les clés utilisées ; un contrôle cherche les noms de l'histoire dans les deux langues (§6).
- Les outils de la v3 propres au navigateur : pilote automatique, mode tournage, panneau de débogage, radar de
  récolte.

### Ajouté ou changé en v6

- **Approvisionnement sans sortir** (§4) : marchand ambulant dans la boutique, caisse commandée au registre,
  réserve de secours en fioles.
- **Nouvelles plantes de jardin** pour que chaque plante ait une source : champignon (spores), mousse, baie. Une
  seconde fusion au greffoir : champignon + mousse → lichen-lanterne.
- **Sons de bibliothèque** repris de la v3 (`audio/`, voir CREDITS.md) :
  - musique de la boutique et du jardin ; ambiance d'oiseaux et de vent au jardin ; feu et bulles près du chaudron ;
  - **rumeur de la rue étouffée** par un filtre passe-bas qui s'ouvre quand les volets ou la porte s'ouvrent.
  - Les bruits d'actions sont synthétisés par le jeu.
- **Reconnaissance vocale hors ligne** avec celle de Windows (System.Speech). La v3 utilisait celle du
  navigateur.
- **VR facultative** par OpenXR (§7).
- ~~Miroir~~ : retiré en v6.1 (coûteux, surtout en VR).

---

## 4. Approvisionnement et économie

Chaque ingrédient s'obtient **dans la boutique ou au jardin**. Le scénario `supply` le vérifie à partir des
données du jeu.

| Ingrédient | Jardin | Marchand (Dorn) | Caisse au registre |
|---|---|---|---|
| eau | fontaine de la boutique (gratuite) | | |
| champignon, mousse, baie, menthe, racine, piment | oui (graines au départ, chaque récolte rend la graine ; la menthe repousse) | graines (2 écus) | oui (2 par ligne) |
| cristal, miroir, écaille, plume | | oui (6 à 10 écus) | oui (7 à 11 écus) |
| feuille ardente, lichen-lanterne | fusions au greffoir (menthe + piment ; champignon + mousse) | | |
| fioles vides | | 3 pour 3 écus | 4 pour 4 écus |

- **Dorn**, le marchand ambulant, passe *dans* la boutique : première visite vers 50 s, puis toutes les 150 à
  190 s, pendant 80 s. On lui parle pour ouvrir sa hotte.
- **La caisse** se commande au registre (L, ou le registre sur le comptoir) : 4 écus de frais plus les articles.
  Un coursier la dépose à l'intérieur au bout de 45 s ; un clic la déballe.
- **Réserve de secours.** Si on n'a ni fiole, ni bouteille vide, ni de quoi en acheter, la caisse à bouteilles
  donne 2 fioles (au plus une fois toutes les 2 minutes). On n'est jamais bloqué.

**Équilibre.** Prix d'achat, aux tarifs les moins chers et une fiole comprise, comparés à ce que rapporte la
potion :

| Potion | Coût si tout est acheté | Commande au comptoir | Rayon (bonne qualité) |
|---|---|---|---|
| Soin | ≈ 6 (1 avec le jardin) | 26 | 16 |
| Lumière | ≈ 4,5 (1 avec le jardin) | 22 | 14 |
| Givre | ≈ 9,5 (7 avec le jardin) | 28 | 18 |
| Feu | ≈ 13,5 (10 avec le jardin) | 32 | 24 |
| Transformation | ≈ 13,5 (11 avec le jardin) | 38 | 30 |
| Vitalité (soin versé) | ≈ 9,5 | 48 | 36 |
| Feu follet (lumière versée) | ≈ 14 | 50 | 38 |

Une qualité parfaite paie ×1,2 en commande et ×1,3 au rayon. On démarre avec 30 écus, quelques ingrédients et
deux graines de chaque plante. Les améliorations coûtent 50, 110 et 180 écus.

**Se refaire.** Le scénario `recover` part de 0 écu, sans aucun ingrédient, sans fiole ni bouteille. Il
arrose, récolte au jardin, prend les fioles de secours, brasse une potion de soin et la livre : l'argent revient
sans aucune dépense.

---

## 5. Fichiers

```
project.godot, export_presets.cfg, openxr_action_map.tres   configuration (repris de potion-craft-vr, adaptés)
game/main.gd, main.tscn        assemblage, touches, miroir, éclairage, VR
game/core/                     pc.gd (services communs, textes, temps de jeu), data.gd (toutes les valeurs
                               réglables), craft.gd (moteur des recettes), item.gd, inter.gd, slot.gd
game/world/                    world.gd (boutique, rue de décor, jardin clos, collisions), items.gd (objets,
                               postes de travail, bouteilles, versement)
game/npc/                      personnages, clients, passants
game/player/player.gd          joueur (clavier + souris, et VR)
game/systems/                  game (économie, plaintes, Game Over, améliorations), garden, clone, spells
                               (menu et voix), supply (marchand, caisse, secours), effects (marionnette),
                               audio (sons de bibliothèque, filtre de la rue, sons synthétisés)
game/ui/ui.gd                  interface (HUD, dialogues, grimoire, registre, réglages)
game/tests/                    scénarios de vérification (tests.gd) et contrôle de chargement des scripts
lang/fr.json, lang/de.json     textes (mêmes clés)
audio/                         musiques et ambiances de bibliothèque (voir CREDITS.md)
addons/godotopenxrvendors/     chargeurs OpenXR (repris de potion-craft-vr)
```

---

## 6. Vérifications réellement effectuées

Tout ce qui suit a été **exécuté** le 2 décembre 2026 avec Godot 4.7.2 (version officielle), sous Windows 11
(Intel Core i7-13650HX, Intel UHD « RaptorLake-S Mobile Graphics », NVIDIA RTX 4060 Laptop). Rien n'a été
essayé avec un casque VR ni avec un vrai micro.

### 6.1 Chargement et lancement

- **Chargement de tous les scripts** : `game/tests/check_scripts.tscn` charge les 25 scripts. Résultat :
  25 vérifiés, 0 en échec.
- **Lancement avec affichage** (carte Intel puis NVIDIA, écran d'accueil puis fermeture) : aucune erreur ni
  avertissement de script dans la sortie de Godot. Le seul avertissement restant vient de la configuration
  OpenXR héritée de `potion-craft-vr/` (« Property not found: xr/openxr/extensions/hand_tracking »).
- **Fermeture de la fenêtre** (message Windows WM_CLOSE envoyé à la fenêtre du jeu, comme un clic sur la croix) :
  le jeu se ferme en moins de 5 s, sans message de fuite. Le bouton « Quitter » du menu appelle la même
  fonction de sortie que les scénarios, mais il n'a pas été cliqué lors de ces essais.
- **Fermeture sans affichage** (`--headless`) : code de sortie 0, et Godot ne signale plus aucun objet ni
  aucune ressource non libérés (vérifié avec `--verbose` sur les deux suites complètes). Le même avertissement
  `hand_tracking` apparaît, sans autre message.

### 6.2 Scénarios joués automatiquement (`game/tests/tests.gd`)

Le testeur **joue comme une personne**. Il se place, tourne la caméra vers l'objet, et le jeu vérifie que le
réticule le vise réellement (rayon, portée, rien entre les deux). Ensuite il clique ou maintient le clic.
Remuer se fait en faisant tourner la cuillère au-dessus du chaudron, comme avec la souris. Les attentes sont en
temps de jeu. Au début des scénarios de fabrication, le stock est complété (c'est annoncé dans la sortie) ;
l'approvisionnement est vérifié à part (« supply », « garden », « recover »).

Commande : `godot --headless --path . --fixed-fps 60 -- --test=all` (ajouter `--lang=de` pour l'allemand).

**Résultat, dernière exécution complète (après toutes les corrections) :**

| Langue | Contrôles réussis | Échecs | Code de sortie | Durée |
|---|---|---|---|---|
| français (`--lang=fr`) | 105 / 105 | 0 | 0 | 168 s |
| allemand (`--lang=de`) | 105 / 105 | 0 | 0 | 88 s |

Répartition (identique dans les deux langues) : boot 5, door 7, recipes 14, mannequin 8, clone 5, spells 7,
customers 13, supply 9, garden 15, recover 4, upgrades 9, lang 6, gameover 3. Chaque scénario se joue dans la
langue demandée. Notes de la sortie : « stock complété » au début des scénarios de fabrication. Pour la voix :
seul le module de reconnaissance `fr-FR` est installé ; la voix allemande est donc **non vérifiée**, et c'est écrit
comme tel dans la sortie, sans être compté comme réussi. La durée varie avec la charge de la machine.

| Scénario | Ce qui est vérifié |
|---|---|
| `boot` | la boutique est construite, le joueur est dedans, les passants marchent dans la rue, les sons de bibliothèque sont chargés |
| `door` | le joueur avance 6 s vers la porte ouverte : il reste dans la boutique. Même chose en glissant en biais le long de la façade et contre une fenêtre. La porte s'ouvre à l'approche. Un client entre bien par la porte. Les deux volets s'ouvrent et la rumeur de la rue devient audible (filtre passe-bas ouvert) |
| `recipes` | les **8 recettes** de bout en bout, toutes en qualité parfaite. Vitalité utilise une potion de soin et Feu follet une potion de lumière, prises au râtelier, débouchées et versées. Variantes lichen (lumière) et feuille ardente (feu). Aucune dépense cachée. Une potion versée hors de son étape est refusée ; un ingrédient étranger gâche le mélange ; la vanne vide le chaudron |
| `mannequin` | effet visible sur la marionnette pour lumière, givre, transformation, soin, vitalité et feu follet ; le brasero s'allume avec l'élixir de feu ; le levier remet tout à zéro |
| `clone` | la potion de clonage est fabriquée puis bue. Le double apparaît, allume la chauffe tout seul, remue dans le bon sens puis éteint la chauffe. La potion de soin faite avec lui est parfaite |
| `spells` | menu des sorts (G) : Aqua amène la cruche. Formule reconnue sous forme de texte (même chemin que la voix) : Couteau. Une formule inconnue ne fait rien. Rangement remet la cuillère à sa place ; Mélange remue seul jusqu'à la fin de l'étape. **Voix (Windows, sans micro)** : la phrase « couteau viens à moi » est synthétisée en WAV par la voix française de Windows, puis reconnue par le même script que le jeu et le sort est lancé. L'allemand n'a pas pu être vérifié : aucun module de reconnaissance allemand n'est installé sur la machine |
| `customers` | un client entre et attend au comptoir, sans urgence avant acceptation. Conversation, acceptation, livraison payée. Une seconde livraison au même client n'est pas payée. Une mauvaise livraison compte une plainte, et le client revient se plaindre au bout du délai (pas avant). Un acheteur du rayon achète une bouteille et paie une seule fois (aucun paiement en plus 20 s après) |
| `supply` | Dorn entre dans la boutique et on lui achète un cristal. La caisse est commandée au registre (frais et prix débités), le coursier la dépose à l'intérieur, on la déballe et le stock augmente. Réserve de secours : 2 fioles sans fiole ni argent. Chaque ingrédient a une source dans la boutique ou au jardin |
| `garden` | on entre à pied par la porte du fond. Quatre essais de course de 6 s contre les murs et la clôture : on reste dans le jardin. Arrosoir, puits, arrosage, choix de la graine, plantation, croissance jusqu'à maturité, récolte (graine rendue). Greffoir : menthe + piment → graine ardente, champignon + mousse → spores de lichen |
| `recover` | départ à 0 écu, sans ingrédient, sans fiole ni bouteille. Jardin, fioles de secours, potion de soin parfaite, livraison : on regagne de l'argent |
| `upgrades` | l'inspecteur propose la rénovation, achetée sur place : 50 écus débités une fois, étagère haute et places de râtelier en plus. L'achat du bâtiment est remis à plus tard (rien n'est débité), puis acheté au registre, et la plaque apparaît. Avec l'enseigne de la ville, les bannières s'affichent et la foule se rassemble **dans la rue**, tandis que le joueur reste dans la boutique |
| `lang` | mêmes 517 clés en français et en allemand, aucune vide. Toutes les recettes, ingrédients, espèces et sorts ont un nom. Toutes les clés écrites dans les scripts existent dans les deux langues. Aucun nom de l'histoire (Éliane, mère, médaillon, expédition, forêt, souvenirs, Mutter, Erinnerung…). L'interface passe bien en allemand |
| `gameover` | une cinquième plainte mène aux représailles puis à l'écran de fin, avec ses causes. « Recommencer » remet une partie neuve |

En plus, une recherche dans le code, les scènes et les textes ne trouve aucun nom de l'histoire de la v3.

### 6.3 Images (avec affichage, carte Intel UHD)

`--test=shots` enregistre des captures :
- intérieur volets fermés et ouverts ;
- rue vue par une fenêtre et par la porte ouverte ;
- établi, chaudron, jardin, miroir ;
- HUD avec la cruche en main, grimoire, registre, dialogue de commande, aide, grimoire en allemand.

Elles ont été regardées une à une. Elles ont fait corriger :
- le placement du HUD (réticule et bandeau du bas mal ancrés) ;
- le miroir : il se filmait lui-même (erreur Vulkan), la glace dépassait du cadre, une partie du mur apparaissait
  dans le reflet ;
- le registre, qui débordait de l'écran ;
- la ponctuation allemande (« Wirkung : » devenu « Wirkung: »).

### 6.4 Performances mesurées (`--test=perf`, avec affichage, 1280 × 720)

Machine : portable, Intel Core i7-13650HX, sur secteur. Carte mesurée : **Intel UHD (« RaptorLake-S Mobile
Graphics Controller », choisie avec `--gpu-index 1`)**, rendu Vulkan Mobile, fenêtre de 1280 × 720. Cinq vues,
5 s chacune, après un temps de chauffe. La sortie complète donne aussi les appels de dessin et les triangles.

**Réglages par défaut** (résolution 3D automatique à 80 % sur une carte intégrée, ombres détaillées,
synchronisation verticale active, écran 165 Hz). Deux passes :

| Vue | Images/s (passe 1 / passe 2) | Image la plus lente |
|---|---|---|
| boutique, vue du comptoir | 60,2 / 61,3 | 33 ms |
| boutique, volets ouverts | 60,4 / 60,9 | 33 ms |
| rue vue par la porte ouverte | 62,2 / 62,8 | 33 ms |
| jardin | 79,4 / 80,8 | 25 ms |
| devant le miroir | 65,2 / 66,6 | 31 ms |

**Marge, sans synchronisation verticale** (trois passes alternées) :
- à 100 % de résolution 3D : de 32 à 64 images/s selon la vue et la passe ;
- à 75 % : de 46 à 93 images/s.

Les écarts entre passes sont importants (jusqu'à ±30 %) : la carte intégrée partage l'alimentation et la chaleur
avec le processeur. Réduire les ombres du soleil (case « Ombres détaillées ») n'a rien changé de mesurable. Sur la
même machine, la NVIDIA RTX 4060 donne de 270 à 470 images/s : sur l'Intel, c'est donc la carte graphique qui
limite, pas la logique du jeu.

En résumé : **sur cette Intel UHD, le jeu tourne autour de 60 images/s avec les réglages par défaut** et
au-dessus de 30 images/s en toute vue même à pleine résolution. Des à-coups isolés de 25 à 40 ms restent possibles.

### 6.5 Dossiers protégés

Les empreintes SHA-256 de tous les fichiers de `potion-craft-vr/` (4 577 fichiers), `demo/` (37),
`demo-laboratoire-endormi/` (8) et `demo-vision-personnelle/` (40) ont été relevées au début du travail puis à la
fin, et comparées. Résultat : **les quatre dossiers sont identiques** (mêmes fichiers, mêmes
empreintes ; comparaison faite après la dernière modification du projet). Les huit fichiers de `audio/` ont la même empreinte que leurs
originaux de `demo-vision-personnelle/audio/`.

### 6.6 Défauts trouvés et corrigés grâce à ces vérifications

- Verser une potion dans le chaudron s'arrêtait à mi-bouteille : le niveau était contrôlé à chaque image au lieu
  du seul début. Vitalité et Feu follet étaient donc impossibles.
- Le grimoire plantait sur les recettes qui demandent une potion.
- La clé de texte « passer » (nom des passants) manquait.
- L'aide française annonçait « Q » pour poser. Sur un clavier AZERTY, c'est la touche A : le nom affiché
  s'adapte désormais au clavier.
- Les erreurs de rendu du miroir, le HUD et le registre décrits au §6.3.
- Des objets n'étaient pas libérés (avertissements de Godot à la fermeture, jusqu'à ~290 objets) :
  - les fonctions des objets retirés et des clients partis sont effacées ;
  - une animation ou une minuterie terminée lâche ses fonctions (le sort Mélange gardait sinon son propre cycle) ;
  - à la fermeture, le son est coupé et la pause levée, puis le jeu attend un court instant avant de quitter.

---

## 7. Réalité virtuelle

La VR est **facultative et n'a pas été testée avec un casque**. OpenXR est désactivé par défaut dans
`project.godot`, ce qui garde un démarrage rapide au clavier et à la souris. On l'active au lancement avec
`--xr-mode on`.

**Si un casque est détecté, le jeu prévoit ceci** (code écrit, non essayé) :
- vue dans le casque ;
- l'interface sur un panneau flottant devant le joueur, pointé par la manette droite ;
- visée au rayon de la manette droite, avec les mêmes règles que le réticule ;
- manette droite : gâchette = agir (maintenir = verser / remuer), poignée = poser, A = bouchon, B = boire ;
- manette gauche : stick = marcher, Menu = pause, X = sorts, Y = grimoire, gâchette = voix, clic du stick = ranger ;
- stick droit = rotation par crans de 30°.

Les noms d'actions utilisés existent dans `openxr_action_map.tres`, repris de `potion-craft-vr/`.

**Ce qui a réellement été essayé.** Lancement avec `--xr-mode on` sur la machine de développement, où le moteur
OpenXR actif est celui de Meta Horizon Link (Oculus 1.208), **sans casque branché**. Godot crée l'instance
OpenXR, ne trouve pas de casque (`XR_ERROR_FORM_FACTOR_UNAVAILABLE`), puis le jeu démarre normalement en mode
écran, sans erreur de script.

**Ce qui n'a pas été testé du tout** :
- l'image dans un casque, le confort et l'échelle ;
- les manettes, le panneau d'interface en VR ;
- les performances en VR ;
- l'export pour Meta Quest : le préréglage d'export est conservé et renommé « non testé ».

---

## 8. Limites connues

- **VR non testée avec un casque** (§7). Les gestes restent ceux de la souris transposés à la manette
  (viser, cliquer, maintenir) ; aucune reconnaissance de gestes réels (remuer en tournant la main, verser en
  inclinant) n'a été faite ni validée.
- **Voix** : la reconnaissance utilise celle de Windows (System.Speech), hors ligne. Elle ne fonctionne que sous
  Windows et dans les langues dont le module est installé. Sur la machine de développement, seul le français l'est ;
  en allemand, le jeu le signale et le menu des sorts (G) reste disponible. Elle a été vérifiée sur une phrase
  synthétisée, **pas avec un vrai micro**.
- **Performances sur Intel UHD** : jouable mais pas fluide partout à pleine résolution (§6). Le jeu baisse
  d'office la résolution 3D à 80 % sur une carte intégrée ; on peut la régler (Réglages → Résolution 3D) et
  alléger les ombres.
- Les **sons d'actions** sont synthétisés par le jeu : corrects mais simples. Seules les musiques et ambiances
  viennent d'une bibliothèque.
- La **rue** est un décor : les passants y circulent, mais on ne peut ni y aller ni y interagir, sauf
  avec les clients et Dorn, qui entrent dans la boutique.
- La **disposition des touches** est lue par position physique. Les déplacements sont donc ZQSD en AZERTY et
  WASD en QWERTY/QWERTZ, et « poser » est A en AZERTY (le jeu affiche la bonne lettre). Les autres raccourcis
  (B, C, F, G, H, I, L, R, V) sont à la même place sur les trois dispositions.
- Les scénarios automatiques jouent comme un joueur (viser, cliquer, maintenir), mais avec une visée parfaite et
  un stock complété au début des scénarios de fabrication ; ils ne remplacent pas un essai par une personne.
