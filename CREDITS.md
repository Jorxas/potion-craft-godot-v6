# Crédits et licences — Potion Craft : La boutique et son jardin (version 6, Godot)

## Moteur et extensions

| Élément | Auteur | Licence |
|---|---|---|
| Godot Engine 4.7 (moteur, physique Jolt intégrée) | Juan Linietsky, Ariel Manzur et les contributeurs de Godot (https://godotengine.org) | MIT |
| Godot OpenXR Vendors 5.2.0 (`addons/godotopenxrvendors/`), repris tel quel de `potion-craft-vr/` | Godot Engine contributors (https://github.com/GodotVR/godot_openxr_vendors) | MIT pour l'extension ; les chargeurs OpenXR inclus sont sous Apache 2.0 (fichiers `LICENSE` de `androidxr/`, `khronos/`, `magicleap/`, `meta/LICENSE-LOADER`, `pico/`) ; le SDK Meta est soumis à l'Oculus SDK License Agreement (`meta/LICENSE-SDK`) |

Les fichiers de licence d'origine sont conservés dans `addons/godotopenxrvendors/`. L'extension Godot XR Tools
de `potion-craft-vr/` n'est pas utilisée et n'a pas été reprise.

## Musiques

Toutes de **Kevin MacLeod (incompetech.com)**, sous licence **Creative Commons Attribution 4.0**
(http://creativecommons.org/licenses/by/4.0/). Ce sont les fichiers de `demo-vision-personnelle/audio/`, copiés
à l'identique : même empreinte SHA-256. Ils avaient été convertis en OGG avec un volume homogénéisé ; le contenu
musical n'est pas modifié.

| Morceau | Fichier | Où dans le jeu |
|---|---|---|
| « Teller of the Tales » | `audio/music_shop.ogg` | boutique |
| « Dreamy Flashback » | `audio/music_garden.ogg` | jardin |
| « Dark Times » | `audio/music_tension.ogg` | avertissements de la guilde et représailles |

Mention à reproduire : « Musique : Kevin MacLeod (incompetech.com), licence CC BY 4.0 ». Elle figure aussi
dans le jeu, à la page « Aide » (touche H).

## Ambiances enregistrées (domaine public, CC0)

Source : OpenGameArt.org, licence **CC0**. Aucune attribution n'est obligatoire ; les auteurs sont cités par
courtoisie. Les fichiers viennent de `demo-vision-personnelle/audio/` et sont identiques (même empreinte SHA-256).

| Fichier du jeu | Origine | Auteur | Usage en v6 |
|---|---|---|---|
| `audio/amb_fire.ogg` | « Fireplace Sound loop » | PagDev | feu sous le chaudron |
| `audio/amb_birds.ogg` | « Ambient Bird Sounds » | isaiah658 | jardin ; rue étouffée |
| `audio/amb_wind.ogg` | « Park ambiences » (vent) | Thimras | jardin |
| `audio/amb_crowd.ogg` | « Crowd Shouting/Speaking Ambience » | StarNinjas | rumeur de la rue, étouffée par un filtre passe-bas qui s'ouvre avec les volets ou la porte |
| `audio/amb_bubbles.ogg` | « Bubble Sound Effects » | BMacZero | chaudron qui bout |

`music_town`, `music_forest` et `amb_forest` de la v3 ne sont pas repris : ils servaient à l'extérieur jouable
et à la forêt, supprimés en v6.

## Contenus créés pour ce projet

- **Modèles 3D** : boutique, rue de décor, jardin, personnages, outils, bouteilles, ingrédients. Ils sont
  construits par le code à partir de formes simples, sans modèle importé.
- **Textures et matériaux** : procéduraux (shaders `game/gfx/*.gdshader`), sans image importée.
- **Sons d'actions** (gestes, matières, chaudron, clone, pièces, porte, volets…) : synthétisés au lancement par
  le jeu (`game/systems/audio.gd`).
- **Textes** français et allemand (`lang/`) : repris des textes de la v3 pour le mode libre, plus des textes
  écrits pour la v6. Aucun texte de l'histoire de la v3 n'est conservé.
- **Icône** (`icon.svg`) : reprise de `potion-craft-vr/`.

## Outils de vérification

- Scénarios automatiques : `game/tests/tests.gd`, dans Godot.
- Essai de la reconnaissance vocale sans micro : voix de synthèse et reconnaissance vocale de Windows
  (System.Speech). Ces composants appartiennent au système et ne sont pas livrés avec le jeu.
