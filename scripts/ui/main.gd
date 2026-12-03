extends Control
## Interface minimale de l'étape 1 : on observe le monde vivre.
## Haut : date et vitesse. Milieu : carte. Bas : onglets
## Chronique / Communauté / Habitant. Les noms soulignés sont cliquables.

const World := preload("res://scripts/sim/world.gd")
const Histoire := preload("res://scripts/sim/history_gen.gd")
const Dialogue := preload("res://scripts/sim/dialogue.gd")
const MapView := preload("res://scripts/ui/map_view.gd")

const VITESSES := [0.0, 1.0, 4.0, 12.0]
const VITESSES_NOMS := ["Pause", "x1", "x4", "x12"]

var w
var vitesse := 1
var _acc := 0.0
var _comm_sel := 0
var _pnj_sel := -1
var _dlg_rng := RandomNumberGenerator.new()
var _minuteur := 0.0
var _chronique_sale := true
var _dernier_jour := -1
var _pop_liste := -1

var lbl_date: Label
var carte
var onglets: TabContainer
var chronique: RichTextLabel
var chk_important: CheckButton
var opt_comm: OptionButton
var comm_info: RichTextLabel
var comm_liste: VBoxContainer
var pnj_dialogue: RichTextLabel
var pnj_info: RichTextLabel
var btn_vitesse: Array = []


func _ready() -> void:
	var th := Theme.new()
	th.default_font_size = 22
	theme = th
	_construire_ui()
	_nouveau_monde(randi())


func _nouveau_monde(graine: int) -> void:
	w = World.new()
	Histoire.generer(w, graine)
	w.evenement.connect(func(_ev): _chronique_sale = true)
	carte.w = w
	carte.selection = 0
	_comm_sel = 0
	_pnj_sel = -1
	opt_comm.clear()
	opt_comm.add_item("Toutes", 0)
	for c in w.communautes:
		opt_comm.add_item(c["nom"], c["id"] + 1)
	_chronique_sale = true
	_pop_liste = -1
	_afficher_comm(0)
	pnj_dialogue.text = ""
	pnj_info.text = "Touche un habitant dans l'onglet Communauté."
	onglets.current_tab = 0
	carte.queue_redraw()


# ======================================================================
# Construction de l'interface
# ======================================================================

func _construire_ui() -> void:
	var marge := MarginContainer.new()
	marge.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	marge.add_theme_constant_override("margin_top", 44)
	marge.add_theme_constant_override("margin_bottom", 16)
	marge.add_theme_constant_override("margin_left", 8)
	marge.add_theme_constant_override("margin_right", 8)
	add_child(marge)
	var racine := VBoxContainer.new()
	marge.add_child(racine)

	# Barre du haut
	var barre := HBoxContainer.new()
	racine.add_child(barre)
	lbl_date = Label.new()
	lbl_date.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	barre.add_child(lbl_date)
	for i in VITESSES.size():
		var b := Button.new()
		b.text = VITESSES_NOMS[i]
		b.toggle_mode = true
		b.custom_minimum_size = Vector2(76, 56)
		b.pressed.connect(_choisir_vitesse.bind(i))
		barre.add_child(b)
		btn_vitesse.append(b)
	var bn := Button.new()
	bn.text = "Nouveau"
	bn.custom_minimum_size = Vector2(0, 56)
	bn.pressed.connect(func(): _nouveau_monde(randi()))
	barre.add_child(bn)
	_choisir_vitesse(1)

	# Carte
	carte = MapView.new()
	carte.custom_minimum_size = Vector2(0, 480)
	carte.communaute_choisie.connect(func(id):
		_afficher_comm(id)
		onglets.current_tab = 1)
	racine.add_child(carte)

	# Onglets
	onglets = TabContainer.new()
	onglets.size_flags_vertical = Control.SIZE_EXPAND_FILL
	racine.add_child(onglets)

	# --- Chronique
	var v1 := VBoxContainer.new()
	v1.name = "Chronique"
	onglets.add_child(v1)
	var filtres := HBoxContainer.new()
	v1.add_child(filtres)
	chk_important = CheckButton.new()
	chk_important.text = "L'essentiel"
	chk_important.button_pressed = true
	chk_important.toggled.connect(func(_b): _chronique_sale = true)
	filtres.add_child(chk_important)
	opt_comm = OptionButton.new()
	opt_comm.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	opt_comm.item_selected.connect(func(_i): _chronique_sale = true)
	filtres.add_child(opt_comm)
	chronique = _texte_defilant(v1)

	# --- Communauté
	var s2 := _defileur("Communauté")
	var v2 := VBoxContainer.new()
	v2.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	s2.add_child(v2)
	comm_info = _texte(v2)
	comm_liste = VBoxContainer.new()
	v2.add_child(comm_liste)

	# --- Habitant
	var s3 := _defileur("Habitant")
	var v3 := VBoxContainer.new()
	v3.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	s3.add_child(v3)
	var actions := HBoxContainer.new()
	v3.add_child(actions)
	var bp := Button.new()
	bp.text = "Lui parler"
	bp.custom_minimum_size = Vector2(0, 60)
	bp.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	bp.pressed.connect(_parler)
	actions.add_child(bp)
	var bc := Button.new()
	bc.text = "Sa communauté"
	bc.custom_minimum_size = Vector2(0, 60)
	bc.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	bc.pressed.connect(func():
		if _pnj_sel >= 0:
			_afficher_comm(w.p_comm[_pnj_sel])
			onglets.current_tab = 1)
	actions.add_child(bc)
	pnj_dialogue = _texte(v3)
	pnj_info = _texte(v3)


func _defileur(titre: String) -> ScrollContainer:
	var s := ScrollContainer.new()
	s.name = titre
	s.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	onglets.add_child(s)
	return s


func _texte(parent: Control) -> RichTextLabel:
	var t := RichTextLabel.new()
	t.bbcode_enabled = true
	t.fit_content = true
	t.scroll_active = false
	t.selection_enabled = false
	t.mouse_filter = Control.MOUSE_FILTER_PASS
	t.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	t.meta_clicked.connect(_lien)
	t.meta_underlined = true
	parent.add_child(t)
	return t


func _texte_defilant(parent: Control) -> RichTextLabel:
	var s := ScrollContainer.new()
	s.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	s.size_flags_vertical = Control.SIZE_EXPAND_FILL
	parent.add_child(s)
	return _texte(s)


func _choisir_vitesse(i: int) -> void:
	vitesse = i
	for k in btn_vitesse.size():
		btn_vitesse[k].set_pressed_no_signal(k == i)


# ======================================================================
# Boucle
# ======================================================================

func _process(delta: float) -> void:
	var v: float = VITESSES[vitesse]
	if v > 0.0:
		_acc += delta * v
		var t0 := Time.get_ticks_usec()
		var n := 0
		while _acc >= 1.0 and n < 8:
			w.pas()
			_acc -= 1.0
			n += 1
			if Time.get_ticks_usec() - t0 > 14000:
				break
		_acc = minf(_acc, 2.0)
	if w.jour != _dernier_jour:
		_dernier_jour = w.jour
		lbl_date.text = w.date_longue(w.jour)
		carte.queue_redraw()
	_minuteur += delta
	if _minuteur >= 0.7:
		_minuteur = 0.0
		if _chronique_sale and onglets.current_tab == 0:
			_construire_chronique()
		elif onglets.current_tab == 1:
			_afficher_comm(_comm_sel, false)
		elif onglets.current_tab == 2 and _pnj_sel >= 0:
			_afficher_pnj(_pnj_sel, false)


# ======================================================================
# Liens cliquables
# ======================================================================

func _lien_p(pid: int) -> String:
	if pid < 0:
		return "personne"
	var t: String = w.nom(pid)
	if not w.vivant(pid):
		t += " †"
	return "[url=p:%d]%s[/url]" % [pid, t]


func _lien_c(c: int) -> String:
	return "[url=c:%d]%s[/url]" % [c, w.communautes[c]["nom"]]


func _lien(meta) -> void:
	var s := str(meta)
	var id := int(s.substr(2))
	if s.begins_with("p:"):
		_afficher_pnj(id)
		onglets.current_tab = 2
	elif s.begins_with("c:"):
		_afficher_comm(id)
		onglets.current_tab = 1


func _rel(r: int) -> String:
	var rel: Dictionary = w.religions[r]
	return "[color=#%s]%s[/color]" % [(rel["couleur"] as Color).to_html(false), rel["nom"]]


# ======================================================================
# Chronique
# ======================================================================

func _construire_chronique() -> void:
	_chronique_sale = false
	var imp_min := 1 if chk_important.button_pressed else 0
	var filtre := opt_comm.get_selected_id() - 1
	var lignes: PackedStringArray = []
	var evs: Array = w.evenements
	for i in range(evs.size() - 1, -1, -1):
		var ev: Dictionary = evs[i]
		if not _garder(ev, imp_min, filtre):
			continue
		lignes.append(_ligne(ev))
		if lignes.size() >= 160:
			break
	lignes.append("\n[b]— Avant la chronique —[/b]")
	for i in range(w.histoire.size() - 1, -1, -1):
		var ev: Dictionary = w.histoire[i]
		if _garder(ev, 0, filtre):
			lignes.append(_ligne(ev))
	chronique.text = "\n".join(lignes)


func _garder(ev: Dictionary, imp_min: int, filtre: int) -> bool:
	if ev["imp"] < imp_min:
		return false
	if filtre >= 0 and ev["comm"] != filtre and not filtre in ev["autres"]:
		return false
	return true


func _ligne(ev: Dictionary) -> String:
	var txt: String = ev["texte"]
	if ev["imp"] >= 2:
		txt = "[b]%s[/b]" % txt
	elif ev["imp"] == 0:
		txt = "[color=#aaaaaa]%s[/color]" % txt
	return "[color=#7fa0b0]%s[/color]  %s" % [w.date_texte(ev["jour"]), txt]


# ======================================================================
# Fiche communauté
# ======================================================================

func _afficher_comm(id: int, reconstruire_liste := true) -> void:
	_comm_sel = id
	carte.selection = id
	carte.queue_redraw()
	var c: Dictionary = w.communautes[id]
	var m: Array = w.membres(id)
	var t := "[font_size=30][b]%s[/b][/font_size]\n" % c["nom"]
	t += "Peuple %s · %d habitants\n" % [w.peuples[c["peuple"]]["nom"], m.size()]
	if m.is_empty():
		comm_info.text = t + "Plus personne ne vit ici."
		_vider_liste()
		return
	t += "Régime : [b]%s[/b] · chef : %s\n" % [World.REGIMES[c["regime"]], _lien_p(c["chef"])]
	t += "Légitimité du pouvoir : %s\n" % _jauge(c["legitimite"])
	var reserve: float = c["nourriture"] / maxf(1.0, m.size())
	t += "Réserves : %d jours de nourriture%s\n" % [int(reserve), " · [color=orange]FAMINE[/color]" if c["en_famine"] else ""]
	if c["conspirateurs"].size() > 0:
		t += "[color=#e08080]Intrigues : %d conspirateurs dans l'ombre[/color]\n" % c["conspirateurs"].size()
	t += "\n[b]Cultes[/b]\n"
	var religions_c: Dictionary = c["religions"]
	for r in religions_c:
		t += "• %s : %d (%d %%)\n" % [_rel(r), religions_c[r], roundi(100.0 * religions_c[r] / m.size())]
	t += "\n[b]Idéaux politiques des habitants[/b]\n"
	var ideaux := [0, 0, 0, 0, 0]
	var adultes := 0
	for pid in m:
		if w.age(pid) >= 14:
			ideaux[w.p_culture[pid * World.N_TRAITS + World.TRAIT_POLITIQUE]] += 1
			adultes += 1
	for i in 5:
		if ideaux[i] > 0:
			t += "• %s : %d %%%s\n" % [World.REGIMES[i], roundi(100.0 * ideaux[i] / maxi(1, adultes)), " (en place)" if i == c["regime"] else ""]
	t += "\n[b]Voisins[/b]\n"
	for o in w.communautes:
		var j: int = o["id"]
		if j == id:
			continue
		var etat := "paix"
		if c["guerres"].has(j):
			etat = "[color=#ff6050]GUERRE[/color]"
		elif c["allies"].has(j):
			etat = "[color=#60d070]alliance[/color]"
		var ranc: float = c["rancunes"].get(j, 0.0)
		t += "• %s : %s, relation %+d%s\n" % [_lien_c(j), etat, roundi(w.relation(id, j)), (", rancune %d" % roundi(ranc)) if ranc >= 5 else ""]
	if not c["heros"].is_empty():
		t += "\n[b]Légendes[/b]\n"
		for h in c["heros"]:
			t += "• %s %s.\n" % [h["nom"], h["exploit"]]
	t += "\n[b]Derniers événements[/b]\n"
	var n := 0
	for i in range(w.evenements.size() - 1, -1, -1):
		var ev: Dictionary = w.evenements[i]
		if ev["imp"] >= 1 and (ev["comm"] == id or id in ev["autres"]):
			t += "%s\n" % _ligne(ev)
			n += 1
			if n >= 6:
				break
	t += "\n[b]Habitants[/b] (touche un nom)"
	comm_info.text = t
	if reconstruire_liste or _pop_liste != m.size():
		_remplir_liste(m)


func _jauge(v: float) -> String:
	var col := "#60d070" if v > 0.6 else ("#e0c050" if v > 0.3 else "#ff6050")
	return "[color=%s]%d %%[/color]" % [col, roundi(v * 100)]


func _vider_liste() -> void:
	for ch in comm_liste.get_children():
		ch.queue_free()


func _remplir_liste(m: Array) -> void:
	_vider_liste()
	_pop_liste = m.size()
	var tri: Array = m.duplicate()
	tri.sort_custom(func(a, b):
		if w.p_role[a] != w.p_role[b]:
			return w.p_role[a] == World.Role.CHEF or (w.p_role[a] == World.Role.PRETRE and w.p_role[b] != World.Role.CHEF)
		return w.p_nom[a] < w.p_nom[b])
	for pid in tri:
		var b := Button.new()
		var role := ""
		if w.p_role[pid] != World.Role.VILLAGEOIS:
			role = " · " + (World.ROLE_NOMS_F if w.p_femme[pid] == 1 else World.ROLE_NOMS)[w.p_role[pid]]
		b.text = "%s, %d ans%s · %s" % [w.nom(pid), w.age(pid), role, w.religion_de(pid)["nom"]]
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		b.custom_minimum_size = Vector2(0, 54)
		b.clip_text = true
		b.mouse_filter = Control.MOUSE_FILTER_PASS
		b.add_theme_color_override("font_color", w.religion_de(pid)["couleur"])
		b.pressed.connect(func():
			_afficher_pnj(pid)
			onglets.current_tab = 2)
		comm_liste.add_child(b)


# ======================================================================
# Fiche habitant
# ======================================================================

func _parler() -> void:
	if _pnj_sel < 0:
		return
	if not w.vivant(_pnj_sel):
		pnj_dialogue.text = "[i]%s n'est plus de ce monde.[/i]" % w.nom(_pnj_sel)
		return
	pnj_dialogue.text = "[color=#f0e0b0][i]« %s »[/i][/color]\n" % Dialogue.parler(w, _pnj_sel, _dlg_rng)


func _afficher_pnj(pid: int, nouveau := true) -> void:
	if nouveau and pid != _pnj_sel:
		pnj_dialogue.text = ""
	_pnj_sel = pid
	var vivant: bool = w.vivant(pid)
	var femme: bool = w.p_femme[pid] == 1
	var t := "[font_size=30][b]%s[/b][/font_size]%s\n" % [w.nom(pid), "" if vivant else "  †"]
	var sexe := ("Fille" if femme else "Garçon") if w.age(pid) < 16 else ("Femme" if femme else "Homme")
	var role: String = (World.ROLE_NOMS_F if femme else World.ROLE_NOMS)[w.p_role[pid]]
	t += "%s, %d ans · %s · %s\n" % [sexe, w.age(pid), role, _lien_c(w.p_comm[pid])]
	if not vivant:
		t += "[color=#aaaaaa]Mort%s en %s.[/color]\n" % [w.e(pid), w.date_texte(w.p_mort[pid])]
	t += "Culte : %s\n" % _rel(w.p_religion[pid])
	t += "[color=#aaaaaa]%s[/color]\n" % w.description_preceptes(w.p_religion[pid])
	if vivant:
		t += "Humeur %s · faim %d %% · richesse %.1f\n" % [_jauge(w.p_humeur[pid]), roundi(w.p_faim[pid] * 100), w.p_richesse[pid]]
		t += "Aujourd'hui : %s\n" % World.ACT_NOMS[w.p_action[pid]]
	t += "Idéal politique : %s\n" % World.REGIMES[w.p_culture[pid * World.N_TRAITS + World.TRAIT_POLITIQUE]]
	t += "\n[b]Personnalité[/b]\n"
	for k in 5:
		t += "%s %d %%   " % [World.PERSO_NOMS[k], roundi(w.perso(pid, k) * 100)]
	t += "\n\n[b]Famille[/b]\n"
	if w.p_conjoint[pid] >= 0:
		t += "Conjoint%s : %s\n" % ["" if w.p_femme[w.p_conjoint[pid]] == 0 else "e", _lien_p(w.p_conjoint[pid])]
	var parents: Array = []
	for par in [w.p_parent1[pid], w.p_parent2[pid]]:
		if par >= 0:
			parents.append(_lien_p(par))
	if not parents.is_empty():
		t += "Parents : %s\n" % ", ".join(parents)
	var enf: Array = []
	for q in w.enfants(pid):
		enf.append(_lien_p(q))
	if not enf.is_empty():
		t += "Enfants : %s\n" % ", ".join(enf)
	# Opinions
	var op: Dictionary = w.p_opinion[pid]
	var cles: Array = []
	for q in op:
		if w.vivant(q):
			cles.append(q)
	cles.sort_custom(func(a, b): return op[a] > op[b])
	if not cles.is_empty():
		t += "\n[b]Apprécie[/b] : "
		var l: Array = []
		for q in cles.slice(0, 4):
			if op[q] > 10:
				l.append("%s (%+d)" % [_lien_p(q), roundi(op[q])])
		t += ", ".join(l) if not l.is_empty() else "personne en particulier"
		t += "\n[b]Déteste[/b] : "
		l = []
		for i in range(cles.size() - 1, maxi(-1, cles.size() - 5), -1):
			var q: int = cles[i]
			if op[q] < -10:
				l.append("%s (%+d)" % [_lien_p(q), roundi(op[q])])
		t += ", ".join(l) if not l.is_empty() else "personne"
		t += "\n"
	# Croyances
	var crs: Array = w.p_croyances[pid]
	if not crs.is_empty():
		t += "\n[b]Ce qu'%s croit savoir[/b]\n" % ("elle" if femme else "il")
		for cr in crs:
			var verite := "[color=#60d070](vrai)[/color]" if cr["vrai"] else "[color=#ff6050](faux, inventé par %s)[/color]" % _lien_p(cr["origine"])
			var source := ""
			if int(cr["de"]) != pid:
				source = ", d'après %s" % _lien_p(cr["de"])
			t += "• %s : %s%s %s\n" % [_lien_p(cr["sur"]), World.CRIMES[cr["k"]], source, verite]
	# Souvenirs
	var sv: Array = w.p_souvenirs[pid]
	if not sv.is_empty():
		t += "\n[b]Vécu[/b]\n"
		for i in range(sv.size() - 1, maxi(-1, sv.size() - 11), -1):
			var s: Dictionary = sv[i]
			var quand: String = w.date_texte(s["jour"]) if int(s["jour"]) >= 0 else "autrefois"
			t += "[color=#7fa0b0]%s[/color]  %s\n" % [quand, Dialogue.souvenir_texte(w, pid, s)]
	pnj_info.text = t
