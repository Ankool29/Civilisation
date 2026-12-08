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

## Étape 2 : le Voyageur

Tu incarnes un étranger qui va de village en village (point jaune « toi » sur la carte).
- **Voyager** (quelques jours de route) et **travailler** sur place pour gagner des pièces.
- **Intentions** face à un habitant : bavarder, « Que dit-on ici ? », l'interroger sur le chef,
  la guerre, sa foi ou ce qui lui est arrivé, offrir un cadeau, soudoyer, menacer,
  lui glisser une rumeur (vraie ou fausse), dénoncer quelqu'un au chef.
- Chaque habitant a un **avis sur toi**, qui circule dans les conversations ; chaque village
  te fait une **réputation**. Menacer peut te faire bannir ; un pieux refuse les pots-de-vin
  et le crie sur la place.
- Ce que tu apprends va dans ton **Carnet** (complots, aveux, accusations).
- Tes rumeurs vivent leur vie : elles se répandent, et le chef ou la foule peuvent punir…
  La chronique dira si c'était toi.
- **« Tout voir »** : vision divine (secrets, croyances vraies ou fausses). Coupe-la pour
  jouer à l'aveugle, en ne sachant que ce que tu as appris.
- **Sauvegarde automatique** chaque mois de jeu et quand l'appli passe en arrière-plan.
  « Nouveau » (deux appuis) recrée un monde.

## Volumes 3/4 modélisés dans Blender (rendu hybride)

- Dans les villages, le sol reste vu de dessus, mais les **maisons** (chaume, tuiles ou ardoise),
  le **temple** à colonnade, la **maison du chef**, le **puits**, les **arbres** (selon la saison)
  et les **habitants** sont des modèles 3D rendus de trois-quarts avec leurs ombres, puis passés
  au même shader ASCII. Ils sont dessinés du fond vers l'avant : on passe derrière une maison.
- Quand le Voyageur entre dans un bâtiment, son toit disparaît pour montrer l'intérieur.
- Les habits sont teintés à la couleur du culte, le teint selon le peuple.
- Modèles et rendus : `outils/blender/sprites_jeu.py` (module Python `bpy`), images dans
  `images/sprites/` et description (taille, ancrage) dans `images/sprites/objets.gd`.
  Pour refaire un groupe : `python3 outils/blender/sprites_jeu.py . maisons` (ou batiments, arbres, pnj).

## Rendu ASCII détaillé

- Chaque case est une petite image en pixel art (10 × 6), dessinée par du code (`scripts/ui/sprites.gd`) :
  herbe, arbres éclairés, champs qui changent avec les saisons, pavés, murs de pierre, planchers,
  lits, autel coloré, puits, eau qui ondule, montagnes enneigées, hameaux vus de loin…
  et les habitants (tête, habits à la couleur de leur culte, couronne du chef, robe des prêtres,
  enfants plus petits, dormeurs allongés), le Voyageur en bleu avec sa lanterne.
- Un shader (`scripts/ui/rendu_detaille.gdshader`) transforme chaque micro-pixel en caractère
  de la rampe ` .,:;-~=+*xoX#%@` selon sa luminosité, dans sa couleur : sols discrets,
  objets et personnages marqués. La nuit, tout s'assombrit sauf autour de la lanterne.
- Bouton **Aa** : bascule entre le rendu détaillé et le rendu classique (un caractère par case).
- Atlas des caractères : `polices/rampe.png` (régénérable avec `outils/rampe.py`).

## Le monde en ASCII (façon roguelike)

- **Carte du monde** (200 × 200 cases) générée depuis la graine : plaines, prairies, forêts ♣,
  collines ∩, montagnes ▲, lacs et rivières ≈, routes · et ponts ═ entre les villages ⌂.
- **Carte de chaque village** : place pavée et puits, temple (autel au symbole du culte),
  grande maison du chef (Ψ), maisons des foyers, champs qui changent avec les saisons, lisière boisée,
  quatre chemins de sortie.
- **Les habitants sont là, et bougent** : ☺ adultes, ☻ enfants, ♚ le chef, ☥ les prêtres, colorés
  selon leur culte. Ils vont aux champs, au temple, sur la place, complotent derrière les maisons,
  dorment chez eux la nuit (z), se rassemblent pendant les fêtes.
- **Toucher une case** : le Voyageur (@) y va. **Toucher un habitant** : il va le voir et la
  conversation s'ouvre. Sortir par un bord du village mène à la carte du monde ; marcher sur un ⌂ y entre.
- **Le temps** : 5 minutes par pas au village, plusieurs heures par case dans le monde ; nuit sombre
  avec la lanterne du Voyageur ; ⏳ pour patienter une heure ; vitesses Pause / x1 / x4 / x12.
- Glisser pour regarder autour, pincer (ou + / −) pour zoomer, ◎ pour recentrer.
- La carte schématique est maintenant dans l'onglet **Carte**.
- Police : DejaVu Sans Mono (licence libre, voir `polices/LICENSE`).

## Étape 3 : des milliers d'habitants

- Une trentaine de villages répartis entre 4 peuples (chacun dans sa région), environ 2 500 à
  3 000 habitants au total.
- **Niveaux de détail** : seuls les villages autour de toi (zone claire sur la carte, 5 au plus)
  sont simulés habitant par habitant. Les autres vivent **en résumé** : population, cultes,
  idéaux politiques, réserves, chef, légitimité, famines, révolutions, schismes, persécutions
  et réfugiés, missionnaires des voisins, guerres et tributs.
- Quand tu t'approches, un village résumé **prend vie** : ses habitants naissent, cohérents avec
  ses chiffres (cultes, idéaux, chef connu de loin). Quand tu t'éloignes, il est résumé et ses
  habitants sont **mis en sommeil** : tu les retrouveras (sauf ceux morts ou partis entre-temps).
- Les villages lointains se connaissent peu : pas de guerre ni d'alliance au-delà d'une certaine distance.
- **Carte** déplaçable (un doigt) et zoomable (deux doigts ou + / −), ◎ pour te recentrer.
- **Chronique** filtrée par défaut sur « Autour de moi ».

## Vie sociale entre villages et habitants

- **Mariages entre villages** lors du commerce et des fêtes : l'un des époux déménage,
  les deux villages se rapprochent.
- **Fêtes religieuses** (une par culte et par an) : liens resserrés, **pèlerins** des villages
  de même foi… et parfois **émeutes** contre les autres cultes quand la foi locale est hostile.
- **Missionnaires** des cultes prosélytes chez les voisins : conversions, ou lapidation
  (et rancune durable entre les deux villages).
- **Entraide pendant les famines** : un voisin ami envoie des vivres… ou refuse, et on s'en souvient.
- **Tributs** : après une guerre gagnée nettement, le vaincu paie pendant deux ans ;
  il peut refuser, et la guerre reprend.
- **Rixes, meurtres et vendettas** : ceux qui se haïssent en viennent aux mains ; un proche
  exécuté ou tué peut être vengé. Les témoins accusent le meurtrier, et la justice s'en mêle.

## Dialogues

Chaque habitant a une **voix** selon son caractère dominant (bavard, dévot, colérique,
timide, ambitieux, naïf), des **jurons** propres à son peuple et des **proverbes** de son culte.
Il parle de sa vie : deuils, famille, enfants, récoltes et saisons, fête à venir, nouvelles
du village et d'ailleurs, voisins appréciés ou détestés, tribut, ta réputation, légendes…
Les bébés gazouillent, les enfants jouent, les ados rêvent de partir.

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
- `scripts/sim/agregat.gd` : niveaux de détail (villages résumés, passage résumé ↔ détail, création d'habitants)
- `scripts/sim/societe.gd` : mariages lointains, fêtes, missionnaires, entraide, tributs, vendettas
- `scripts/sim/joueur.gd` : le Voyageur (intentions, voyage, réputation)
- `scripts/sim/sauvegarde.gd` : sauvegarde compressée dans `user://monde.sav`
- `scripts/monde/terrain.gd` : carte du monde en cases (relief, rivières, routes, pathfinding)
- `scripts/monde/village_carte.gd` : plan d'un village, foyers, où est chacun selon l'heure
- `scripts/ui/vue_ascii.gd` : la vue roguelike (dessin, marche, temps, gestes)
- `scripts/ui/` : interface (onglets, carte schématique)
- `tests/test_terrain.gd`, `tests/test_village.gd` : cartes affichées en texte
- `tests/test_niveaux.gd` : voyage au loin et retour (passages résumé ↔ détail)
- `tests/test_dialogues.gd` : échantillon de répliques
- `tests/run_sim.gd` : simulation sans écran (`godot --headless --path . -s tests/run_sim.gd -- 42 10`)

## Feuille de route

1. ✅ Simulation et modèles de phrases, hors ligne
2. ✅ Le Voyageur : intentions de dialogue, réputation, carnet, sauvegarde
3. ✅ Milliers d'habitants : régions lointaines simplifiées
4. IA de dialogue facultative avec la clé API du joueur
5. Plus tard, peut-être : petit modèle d'IA sur le téléphone
