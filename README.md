# Civilisation

Bac à sable de simulation sociale pour mobile (Godot 4.5, Android, portrait).
Des peuples, des cultes, des régimes politiques et des rumeurs. Pas de scénario :
les histoires naissent des règles.

## Étape 1 (actuelle) : la simulation, sans IA

- **Monde généré avec son passé** : 3 peuples, 3 cultes d'origine, 5 communautés,
  puis 150 ans d'histoire (fondations, guerres, schismes, héros, trahisons).
  Les habitants d'aujourd'hui en héritent (rancunes, ancêtres, cultes minoritaires).
- **~300 habitants simulés un par un**, chaque jour : travailler, prier, discuter,
  prêcher, comploter, commercer, festoyer, voler. Chaque action a un score
  (besoins, personnalité, préceptes du culte), puis tirage pondéré.
- **Culture** : 5 traits par habitant (dont l'idéal politique) ; deux personnes
  qui se ressemblent finissent par se copier (modèle d'Axelrod).
- **Cultes asymétriques** : attitude envers les autres cultes, conversion, clergé,
  violence, piété, interdit. Conversions, prêtres, schismes.
- **Rumeurs et croyances** : chacun croit ce qu'on lui raconte, vrai ou faux.
  Les malveillants inventent des calomnies. Le chef et la foule punissent
  selon ce qu'ils *croient* : bannissements et exécutions d'innocents.
- **Politique** : légitimité, mécontents, complots, coups de force, révoltes,
  successions selon le régime (anciens, hérédité, clergé, assemblée, force).
- **Entre communautés** : relations, commerce, alliances, guerres, trêves, famines,
  migrations.
- **Dialogues par modèles de phrases**, nourris par le vécu réel de l'habitant.

## Interface

- Haut : date, vitesse (Pause, x1, x4, x12), « Nouveau » pour un autre monde.
- Carte : touche une communauté. Anneau = part de chaque culte ;
  rouge pointillé = guerre, vert = alliance.
- Onglets : **Chronique** (filtre « L'essentiel » et par communauté),
  **Communauté**, **Habitant** (bouton « Lui parler »). Les noms soulignés sont cliquables.

## Arborescence

- `scripts/sim/world.gd` : état du monde et simulation quotidienne
- `scripts/sim/history_gen.gd` : génération du monde et de son histoire
- `scripts/sim/dialogue.gd` : répliques par modèles de phrases + `contexte()` pour une future IA
- `scripts/sim/names.gd` : noms par peuple
- `scripts/ui/` : interface (carte, onglets)
- `tests/run_sim.gd` : simulation sans écran (`godot --headless --path . -s tests/run_sim.gd -- 42 10`)

## Feuille de route

1. ✅ Simulation et modèles de phrases, hors ligne
2. Carte plus lisible, journal, intentions de dialogue (« Interroger », « Soudoyer », « Menacer »)
3. Milliers d'habitants : régions lointaines simplifiées
4. IA de dialogue facultative avec la clé API du joueur
5. Plus tard, peut-être : petit modèle d'IA sur le téléphone
