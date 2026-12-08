"""Sprites 3/4 de Civilisation, modélisés et rendus par script dans Blender (module bpy).

Usage : python3 outils/blender/sprites_jeu.py <dossier_projet>
Écrit dans images/sprites/ : un PNG par objet + objets.json (taille et point d'ancrage).

Projection : caméra orthographique à 45° vers le nord, puis étirement vertical (× √2)
pour que le sol garde exactement la grille du jeu vue de dessus (1 case = 10 × 6 micro-pixels)
pendant que les murs montent vers le haut de l'écran (1 unité de hauteur = 6 micro-pixels).
1 unité Blender = 1 case. Le point d'ancrage = centre de l'emprise au sol.
"""
import json
import math
import os
import sys

import bpy
from mathutils import Vector
from PIL import Image

PROJET = sys.argv[1] if len(sys.argv) > 1 else "."
SORTIE = os.path.join(PROJET, "images", "sprites")
MICRO_X, MICRO_Y = 10, 6       # micro-pixels par case
K = 40                         # pixels par unité au rendu (avant réduction)
ELEV = math.radians(45)
META = {}


# ======================================================================
# Outils
# ======================================================================

def vider():
    bpy.ops.wm.read_factory_settings(use_empty=True)


def materiau(nom, couleur, rugosite=0.8, bruit=0.0, echelle=8.0, emission=0.0):
    m = bpy.data.materials.new(nom)
    m.use_nodes = True
    nt = m.node_tree
    bsdf = nt.nodes["Principled BSDF"]
    bsdf.inputs["Roughness"].default_value = rugosite
    if bruit > 0:
        tex = nt.nodes.new("ShaderNodeTexNoise")
        tex.inputs["Scale"].default_value = echelle
        ramp = nt.nodes.new("ShaderNodeValToRGB")
        ramp.color_ramp.elements[0].color = tuple(max(0, v * (1 - bruit)) for v in couleur) + (1,)
        ramp.color_ramp.elements[1].color = tuple(min(1, v * (1 + bruit)) for v in couleur) + (1,)
        nt.links.new(tex.outputs["Fac"], ramp.inputs["Fac"])
        nt.links.new(ramp.outputs["Color"], bsdf.inputs["Base Color"])
    else:
        bsdf.inputs["Base Color"].default_value = (*couleur, 1.0)
    if emission > 0:
        bsdf.inputs["Emission Color"].default_value = (*couleur, 1.0)
        bsdf.inputs["Emission Strength"].default_value = emission
    return m


def boite(taille, position, mat, biseau=0.0, rotation=(0, 0, 0)):
    bpy.ops.mesh.primitive_cube_add(size=1, location=position, rotation=rotation)
    o = bpy.context.object
    o.scale = taille
    bpy.ops.object.transform_apply(scale=True)
    if biseau > 0:
        mod = o.modifiers.new("biseau", "BEVEL")
        mod.width = biseau
        mod.segments = 2
    o.data.materials.append(mat)
    return o


def toit_deux_pans(L, P, z, hauteur, debord, mat, rangs=None):
    """Toit à deux pans, faîtage est-ouest. `rangs` : matériau des rangées (tuiles, chaume)."""
    verts = []
    for x in (-L / 2 - debord, L / 2 + debord):
        verts += [(x, -P / 2 - debord, z), (x, P / 2 + debord, z), (x, 0, z + hauteur)]
    faces = [(0, 1, 2), (3, 5, 4), (0, 3, 4, 1), (1, 4, 5, 2), (2, 5, 3, 0)]
    me = bpy.data.meshes.new("toit")
    me.from_pydata(verts, [], faces)
    toit = bpy.data.objects.new("toit", me)
    bpy.context.collection.objects.link(toit)
    toit.modifiers.new("epaisseur", "SOLIDIFY").thickness = 0.2
    toit.data.materials.append(mat)
    if rangs:
        # Rangées horizontales sur le pan sud (celui qu'on voit)
        n = 5
        for k in range(n):
            t = (k + 0.5) / n
            y = -P / 2 - debord + t * (P / 2 + debord)
            zz = z + t * hauteur
            boite((L + 2 * debord, 0.08, 0.06), (0, y - 0.03, zz + 0.12), rangs,
                  rotation=(-math.atan2(hauteur, P / 2 + debord), 0, 0))
    return toit


def sol_ombre(taille):
    """Plan attrapeur d'ombres : seules les ombres portées apparaissent (transparentes)."""
    bpy.ops.mesh.primitive_plane_add(size=taille, location=(0, 0, 0))
    bpy.context.object.is_shadow_catcher = True


def rendre(nom, largeur_u, haut_u, bas_u, echantillons=48):
    """Rend la scène et l'enregistre réduite à la grille du jeu.
    largeur_u : largeur de l'image en unités ; haut_u / bas_u : étendue au-dessus / au-dessous
    de l'ancrage, en unités d'écran après étirement (≈ cases)."""
    s = bpy.context.scene
    s.render.engine = "CYCLES"
    s.cycles.device = "CPU"
    s.cycles.samples = echantillons
    s.render.film_transparent = True
    s.view_settings.view_transform = "Standard"
    s.view_settings.exposure = -1.2
    monde = bpy.data.worlds.new("monde")
    monde.use_nodes = True
    monde.node_tree.nodes["Background"].inputs["Color"].default_value = (0.45, 0.5, 0.6, 1)
    monde.node_tree.nodes["Background"].inputs["Strength"].default_value = 0.4
    s.world = monde
    # Hauteur de l'image avant étirement (unités d'écran × sin45)
    hauteur_u = (haut_u + bas_u) * math.sin(ELEV)
    s.render.resolution_x = int(round(largeur_u * K))
    s.render.resolution_y = int(round(hauteur_u * K))
    # La caméra vise un point tel que l'ancrage (origine) tombe à `bas_u` du bas de l'image.
    decal = (haut_u - bas_u) / 2 * math.sin(ELEV)   # en unités d'écran non étirées
    # Monter le point visé de dz déplace l'image vers le haut de dz·cos(45°)
    zc = decal / math.cos(ELEV)
    cible = Vector((0, 0, zc))
    dist = 40
    pos = cible + Vector((0, -dist * math.cos(ELEV), dist * math.sin(ELEV)))
    bpy.ops.object.camera_add(location=pos)
    cam = bpy.context.object
    cam.data.type = "ORTHO"
    cam.data.sensor_fit = "HORIZONTAL"
    cam.data.ortho_scale = largeur_u
    cam.rotation_euler = (cible - pos).to_track_quat("-Z", "Y").to_euler()
    s.camera = cam
    bpy.ops.object.light_add(type="SUN", rotation=(math.radians(48), math.radians(-28), math.radians(-35)))
    bpy.context.object.data.energy = 4.5
    bpy.context.object.data.angle = math.radians(6)
    tmp = f"/tmp/rendu_{nom}.png"
    s.render.filepath = tmp
    bpy.ops.render.render(write_still=True)
    # Réduction à la grille : MICRO_X par unité en largeur, MICRO_Y par case en hauteur
    im = Image.open(tmp).convert("RGBA")
    w = max(1, round(largeur_u * MICRO_X))
    h = max(1, round((haut_u + bas_u) * MICRO_Y))
    im = im.resize((w, h), Image.LANCZOS)
    # Ombres portées plus légères (sinon elles deviennent de gros pavés noirs en ASCII)
    px = im.load()
    for yy in range(h):
        for xx in range(w):
            r, g, b, a = px[xx, yy]
            if a < 250 and max(r, g, b) < 40:
                px[xx, yy] = (r, g, b, a // 2)
    im.save(os.path.join(SORTIE, nom + ".png"))
    im.resize((w * 6, h * 6), Image.NEAREST).save(f"/tmp/apercu_{nom}.png")
    META[nom] = {"taille": [w, h], "ancre": [w / 2.0, h - bas_u * MICRO_Y]}


# ======================================================================
# Modèles
# ======================================================================

def maison(L, P, toit_couleur, toit_bruit, porte_sud=True, variante=0):
    pierre = materiau("pierre", (0.45, 0.42, 0.38), bruit=0.35, echelle=14)
    crepi = materiau("crepi", [(0.82, 0.74, 0.6), (0.78, 0.7, 0.62), (0.7, 0.62, 0.5)][variante % 3], bruit=0.12)
    toit = materiau("toit", toit_couleur, bruit=toit_bruit, echelle=25)
    rangs = materiau("rangs", tuple(v * 0.7 for v in toit_couleur), bruit=0.2, echelle=25)
    bois = materiau("bois", (0.35, 0.22, 0.12), bruit=0.25, echelle=30)
    vitre = materiau("vitre", (0.95, 0.8, 0.4), rugosite=0.3, emission=0.3)
    H = 1.9
    boite((L, P, 0.4), (0, 0, 0.2), pierre, 0.04)
    boite((L - 0.1, P - 0.1, H - 0.4), (0, 0, 0.4 + (H - 0.4) / 2), crepi, 0.03)
    toit_deux_pans(L - 0.1, P - 0.1, H, 1.1, 0.3, toit, rangs)
    if porte_sud:
        boite((0.9, 0.1, 1.4), (-L / 2 + 2.5, -P / 2 - 0.02, 0.7), bois)
    boite((0.7, 0.08, 0.5), (L / 2 - 1.3, -P / 2 - 0.02, 1.2), vitre)
    for dx in (-0.5, 0.5):
        boite((0.3, 0.06, 0.55), (L / 2 - 1.3 + dx, -P / 2 - 0.03, 1.2), bois)
    boite((0.45, 0.45, 1.1), (L / 2 - 1.2, 0.5, H + 0.8), pierre, 0.03)
    sol_ombre(30)


def temple(L, P):
    pierre = materiau("pierre_claire", (0.75, 0.72, 0.65), bruit=0.15, echelle=10)
    socle = materiau("socle", (0.5, 0.48, 0.44), bruit=0.3, echelle=14)
    tuile = materiau("tuile", (0.45, 0.3, 0.25), bruit=0.3, echelle=30)
    rangs = materiau("rangs_t", (0.32, 0.2, 0.16), bruit=0.2, echelle=25)
    bois = materiau("bois", (0.3, 0.18, 0.1), bruit=0.25, echelle=30)
    or_ = materiau("or", (1.0, 0.75, 0.25), rugosite=0.3, emission=0.4)
    boite((L, P, 0.6), (0, 0, 0.3), socle, 0.05)
    H = 3.2
    boite((L - 1.2, P - 1.2, H), (0, 0.3, 0.6 + H / 2), pierre, 0.04)
    # Colonnade en façade
    for k in range(6):
        x = -L / 2 + 0.8 + k * (L - 1.6) / 5
        bpy.ops.mesh.primitive_cylinder_add(radius=0.28, depth=H, location=(x, -P / 2 + 0.6, 0.6 + H / 2))
        bpy.ops.object.shade_smooth()
        bpy.context.object.data.materials.append(pierre)
    boite((L, P, 0.3), (0, 0, 0.6 + H + 0.15), pierre, 0.04)
    toit_deux_pans(L, P, 0.6 + H + 0.3, 2.2, 0.3, tuile, rangs)
    boite((1.6, 0.15, 2.4), (0, -P / 2 + 1.2, 0.6 + 1.2), bois)
    # Symbole doré au fronton
    bpy.ops.mesh.primitive_uv_sphere_add(radius=0.5, location=(0, -P / 2 - 0.1, 0.6 + H + 1.0))
    bpy.context.object.data.materials.append(or_)
    sol_ombre(40)


def salle_chef(L, P):
    bois = materiau("poutres", (0.3, 0.19, 0.1), bruit=0.3, echelle=20)
    torchis = materiau("torchis", (0.8, 0.7, 0.52), bruit=0.15)
    tuile = materiau("tuile_rouge", (0.62, 0.22, 0.15), bruit=0.3, echelle=30)
    rangs = materiau("rangs_r", (0.42, 0.14, 0.1), bruit=0.2, echelle=25)
    pierre = materiau("pierre", (0.45, 0.42, 0.38), bruit=0.35, echelle=14)
    rouge = materiau("etendard", (0.75, 0.15, 0.12))
    H = 2.8
    boite((L, P, 0.5), (0, 0, 0.25), pierre, 0.05)
    boite((L - 0.1, P - 0.1, H - 0.5), (0, 0, 0.5 + (H - 0.5) / 2), torchis, 0.03)
    for x in (-L / 2 + 0.1, -L / 6, L / 6, L / 2 - 0.1):
        boite((0.18, 0.18, H - 0.5), (x, -P / 2 + 0.02, 0.5 + (H - 0.5) / 2), bois)
    boite((L, 0.2, 0.18), (0, -P / 2, H), bois)
    toit_deux_pans(L - 0.1, P - 0.1, H, 1.9, 0.35, tuile, rangs)
    boite((1.2, 0.1, 1.8), (0, -P / 2 - 0.02, 1.4), bois)
    for x in (-1.4, 1.4):
        boite((0.6, 0.05, 1.1), (x, -P / 2 - 0.05, 1.9), rouge)
    sol_ombre(30)


def puits():
    pierre = materiau("pierre", (0.55, 0.53, 0.5), bruit=0.3, echelle=14)
    eau = materiau("eau", (0.15, 0.3, 0.7), rugosite=0.1)
    bois = materiau("bois", (0.35, 0.22, 0.12), bruit=0.25, echelle=30)
    tuile = materiau("tuile", (0.5, 0.25, 0.18), bruit=0.3, echelle=30)
    bpy.ops.mesh.primitive_cylinder_add(radius=0.42, depth=0.6, location=(0, 0, 0.3))
    bpy.context.object.data.materials.append(pierre)
    bpy.ops.mesh.primitive_cylinder_add(radius=0.32, depth=0.62, location=(0, 0, 0.31))
    bpy.context.object.data.materials.append(eau)
    for x in (-0.38, 0.38):
        boite((0.08, 0.08, 1.2), (x, 0, 0.6), bois)
    toit_deux_pans(0.9, 0.7, 1.2, 0.35, 0.1, tuile)
    sol_ombre(6)


def arbre(saison, variante):
    tronc = materiau("tronc", (0.32, 0.22, 0.14), bruit=0.3, echelle=30)
    couleurs = [(0.28, 0.55, 0.2), (0.2, 0.45, 0.15), (0.7, 0.42, 0.12), (0.9, 0.93, 0.96)]
    feuille = materiau("feuilles", couleurs[saison], bruit=0.35, echelle=6)
    h = 1.6 + 0.3 * variante
    bpy.ops.mesh.primitive_cylinder_add(radius=0.12, depth=h, location=(0, 0, h / 2))
    bpy.context.object.data.materials.append(tronc)
    if saison == 3:
        # Hiver : branches nues et un peu de neige
        for k in range(5):
            a = k * 1.3 + variante
            boite((0.06, 0.06, 0.8), (0.25 * math.cos(a), 0.25 * math.sin(a), h - 0.1), tronc,
                  rotation=(0.6 * math.sin(a), 0.6 * math.cos(a), 0))
        bpy.ops.mesh.primitive_ico_sphere_add(radius=0.3, location=(0, 0, h + 0.1))
        bpy.context.object.data.materials.append(feuille)
    else:
        import random
        r = random.Random(variante * 7 + saison)
        for k in range(5):
            bpy.ops.mesh.primitive_ico_sphere_add(subdivisions=2, radius=0.45 + r.random() * 0.25,
                                                  location=(r.uniform(-0.35, 0.35), r.uniform(-0.3, 0.3), h + r.uniform(0, 0.6)))
            bpy.ops.object.shade_smooth()
            bpy.context.object.data.materials.append(feuille)
    sol_ombre(6)


def personnage(calque, role, enfant=False):
    """Calques séparés pour pouvoir teinter dans le jeu :
    'habit' (blanc, prend la couleur du culte), 'peau' (blanc, prend le teint), 'fixe' (cheveux, braies…)."""
    blanc = materiau("blanc", (0.92, 0.92, 0.92), bruit=0.08, echelle=20)
    noir = materiau("invisible", (0, 0, 0))
    cheveux = materiau("cheveux", (0.18, 0.11, 0.06))
    braies = materiau("braies", (0.24, 0.18, 0.12))
    or_ = materiau("or", (1.0, 0.75, 0.2), rugosite=0.3)
    m_habit = blanc if calque == "habit" else None
    m_peau = blanc if calque == "peau" else None
    m_fixe = calque == "fixe"
    e = 0.72 if enfant else 1.0

    def ajoute(mat_si_calque, mat_fixe, op, **kw):
        op(**kw)
        o = bpy.context.object
        if mat_si_calque is not None:
            o.data.materials.append(mat_si_calque)
        elif m_fixe and mat_fixe is not None:
            o.data.materials.append(mat_fixe)
        else:
            o.hide_render = True  # absent de ce calque…
            # …mais il doit quand même cacher ce qui est derrière : on garde un double « trou »
            o2 = o.copy()
            o2.data = o.data.copy()
            bpy.context.collection.objects.link(o2)
            o2.hide_render = False
            o2.data.materials.clear()
            o2.data.materials.append(noir)
            o2.is_holdout = True
        return o

    longue = role == "pretre"
    if not longue:
        for dx in (-0.12, 0.12):
            ajoute(None, braies, bpy.ops.mesh.primitive_cylinder_add, radius=0.09 * e, depth=0.6 * e,
                   location=(dx * e, 0, 0.3 * e))
    bas = 0.0 if longue else 0.45
    ajoute(m_habit, None, bpy.ops.mesh.primitive_cone_add, radius1=(0.38 if longue else 0.33) * e, radius2=0.2 * e,
           depth=(1.25 - bas) * e, location=(0, 0, (bas + (1.25 - bas) / 2) * e))
    ajoute(None, braies, bpy.ops.mesh.primitive_torus_add, major_radius=0.27 * e, minor_radius=0.04 * e,
           location=(0, 0, 0.85 * e))
    for s in (-1, 1):
        ajoute(m_habit, None, bpy.ops.mesh.primitive_cylinder_add, radius=0.07 * e, depth=0.55 * e,
               location=(s * 0.31 * e, 0, 0.88 * e), rotation=(0, -s * 0.2, 0))
        ajoute(m_peau, None, bpy.ops.mesh.primitive_uv_sphere_add, radius=0.08 * e, location=(s * 0.38 * e, 0, 0.62 * e))
    ajoute(m_peau, None, bpy.ops.mesh.primitive_uv_sphere_add, radius=0.21 * e, location=(0, 0, 1.47 * e))
    o = ajoute(None, cheveux, bpy.ops.mesh.primitive_uv_sphere_add, radius=0.22 * e, location=(0, 0.04 * e, 1.53 * e))
    if role == "chef":
        ajoute(None, or_, bpy.ops.mesh.primitive_cylinder_add, radius=0.18, depth=0.14, location=(0, 0, 1.72))
    if calque == "fixe":
        sol_ombre(4)  # l'ombre portée une seule fois


# ======================================================================
# Production
# ======================================================================

if __name__ == "__main__":
    os.makedirs(SORTIE, exist_ok=True)
    # Second argument facultatif : ne refaire qu'un groupe (maisons, batiments, arbres, pnj)
    seul = sys.argv[2] if len(sys.argv) > 2 else ""
    chemin_meta = os.path.join(SORTIE, "objets.json")
    if seul and os.path.exists(chemin_meta):
        with open(chemin_meta) as f:
            META.update(json.load(f))
    if seul in ("", "maisons"):
        toits = {"chaume": ((0.62, 0.48, 0.22), 0.4), "tuiles": ((0.6, 0.28, 0.18), 0.3), "ardoise": ((0.35, 0.37, 0.42), 0.25)}
        for k, (nom, (col, br)) in enumerate(toits.items()):
            for sud in (True, False):
                vider()
                maison(6, 5, col, br, sud, k)
                rendre(f"maison_{nom}_{'s' if sud else 'n'}", 7, 5.2, 3.0)
    if seul in ("", "batiments"):
        vider()
        temple(13, 9)
        rendre("temple", 14, 12.0, 5.0)
        vider()
        salle_chef(9, 7)
        rendre("salle_chef", 10, 9.0, 4.0)
        vider()
        puits()
        rendre("puits", 2, 2.4, 1.0)
    if seul in ("", "arbres"):
        for saison in range(4):
            for v in range(2):
                vider()
                arbre(saison, v)
                rendre(f"arbre_{saison}_{v}", 2, 3.4, 0.8)
    if seul in ("", "pnj"):
        for role in ("villageois", "chef", "pretre", "enfant"):
            for calque in ("habit", "peau", "fixe"):
                vider()
                personnage(calque, role if role != "enfant" else "villageois", enfant=role == "enfant")
                rendre(f"pnj_{role}_{calque}", 1, 2.4, 0.6, echantillons=32)
    with open(chemin_meta, "w") as f:
        json.dump(META, f, indent=1)
    # Même chose en GDScript : un fichier .json ne serait pas inclus dans l'export Android.
    with open(os.path.join(SORTIE, "objets.gd"), "w") as f:
        f.write("extends RefCounted\n## Généré par outils/blender/sprites_jeu.py : taille et ancrage de chaque sprite.\n\nconst OBJETS := {\n")
        for nom, m in META.items():
            f.write(f'\t"{nom}": {{"taille": Vector2i({m["taille"][0]}, {m["taille"][1]}), "ancre": Vector2({m["ancre"][0]}, {m["ancre"][1]})}},\n')
        f.write("}\n")
    print("sprites terminés :", len(META))
