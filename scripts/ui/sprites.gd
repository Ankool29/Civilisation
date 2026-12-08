extends RefCounted
## Petites images en pixel art (MX × MY micro-pixels par case) pour le rendu ASCII détaillé.
## Tout est dessiné par du code, à partir de formes simples et d'un peu de bruit,
## puis mis en cache. Le shader transforme ensuite chaque micro-pixel en caractère.

const MX := 10
const MY := 6

var _cache := {}


static func _h(a: int, b: int, c: int = 0) -> float:
	## Bruit déterministe entre 0 et 1.
	return float(absi(hash(a * 73856093 ^ b * 19349663 ^ c * 83492791)) % 10007) / 10007.0


static func _img() -> Image:
	var im := Image.create(MX, MY, false, Image.FORMAT_RGBA8)
	im.fill(Color(0, 0, 0, 0))
	return im


static func _var(c: Color, x: int, y: int, v: int, ampl := 0.12) -> Color:
	var k := 1.0 + (_h(x, y, v) - 0.5) * 2.0 * ampl
	return Color(c.r * k, c.g * k, c.b * k, c.a)


func obtenir(cle: String, fabrique: Callable) -> Image:
	if not _cache.has(cle):
		_cache[cle] = fabrique.call()
	return _cache[cle]


# ======================================================================
# Sols et terrains
# ======================================================================

const SOL := 0.45  # alpha des sols : le shader les rend en caractères discrets


static func sol(base: Color, v: int, ampl := 0.06, touffes := 0.0, touffe := Color.WHITE) -> Image:
	var im := _img()
	for y in MY:
		for x in MX:
			var c := _var(base, x, y, v, ampl)
			if _h(x, y, v + 7) < touffes:
				c = touffe
			c.a = SOL
			im.set_pixel(x, y, c)
	return im


static func _discret(im: Image) -> Image:
	## Rend toute une image « sol » (alpha bas).
	for y in MY:
		for x in MX:
			var c := im.get_pixel(x, y)
			c.a = SOL
			im.set_pixel(x, y, c)
	return im


static func herbe(v: int, saison: int) -> Image:
	if saison == 3:
		return sol(Color("9aa8a0"), v, 0.1, 0.2, Color("e8f0f0"))
	var base: Color = [Color("4f8a34"), Color("5a8f30"), Color("6a8a2c"), Color("4f7a3a")][saison]
	return sol(base, v, 0.07, 0.06, base.lightened(0.2))


static func prairie(v: int, saison: int) -> Image:
	if saison == 3:
		return sol(Color("a8a890"), v, 0.1, 0.25, Color("f0f0f0"))
	var im := sol(Color("8a9a3c"), v, 0.15)
	var fleurs: Array = [Color("e0d040"), Color("e06060"), Color("f0f0f0")]
	for k in 3:
		var x := int(_h(k, v, 1) * MX)
		var y := int(_h(k, v, 2) * MY)
		im.set_pixel(x, y, fleurs[(v + k) % 3])
	return im


static func arbre(im: Image, cx: float, cy: float, r: float, v: int, feuille: Color) -> void:
	## Arbre vu de dessus : houppier arrondi, éclairé en haut à gauche, tronc dessous.
	var tx := int(cx)
	for y in range(int(cy + r * 0.6), MY):
		if y >= 0 and tx >= 0 and tx < MX:
			im.set_pixel(tx, y, Color("5a3a20"))
	for y in MY:
		for x in MX:
			var dx := (x + 0.5 - cx) / (r * 1.6)
			var dy := (y + 0.5 - cy) / r
			var d := dx * dx + dy * dy
			if d <= 1.0:
				var lum := 1.0 + (-dx - dy) * 0.35 + (_h(x, y, v) - 0.5) * 0.3
				im.set_pixel(x, y, feuille * Color(lum, lum, lum))


static func foret(v: int, saison: int) -> Image:
	var im := sol(Color("2a4a22") if saison != 3 else Color("8a9890"), v, 0.15)
	var feuille: Color = [Color("3a8a34"), Color("2f7a2a"), Color("b07a28"), Color("2a5a3a")][saison]
	arbre(im, 2.5 + _h(v, 1) * 2.0, 2.0, 2.2, v, feuille)
	arbre(im, 6.5 + _h(v, 2) * 2.0, 3.2 + _h(v, 3), 2.0, v + 1, feuille.darkened(0.1))
	return im


static func colline(v: int, saison: int) -> Image:
	var im := herbe(v, saison)
	for y in MY:
		for x in MX:
			var dx := (x + 0.5 - MX / 2.0) / (MX * 0.55)
			var dy := (y + 0.5 - MY * 0.75) / (MY * 0.8)
			if dx * dx + dy * dy < 1.0 and y < MY:
				var lum := 1.15 - dy * 0.3 - dx * 0.25
				var base := Color("8a7a48") if saison != 3 else Color("c0c0c0")
				im.set_pixel(x, y, _var(base * Color(lum, lum, lum), x, y, v, 0.08))
	return im


static func montagne(v: int) -> Image:
	var im := sol(Color("6a5a48"), v, 0.1)
	var sommet := 1.0 + _h(v, 9) * 1.5
	for y in MY:
		for x in MX:
			var demi := (y + 1.0) * MX / (MY * 1.6)
			var dx := x + 0.5 - (MX / 2.0 + (_h(v, 4) - 0.5) * 2.0)
			if absf(dx) <= demi:
				var c := Color("a0a0a8") if dx < 0 else Color("70707a")
				if y < sommet:
					c = Color("f4f4ff")
				im.set_pixel(x, y, _var(c, x, y, v, 0.06))
	return im


static func eau(v: int, image: int, claire: bool) -> Image:
	var base := Color("2a5ab8") if not claire else Color("3a7ad0")
	var im := sol(base, v, 0.08)
	for k in 3:
		var y := (k * 2 + image + v) % MY
		var x0 := int(_h(k, v, image) * MX)
		for d in 3:
			im.set_pixel((x0 + d) % MX, y, base.lightened(0.45))
	return im


static func route(v: int, saison: int) -> Image:
	var im := sol(Color("a8885a") if saison != 3 else Color("c8c0b0"), v, 0.12)
	for x in MX:
		if _h(x, v, 3) < 0.35:
			im.set_pixel(x, 1, Color("8a6a40"))
		if _h(x, v, 4) < 0.35:
			im.set_pixel(x, MY - 2, Color("8a6a40"))
	return im


static func pont(v: int) -> Image:
	var im := eau(v, 0, true)
	for y in range(1, MY - 1):
		for x in MX:
			im.set_pixel(x, y, Color("9a6a38") if x % 3 != 0 else Color("6a4420"))
	return im


static func sable(v: int) -> Image:
	return sol(Color("d0b880"), v, 0.1, 0.1, Color("e8d8a0"))


static func hameau(v: int, couleur: Color, saison: int) -> Image:
	## Un village vu de loin : quelques toits.
	var im := herbe(v, saison)
	for k in 3:
		var x0: int = [0, 4, 2][k] + int(_h(k, v) * 2)
		var y0: int = [0, 1, 3][k]
		for y in range(y0, mini(y0 + 2, MY)):
			for x in range(x0, mini(x0 + 4, MX)):
				var toit := Color("b04a30") if y == y0 else Color("d8c8a0")
				if k == 1 and y == y0:
					toit = couleur
				im.set_pixel(x, y, toit)
	return im


# ======================================================================
# Village
# ======================================================================

static func champ(v: int, saison: int, x0: int, y0: int) -> Image:
	var im := _img()
	for y in MY:
		for x in MX:
			var rang := (y + y0) % 2 == 0
			var c: Color
			match saison:
				0:
					c = Color("6aa040") if rang else Color("5a4028")
				1:
					c = Color("d8c040") if rang else Color("b89a30")
					if rang and _h(x + x0 * 10, y, v) < 0.3:
						c = Color("f0e070")
				2:
					c = Color("b07a30") if rang else Color("6a4a28")
				_:
					c = Color("6a5038") if _h(x, y, v) > 0.25 else Color("e8f0f0")
			im.set_pixel(x, y, _var(c, x, y, v, 0.1))
	return _discret(im)


static func pave(v: int) -> Image:
	var im := _img()
	for y in MY:
		for x in MX:
			var joint := (y % 3 == 2) and (x + y) % 4 == 0
			im.set_pixel(x, y, Color("707068") if joint else _var(Color("6e6e68"), x, y, v, 0.05))
	return _discret(im)


static func mur(v: int, noble: bool) -> Image:
	var im := _img()
	var pierre := Color("c8b898") if noble else Color("a08a68")
	for y in MY:
		for x in MX:
			var joint := (y % 2 == 1 and x % 5 == (0 if (y / 2) % 2 == 0 else 2)) or y % 2 == 1 and false
			var c := _var(pierre, x, y, v, 0.15)
			if (x + (y / 2) * 3) % 5 == 0:
				c = pierre.darkened(0.45)
			if joint:
				c = pierre.darkened(0.5)
			im.set_pixel(x, y, c)
	return im


static func porte() -> Image:
	var im := _img()
	for y in MY:
		for x in MX:
			var c := Color("8a5a2a") if x % 3 != 0 else Color("5a3a18")
			if x == MX - 3 and y == MY / 2:
				c = Color("e0c060")
			im.set_pixel(x, y, c)
	return im


static func plancher(v: int) -> Image:
	var im := _img()
	for y in MY:
		for x in MX:
			var c := _var(Color("7a5a3a"), x, y, v, 0.1)
			if y % 3 == 2:
				c = c.darkened(0.2)
			im.set_pixel(x, y, c)
	return _discret(im)


static func puits(v: int) -> Image:
	var im := pave(v)
	for y in MY:
		for x in MX:
			var dx := (x + 0.5 - MX / 2.0) / (MX * 0.42)
			var dy := (y + 0.5 - MY / 2.0) / (MY * 0.45)
			var d := dx * dx + dy * dy
			if d < 0.45:
				im.set_pixel(x, y, Color("3a6ad8").lightened(0.2 * (1.0 - d)))
			elif d < 1.0:
				im.set_pixel(x, y, Color("b0b0b8"))
	return im


static func autel(v: int, couleur: Color) -> Image:
	var im := plancher(v)
	for y in MY:
		for x in MX:
			var dx := (x + 0.5 - MX / 2.0) / (MX * 0.45)
			var dy := (y + 0.5 - MY / 2.0) / (MY * 0.5)
			var d := dx * dx + dy * dy
			if d < 1.0:
				im.set_pixel(x, y, couleur.lightened(0.6 * (1.0 - d)))
	return im


static func meuble(v: int, c: String) -> Image:
	var im := plancher(v)
	match c:
		"θ":  # lit
			for y in range(1, MY - 1):
				for x in range(1, MX - 1):
					im.set_pixel(x, y, Color("e8e0d0") if x < 3 else _var(Color("a03a3a"), x, y, v, 0.1))
		"Ψ":  # siège du chef
			for y in range(0, MY):
				for x in range(3, MX - 3):
					im.set_pixel(x, y, Color("e0b040") if y < 2 or x == 3 or x == MX - 4 else Color("8a2a2a"))
		_:  # banc
			for x in range(1, MX - 1):
				im.set_pixel(x, 2, Color("9a6a38"))
				im.set_pixel(x, 3, Color("6a4420"))
	return im


static func arbre_village(v: int, saison: int) -> Image:
	var im := herbe(v, saison)
	var feuille: Color = [Color("3a8a34"), Color("2f7a2a"), Color("c08028"), Color("4a5a4a")][saison]
	arbre(im, MX / 2.0 + (_h(v, 5) - 0.5) * 2.0, 2.4, 2.5, v, feuille)
	return im


# ======================================================================
# Personnages (fond transparent, posés par-dessus la case)
# ======================================================================

const PEAUX := [Color("f0c8a0"), Color("c89068"), Color("8a5a3a"), Color("e0b088")]


static func personne(habit: Color, peau: Color, role: int, enfant: bool, dort: bool) -> Image:
	## role : 0 villageois, 1 chef, 2 prêtre, 3 le Voyageur
	var im := _img()
	var cheveux := peau.darkened(0.6)
	habit = habit.lightened(0.15)
	if dort:
		for x in range(2, 8):
			im.set_pixel(x, 3, habit.darkened(0.2))
			im.set_pixel(x, 4, habit.darkened(0.35))
		im.set_pixel(1, 3, peau)
		im.set_pixel(1, 2, cheveux)
		return im
	var h := 1 if enfant else 0  # les enfants sont plus petits
	var cx := 4
	# tête
	im.set_pixel(cx, h, peau)
	im.set_pixel(cx + 1, h, peau)
	if role == 1:  # couronne
		im.set_pixel(cx, h, Color("ffd040"))
		im.set_pixel(cx + 1, h, Color("ffd040"))
		im.set_pixel(cx, h + 1, peau)
		im.set_pixel(cx + 1, h + 1, peau)
		h += 1
	else:
		im.set_pixel(cx - 1, h, cheveux)
	# corps
	var bas := MY - 1 if role == 2 else MY - 2
	for y in range(h + 1, bas + 1):
		for x in range(cx - 1, cx + 3):
			if y == h + 1 and (x == cx - 1 or x == cx + 2):
				im.set_pixel(x, y, habit.darkened(0.25))  # épaules
			else:
				im.set_pixel(x, y, habit)
	# bras
	if not enfant:
		im.set_pixel(cx - 2, h + 2, peau)
		im.set_pixel(cx + 3, h + 2, peau)
	# jambes
	if role != 2:
		im.set_pixel(cx, MY - 1, Color("3a2a1a"))
		im.set_pixel(cx + 1, MY - 1, Color("3a2a1a"))
	if role == 3:  # la lanterne du Voyageur
		im.set_pixel(cx + 4, h + 2, Color("fff080"))
		im.set_pixel(cx + 4, h + 3, Color("ffd040"))
	return im


static func selection_cadre() -> Image:
	var im := _img()
	for x in MX:
		im.set_pixel(x, 0, Color(1, 1, 1, 0.9))
		im.set_pixel(x, MY - 1, Color(1, 1, 1, 0.9))
	for y in MY:
		im.set_pixel(0, y, Color(1, 1, 1, 0.9))
		im.set_pixel(MX - 1, y, Color(1, 1, 1, 0.9))
	return im


# ======================================================================
# Sprites 3/4 rendus avec Blender (images/sprites/, voir outils/blender/sprites_jeu.py)
# ======================================================================

const DOSSIER := "res://images/sprites/"
const Objets := preload("res://images/sprites/objets.gd")


func objet(nom: String) -> Image:
	## Image d'un objet 3/4 (RGBA8), chargée une seule fois.
	var cle := "3d_" + nom
	if not _cache.has(cle):
		var tex: Texture2D = load(DOSSIER + nom + ".png")
		var im := tex.get_image()
		if im.is_compressed():
			im.decompress()
		im.convert(Image.FORMAT_RGBA8)
		_cache[cle] = im
	return _cache[cle]


static func ancre(nom: String) -> Vector2:
	return Objets.OBJETS[nom]["ancre"]


static func _teinter(im: Image, c: Color) -> Image:
	## Multiplie un calque blanc ombré par une couleur (habit, teint).
	var r: Image = im.duplicate()
	for y in r.get_height():
		for x in r.get_width():
			var p := r.get_pixel(x, y)
			if p.a > 0.0:
				r.set_pixel(x, y, Color(p.r * c.r, p.g * c.g, p.b * c.b, p.a))
	return r


func pnj_3d(role: String, habit: Color, peau: Color) -> Image:
	## Habitant 3/4 : calques habit (teinté par le culte) + peau (teint) + fixe (cheveux, braies).
	var cle := "pnj3d_%s_%s_%s" % [role, habit.to_html(), peau.to_html()]
	if not _cache.has(cle):
		var fixe := objet("pnj_%s_fixe" % role)
		var im := Image.create(fixe.get_width(), fixe.get_height(), false, Image.FORMAT_RGBA8)
		im.fill(Color(0, 0, 0, 0))
		var r := Rect2i(Vector2i.ZERO, fixe.get_size())
		im.blend_rect(fixe, r, Vector2i.ZERO)
		im.blend_rect(_teinter(objet("pnj_%s_habit" % role), habit), r, Vector2i.ZERO)
		im.blend_rect(_teinter(objet("pnj_%s_peau" % role), peau), r, Vector2i.ZERO)
		_cache[cle] = im
	return _cache[cle]
