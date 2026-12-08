# Civilisation — notes pour Claude

Jeu Godot 4.5 (GDScript, GL Compatibility), mobile Android portrait.
Le joueur n'a qu'un téléphone : il teste dans l'éditeur Godot Android. Écris en français
(code, commentaires, textes du jeu). Interface construite en code dans `scripts/ui/main.gd`.

## Architecture
- `world.gd` : tout l'état. Habitants en tableaux compacts `p_*` indexés par id
  (pas de nœud ni d'objet par habitant). Communautés/religions = Dictionary.
  `pas()` = 1 jour ; `_mensuel()` = politique, justice, schismes, diplomatie, guerres,
  naissances/décès ; `_annuel()` = nettoyage.
- Les croyances (`p_croyances`) peuvent être fausses (`vrai`, `origine`) ; le chef et la foule
  agissent sur ce qu'ils croient. Les souvenirs (`p_souvenirs`) alimentent les dialogues.
- `history_gen.gd` : génère le monde et 150 ans d'histoire au niveau des communautés.
- `dialogue.gd` : modèles de phrases ; `contexte()` prépare les données pour une future IA.
- `agregat.gd` : niveaux de détail. `c["detail"]` vrai = habitants simulés ; sinon résumé
  (`pop`, `religions` en effectifs, `ideaux` en fractions, `chef_nom`, `chef_perso`).
  `membres()`/`vivants()` ne renvoient QUE les habitants des villages détaillés ; utiliser
  `w.population(c)` pour savoir si un village est habité. Les habitants d'un village résumé restent
  dans les tableaux (« endormis »). `maj_niveaux()` est appelé chaque mois, au départ et à l'arrivée.
  `peupler()` crée des foyers (aussi utilisé à la génération).
- Vue ASCII : `monde/terrain.gd` (monde 200×200, 1 case = 5 unités), `monde/village_carte.gd`
  (plan régénéré à l'identique, `cible(w, pid)` = où est l'habitant selon `w.minute` et `p_action`),
  `ui/vue_ascii.gd` (dessin, marche, `avancer_minutes()` fait tourner `w.pas()` toutes les 1440 min).
  État du joueur : `w.j_dehors`, `w.j_pos`, `w.minute`. Le voyage rapide `Joueur.voyager()` n'est plus
  utilisé par l'interface (on marche) mais reste pour les tests.
- Rendu détaillé : `ui/sprites.gd` (images 10×6 par case, mises en cache ; alpha = importance :
  0,45 pour les sols, 1 pour les objets et personnages), `ui/rendu_detaille.gdshader` (micro-pixel →
  caractère de `polices/rampe.png`), `vue_ascii._composer()` assemble la scène visible chaque redessin.
  Les textes par-dessus (en-tête, messages, noms, chemin) sont dessinés dans `_calque`.
- Volumes 3/4 (village, rendu détaillé) : sprites Blender dans `images/sprites/` (générés par
  `outils/blender/sprites_jeu.py`, `pip install bpy`). 1 unité Blender = 1 case ; caméra ortho 45°
  puis étirement vertical : le sol garde la grille (10×6 micro-pixels par case). `objets.gd` donne
  taille et ancrage (centre de l'emprise au sol). `_composer()` : sol d'abord, puis objets triés par
  le bord avant de leur emprise. Habitants en 3 calques (habit/peau teintés, fixe).
- `societe.gd` : interactions sociales (fonctions statiques sur `w`, appelées depuis world.gd :
  `mensuel`, `union_lointaine`, `rixe`, `demander_aide`, `imposer_tribut`). Ne preload pas world.gd.
- Textes : passer par `W.elider()` (« de Uribar » → « d'Uribar ») ; `journal()` et `noter()` le font.
- `mourir(pid, cause, par_comm, par)` : `par` = auteur de la mort (alimente les vendettas).
- Sauvegardes anciennes : `world.migrer()` ajoute les clés manquantes au chargement.
- `joueur.gd` : le Voyageur (joueur). État `j_*`, `p_avis`, `carnet` dans world.gd ;
  `VOYAGEUR = -2` sert d'identifiant (source/origine d'une rumeur). `agir()` renvoie
  {joueur, pnj, effet}.
- `sauvegarde.gd` : enregistre toutes les variables de script du monde (sauf `_*` et `rng`).
  Changer `VERSION` si le format change de façon incompatible.
- Événements : `w.journal(imp, comm, texte, autres)` ; imp 0 anecdote, 1 notable, 2 majeur.

## Pièges GDScript
- Pas de `:=` sur une valeur issue d'un Dictionary/Array non typé : typer explicitement.
- Préférer `preload` à `class_name` (les tests headless chargent les scripts directement).

## Tester
- `godot --headless --path . -s tests/run_sim.gd -- <graine> <années>` (rediriger stdin
  depuis /dev/null pour ne pas bloquer sur le débogueur en cas d'erreur).
- `tests/test_joueur.gd` : intentions, voyage, sauvegarde/rechargement déterministe.
- Captures : `xvfb-run godot --path . --resolution 720x1280 -s tests/capture.gd`.
