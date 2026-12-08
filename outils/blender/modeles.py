"""Modèles 3D de Civilisation, construits par script dans Blender (module bpy).

Usage : python3 outils/blender/modeles.py <dossier_sortie>
Produit des rendus vus de trois-quarts (caméra orthographique, fond transparent) :
 - maison.png / maison_hd.png
 - villageois_<couleur>.png (+ _hd)
"""
import math
import sys
import bpy
from mathutils import Vector

SORTIE = sys.argv[1] if len(sys.argv) > 1 else "/tmp/blender"


def vider():
    bpy.ops.wm.read_factory_settings(use_empty=True)


def materiau(nom, couleur, rugosite=0.8, bruit=0.0, echelle=8.0):
    """Matériau simple ; `bruit` ajoute des variations de teinte (pierre, chaume, bois)."""
    m = bpy.data.materials.new(nom)
    m.use_nodes = True
    nt = m.node_tree
    bsdf = nt.nodes["Principled BSDF"]
    bsdf.inputs["Roughness"].default_value = rugosite
    c = (*couleur, 1.0)
    if bruit > 0:
        tex = nt.nodes.new("ShaderNodeTexNoise")
        tex.inputs["Scale"].default_value = echelle
        ramp = nt.nodes.new("ShaderNodeValToRGB")
        ramp.color_ramp.elements[0].color = tuple(max(0, v * (1 - bruit)) for v in couleur) + (1,)
        ramp.color_ramp.elements[1].color = tuple(min(1, v * (1 + bruit)) for v in couleur) + (1,)
        nt.links.new(tex.outputs["Fac"], ramp.inputs["Fac"])
        nt.links.new(ramp.outputs["Color"], bsdf.inputs["Base Color"])
    else:
        bsdf.inputs["Base Color"].default_value = c
    return m


def boite(nom, taille, position, mat, biseau=0.0):
    bpy.ops.mesh.primitive_cube_add(size=1, location=position)
    o = bpy.context.object
    o.name = nom
    o.scale = taille
    bpy.ops.object.transform_apply(scale=True)
    if biseau > 0:
        mod = o.modifiers.new("biseau", "BEVEL")
        mod.width = biseau
        mod.segments = 2
    o.data.materials.append(mat)
    return o


def maison(origine=(0, 0, 0)):
    """Maison de village : murs crépis sur soubassement de pierre, toit de chaume à deux pans,
    porte en bois, fenêtre, cheminée."""
    ox, oy, oz = origine
    L, P, H = 5.0, 4.0, 2.7
    pierre = materiau("pierre", (0.45, 0.42, 0.38), bruit=0.35, echelle=14)
    crepi = materiau("crepi", (0.82, 0.74, 0.6), bruit=0.12, echelle=6)
    chaume = materiau("chaume", (0.62, 0.48, 0.22), bruit=0.4, echelle=25)
    bois = materiau("bois", (0.35, 0.22, 0.12), bruit=0.25, echelle=30)
    vitre = materiau("vitre", (0.95, 0.8, 0.4), rugosite=0.3)
    boite("soubassement", (L, P, 0.6), (ox, oy, oz + 0.3), pierre, 0.05)
    boite("murs", (L - 0.1, P - 0.1, H - 0.6), (ox, oy, oz + 0.6 + (H - 0.6) / 2), crepi, 0.03)
    # Toit : prisme (deux pans), avec débord
    debord = 0.3
    hauteur_toit = 1.6
    verts = []
    for x in (-L / 2 - debord, L / 2 + debord):
        verts += [(ox + x, oy - P / 2 - debord, oz + H), (ox + x, oy + P / 2 + debord, oz + H),
                  (ox + x, oy, oz + H + hauteur_toit)]
    faces = [(0, 1, 2), (3, 5, 4), (0, 3, 4, 1), (1, 4, 5, 2), (2, 5, 3, 0)]
    me = bpy.data.meshes.new("toit")
    me.from_pydata(verts, [], faces)
    toit = bpy.data.objects.new("toit", me)
    bpy.context.collection.objects.link(toit)
    sol = toit.modifiers.new("epaisseur", "SOLIDIFY")
    sol.thickness = 0.25
    toit.data.materials.append(chaume)
    # Porte et fenêtre sur la façade sud (vers la caméra)
    boite("porte", (0.9, 0.1, 1.7), (ox - 0.9, oy - P / 2 - 0.02, oz + 0.85 + 0.05), bois)
    boite("fenetre", (0.8, 0.08, 0.6), (ox + 1.2, oy - P / 2 - 0.02, oz + 1.7), vitre)
    boite("cadre", (0.95, 0.06, 0.1), (ox + 1.2, oy - P / 2 - 0.04, oz + 1.4), bois)
    boite("volet_g", (0.35, 0.06, 0.65), (ox + 0.62, oy - P / 2 - 0.03, oz + 1.7), bois)
    boite("volet_d", (0.35, 0.06, 0.65), (ox + 1.78, oy - P / 2 - 0.03, oz + 1.7), bois)
    # Cheminée
    boite("cheminee", (0.5, 0.5, 1.6), (ox + 1.4, oy + 0.6, oz + H + 1.2), pierre, 0.03)


def villageois(couleur, origine=(0, 0, 0), peau=(0.85, 0.62, 0.45), role="villageois"):
    """Villageois stylisé : tunique évasée à la couleur de son culte, tête, cheveux, bras, jambes."""
    ox, oy, oz = origine
    tissu = materiau("tissu", couleur, bruit=0.15, echelle=20)
    m_peau = materiau("peau", peau, rugosite=0.6)
    cheveux = materiau("cheveux", (0.18, 0.11, 0.06))
    sombre = materiau("braies", (0.22, 0.17, 0.12))
    longue = role == "pretre"
    # Jambes
    if not longue:
        for dx in (-0.12, 0.12):
            bpy.ops.mesh.primitive_cylinder_add(radius=0.09, depth=0.6, location=(ox + dx, oy, oz + 0.3))
            bpy.context.object.data.materials.append(sombre)
    # Tunique (cône tronqué)
    bas = 0.0 if longue else 0.45
    bpy.ops.mesh.primitive_cone_add(radius1=0.38 if longue else 0.33, radius2=0.2, depth=1.15 - bas + 0.1,
                                    location=(ox, oy, oz + bas + (1.25 - bas) / 2))
    bpy.ops.object.shade_smooth()
    bpy.context.object.data.materials.append(tissu)
    # Ceinture
    bpy.ops.mesh.primitive_torus_add(major_radius=0.27, minor_radius=0.04, location=(ox, oy, oz + 0.85))
    bpy.context.object.data.materials.append(sombre)
    # Bras
    for s in (-1, 1):
        bpy.ops.mesh.primitive_cylinder_add(radius=0.07, depth=0.55, location=(ox + s * 0.31, oy, oz + 0.88),
                                            rotation=(0, -s * 0.2, 0))
        bpy.context.object.data.materials.append(tissu)
        bpy.ops.mesh.primitive_uv_sphere_add(radius=0.08, location=(ox + s * 0.38, oy, oz + 0.62))
        bpy.context.object.data.materials.append(m_peau)
    # Tête et cheveux
    bpy.ops.mesh.primitive_uv_sphere_add(radius=0.2, location=(ox, oy, oz + 1.47))
    bpy.ops.object.shade_smooth()
    bpy.context.object.data.materials.append(m_peau)
    bpy.ops.mesh.primitive_uv_sphere_add(radius=0.21, location=(ox, oy + 0.03, oz + 1.53))
    o = bpy.context.object
    o.scale = (1, 1, 0.7)
    bpy.ops.object.shade_smooth()
    o.data.materials.append(cheveux)
    if role == "chef":
        or_ = materiau("or", (1.0, 0.75, 0.2), rugosite=0.3)
        bpy.ops.mesh.primitive_cylinder_add(radius=0.18, depth=0.12, location=(ox, oy, oz + 1.7))
        bpy.context.object.data.materials.append(or_)


def scene_rendu(fichier, res_x, res_y, centre, echelle_ortho, echantillons=32):
    """Caméra orthographique de trois-quarts (élévation ~55°), soleil venant du haut à gauche."""
    s = bpy.context.scene
    s.render.engine = "CYCLES"
    s.cycles.device = "CPU"
    s.cycles.samples = echantillons
    s.render.film_transparent = True
    s.render.resolution_x = res_x
    s.render.resolution_y = res_y
    s.view_settings.view_transform = "Standard"
    s.view_settings.exposure = -1.3  # assez sombre pour que la rampe de caractères garde de la nuance
    monde = bpy.data.worlds.new("monde")
    monde.use_nodes = True
    monde.node_tree.nodes["Background"].inputs["Color"].default_value = (0.35, 0.38, 0.45, 1)
    monde.node_tree.nodes["Background"].inputs["Strength"].default_value = 0.35
    s.world = monde
    elev = math.radians(42)
    cx, cy, cz = centre
    dist = 30
    cam_pos = (cx, cy - dist * math.cos(elev), cz + dist * math.sin(elev))
    bpy.ops.object.camera_add(location=cam_pos)
    cam = bpy.context.object
    cam.data.type = "ORTHO"
    cam.data.ortho_scale = echelle_ortho
    direction = Vector(centre) - Vector(cam_pos)
    cam.rotation_euler = direction.to_track_quat("-Z", "Y").to_euler()
    s.camera = cam
    bpy.ops.object.light_add(type="SUN", rotation=(math.radians(50), math.radians(-25), math.radians(-30)))
    bpy.context.object.data.energy = 4.0
    bpy.context.object.data.angle = math.radians(8)
    s.render.filepath = fichier
    bpy.ops.render.render(write_still=True)


if __name__ == "__main__":
    import os
    os.makedirs(SORTIE, exist_ok=True)
    # Maison : 6 cases de large → 60 micro-pixels de large en jeu
    for nom, rx, ry, ech in (("maison_hd", 480, 400, 8.5), ("maison", 60, 50, 8.5)):
        vider()
        maison()
        scene_rendu(f"{SORTIE}/{nom}.png", rx, ry, (0, 0, 1.6), ech)
    couleurs = {"or": (0.85, 0.62, 0.15), "vert": (0.3, 0.65, 0.3), "bleu": (0.25, 0.45, 0.85), "rouge": (0.75, 0.22, 0.2)}
    for nom, col in couleurs.items():
        for suffixe, rx, ry in (("_hd", 160, 240), ("", 10, 15)):
            vider()
            role = {"or": "chef", "bleu": "pretre"}.get(nom, "villageois")
            villageois(col, role=role)
            scene_rendu(f"{SORTIE}/villageois_{nom}{suffixe}.png", rx, ry, (0, 0, 0.85), 2.0)
    print("rendus terminés")
