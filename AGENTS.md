# AGENTS.md — à lire en premier

Ce fichier s'adresse à un agent (ou une personne) qui reprend ce projet sur une autre machine, avec un autre
casque VR. Il dit ce qu'est le projet, comment le lancer, comment le vérifier et ce qu'il ne faut pas casser.
Le détail complet est dans `README.md` ; les licences dans `CREDITS.md`.

## Le projet en bref

- **Potion Craft — La boutique et son jardin (version 6)** : cours INF2557 Virtual Reality.
- Jeu Godot **4.7** (testé avec **4.7.2-stable**), rendu **Mobile**, physique **Jolt**, VR par **OpenXR**.
- On tient une apothicairerie : fabriquer des potions au chaudron (recettes à étapes), servir les clients qui
  entrent, vendre au rayon, cultiver le jardin derrière la boutique. Mode libre, sans histoire.
- On ne sort jamais dans la rue : elle est visible par les fenêtres et la porte, mais c'est un décor.
- Textes en français et en allemand (`lang/fr.json`, `lang/de.json`, **mêmes clés obligatoires**).
- Tout le code est en GDScript, sans scène éditée à la main : `game/main.gd` construit le monde par le code.

## État (v6.3, 10 décembre 2026)

v6.3 : tout se commande au registre (onglets par catégorie, potions finies comprises), la caisse est posée
sur le comptoir et s'ouvre en rangeant tout par magie (coffret à graines ajouté), et **argent infini
activé provisoirement pour les tests** (`Data.ECON.infinite_money` ; `-- --argent=normal` pour l'économie
normale). Voir « v6.3 » en tête du README.


Luminosité baissée et réglable, miroir retiré, bug de la carafe corrigé, affichage VR amélioré (MSAA 4x,
matières anti-scintillement, panneau d'interface repositionné) : voir « v6.2 » et « v6.1 » en tête du README. Ces
changements VR ont été vérifiés sans casque (tests automatiques et rendu à l'écran) : **à essayer dans le
casque** en premier.

## Lancer

Prérequis : Godot 4.7.x pour Windows (version « console » conseillée, pour voir les messages).
Dans les commandes ci-dessous, `godot` = le chemin de l'exécutable Godot.

| Pour… | Commande (depuis ce dossier) |
|---|---|
| jouer au clavier et à la souris | `godot --path .` |
| ouvrir l'éditeur | `godot --path . -e` (au premier lancement, Godot importe les fichiers : quelques secondes) |
| jouer en allemand | `godot --path . -- --lang=de` |
| jouer avec l'économie normale (pas d'argent infini) | `godot --path . -- --argent=normal` |
| **jouer en VR (casque Meta Quest relié au PC)** | `godot --path . --xr-mode on` |
| VR + une potion de chaque type sur l'étagère (pour tester les effets) | `godot --path . --xr-mode on -- --potions` |
| tous les tests automatiques | `godot --headless --path . --fixed-fps 60 -- --test=all` |

Sous Windows, `lancer_vr.cmd` lance la VR : il prend Godot dans la variable d'environnement `GODOT` ou le
cherche dans le `PATH`.

### VR sur PC (Meta Quest via Link ou Air Link) — la façon dont le projet a été essayé

1. Installer **Meta Horizon Link** (ex-« Oculus ») sur le PC et le définir comme **runtime OpenXR actif**
   (Paramètres → Général → OpenXR Runtime).
2. Dans le casque : Paramètres rapides → Link (ou Air Link) → choisir ce PC → Lancer.
3. Sur le PC : `godot --path . --xr-mode on`. La console doit afficher « [v6] OpenXR initialisé : mode VR actif ».
   Sans casque détecté, le jeu démarre normalement à l'écran (pas d'erreur).

Un autre casque PC-VR devrait marcher pareil si son runtime OpenXR est le runtime actif. Les manettes déclarées
dans `openxr_action_map.tres` sont : Meta Touch, Pico 4, contrôleur générique Khronos, et les mains. Pour une
autre marque (Valve Index, HTC Vive…), il faut sans doute ajouter son profil d'interaction dans
`openxr_action_map.tres` (éditeur → onglet OpenXR Action Map). Rien de cela n'a été essayé.

### Commandes en VR

- Manette **droite** : viser au rayon ; gâchette = agir (maintenir = verser / remuer) ; poignée = poser ;
  A = bouchon ; B = boire ; stick = rotation par crans de 30°.
- Manette **gauche** : stick = marcher ; Menu = pause ; X = sorts ; Y = grimoire ; gâchette = voix ;
  clic du stick = ranger.
- L'interface (HUD, menus, grimoire) s'affiche sur un panneau flottant devant le joueur, pointé à la manette
  droite.

### Quest en autonome (APK)

Préréglage d'export « Meta Quest » dans `export_presets.cfg` (sortie `build/potion-craft-v6.apk`). Il faut le
modèle de compilation Android (Projet → Installer le modèle de compilation Android, crée `android/`), le SDK
Android et un JDK configurés dans l'éditeur. `android/` et `build/` ne sont pas versionnés (trop lourds,
régénérables). Cette voie est la moins éprouvée.

## Vérifier avant de livrer

- `godot --headless --path . --fixed-fps 60 -- --test=all` doit finir avec **0 échec** et le code de sortie 0
  (ajouter `--lang=de` pour l'allemand). Scénarios : boot, door, recipes, mannequin, clone, spells, customers,
  supply, garden, recover, upgrades, lang, gameover (`game/tests/tests.gd`).
- `godot --headless --path . game/tests/check_scripts.tscn` charge tous les scripts.
- `godot --path . -- --test=shots` enregistre des captures pour un contrôle visuel.
- `godot --path . -- --test=inspect --shots=DOSSIER` : captures de contrôle (portes, hotte, mur est, armoires, couteau).
- Voix : `--test=spells` vérifie les 5 formules en FR et en DE (synthèse vocale Windows → même script que le jeu).
- `godot --path . --fixed-fps 60 -- --test=lightpan` (rendu, pas `--headless`) : l'image ne doit pas
  s'assombrir quand la souris bouge, et l'éclairage ne doit pas changer quand la tête tourne.
- En VR, rien ne remplace un essai dans le casque : le dire clairement quand il n'a pas été fait.

## Carte du code

```
game/main.gd             assemblage, touches, éclairage et environnement, VR (_try_xr)
game/core/               pc.gd (autoload « PC » : textes, temps de jeu, options de lancement),
                         data.gd (recettes, prix, réglages), craft.gd (moteur unique des recettes)
game/world/world.gd      boutique, rue de décor, jardin clos, collisions
game/world/items.gd      objets, postes de travail, cruche, bouteilles, versement
game/player/player.gd    joueur clavier-souris et VR (rayon, panneau d'interface, mains)
game/systems/            économie et plaintes, jardin, clone, sorts, approvisionnement, marionnette, audio
game/ui/ui.gd            HUD, dialogues, grimoire, registre, réglages
game/tests/              scénarios automatiques
lang/, audio/, addons/godotopenxrvendors/ (chargeurs OpenXR)
```

## Règles du projet

- Garder **un seul moteur de recettes** (`craft.gd`) pour le joueur, le clone et les sorts.
- Toute nouvelle clé de texte va dans **les deux** fichiers de langue ; le test `lang` le vérifie.
- Pas d'histoire (pas d'Éliane, de mère, de médaillon…) : le test `lang` cherche ces noms.
- Ne pas versionner `.godot/`, `android/`, `build/`, les `.apk`.
- **Pas de Git LFS** : les chargeurs OpenXR (`addons/godotopenxrvendors/.bin/`, `.dll`/`.so` de quelques Mo)
  sont stockés normalement, pour que « Download ZIP » et `git clone` donnent les vrais fichiers. Ne pas
  réactiver LFS pour eux : un ZIP GitHub contiendrait alors des pointeurs texte de 132 octets, et Godot
  afficherait « libgodotopenxrvendors.dll is either not designed to run on Windows… (0xc000012f) ».
- Ne présenter comme vérifié que ce qui a réellement été exécuté.
