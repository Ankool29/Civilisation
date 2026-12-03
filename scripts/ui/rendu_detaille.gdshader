// Rendu ASCII détaillé : chaque micro-pixel de la scène (petite image en pixel art)
// est dessiné par un caractère de la rampe de densité, choisi selon sa luminosité,
// dans sa propre couleur. La nuit assombrit tout, sauf autour de la lanterne.
shader_type canvas_item;

uniform sampler2D scene : filter_nearest;
uniform sampler2D glyphes : filter_linear;
uniform vec2 scene_taille = vec2(1.0);   // en micro-cellules
uniform vec2 cellule = vec2(6.0, 10.0);  // taille d'une micro-cellule à l'écran (px)
uniform vec2 rect_taille = vec2(1.0);
uniform vec2 decalage = vec2(0.0);       // décalage de la scène (px)
uniform float nb_glyphes = 16.0;
uniform float lumiere = 1.0;
uniform vec2 lanterne = vec2(0.0);       // position de la lanterne (px)
uniform float rayon_lanterne = 200.0;
uniform float fond = 0.42;               // teinte de fond sous les caractères

void fragment() {
	vec2 px = UV * rect_taille + decalage;
	vec2 cell = floor(px / cellule);
	vec2 f = fract(px / cellule);
	if (cell.x < 0.0 || cell.y < 0.0 || cell.x >= scene_taille.x || cell.y >= scene_taille.y) {
		COLOR = vec4(0.0, 0.0, 0.0, 1.0);
	} else {
		vec4 c = texture(scene, (cell + 0.5) / scene_taille);
		vec2 centre = (cell + 0.5) * cellule - decalage;
		float d = distance(centre, lanterne);
		float l = max(lumiere, clamp(1.15 - d / rayon_lanterne, 0.0, 1.0));
		vec3 col = c.rgb * l;
		// L'alpha de la scène indique l'importance : sols discrets (caractères clairsemés),
		// objets et personnages marqués (caractères denses).
		float imp = c.a;
		float lum = dot(col, vec3(0.30, 0.59, 0.11));
		lum = pow(clamp(lum * mix(0.3, 1.45, imp), 0.0, 1.0), 0.8);
		float g = min(floor(lum * nb_glyphes), nb_glyphes - 1.0);
		float a = texture(glyphes, vec2((g + f.x) / nb_glyphes, f.y)).a;
		// Couleur du caractère : plus saturée et lumineuse que le pixel d'origine
		float m = max(max(col.r, col.g), max(col.b, 0.001));
		vec3 vif = col / m * mix(0.45, 1.0, lum);
		vec3 trait = mix(col * 1.35, vif, 0.55) * mix(0.6, 1.0, imp);
		COLOR = vec4(trait * a + col * fond, 1.0);
	}
}
