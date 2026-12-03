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
- Événements : `w.journal(imp, comm, texte, autres)` ; imp 0 anecdote, 1 notable, 2 majeur.

## Pièges GDScript
- Pas de `:=` sur une valeur issue d'un Dictionary/Array non typé : typer explicitement.
- Préférer `preload` à `class_name` (les tests headless chargent les scripts directement).

## Tester
- `godot --headless --path . -s tests/run_sim.gd -- <graine> <années>` (rediriger stdin
  depuis /dev/null pour ne pas bloquer sur le débogueur en cas d'erreur).
- Captures : `xvfb-run godot --path . --resolution 720x1280 -s tests/capture.gd`.
