// Jauge Menace — n'allume que les `segments_allumes` premiers segments du
// calque Grid (décagone : 10 fenêtres centrées sur les arêtes, la première en
// HAUT), dans le sens horaire. Le cadre Face posé par-dessus masque tout ce
// qui n'est pas une fenêtre : il suffit donc de couper le calque par secteur.
shader_type canvas_item;

uniform int segments = 10;
uniform float segments_allumes = 5.0;

void fragment() {
	vec4 c = texture(TEXTURE, UV);
	vec2 d = UV - vec2(0.5);
	// 0 en haut, croissant dans le sens horaire (y écran vers le bas).
	float a = atan(d.x, -d.y);
	float pas = TAU / float(segments);
	float idx = floor(mod(a + pas * 0.5 + TAU, TAU) / pas);
	if (idx >= segments_allumes) {
		c.a = 0.0;
	}
	COLOR = c;
}
