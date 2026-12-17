// multi_network / human_shader : propagation du reseau humain (boucle feedback)
// Espace deplie de la boite : texture carree couvrant x,y dans [-0.5, 1.5] (sol au centre, murs autour).
// Les coins du carre ne sont pas dans la boite : on y "replie" les voisins pour passer d'un mur a l'autre.
// Entree 1 : personnes (8 x 1 : x, y, presente, id) venant des clusters Augmenta et/ou du trig manuel.
// Etat : R = atteint (0/1), G = niveau de colonisation (0-1), B = temps d'arrivee (s), A = halo des personnes au sol
uniform vec4 uT;   // x = temps, y = dt, z = vitesse du front (unites/s), w = duree de colonisation (s)
uniform vec4 uP;   // z = rayon de depart (le reste n'est plus utilise : positions dans l'entree 1)
uniform vec4 uD;   // x = retour de la nature quand personne n'est la (par s), y = irregularite du front, z = hauteur des murs, w = graine

out vec4 fragColor;

float hash(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7)) + uD.w * 0.71) * 43758.5453); }

vec2 toWorld(vec2 uv) { return uv * 2.0 - 0.5; }
vec2 toUV(vec2 w) { return (w + 0.5) * 0.5; }

// 0 sol, 1 nord, 2 est, 3 sud, 4 ouest, -1 hors boite
int region(vec2 w) {
	float H = uD.z;
	if (w.x >= 0.0 && w.x <= 1.0 && w.y >= 0.0 && w.y <= 1.0) return 0;
	if (w.x >= 0.0 && w.x <= 1.0 && w.y > 1.0 && w.y <= 1.0 + H) return 1;
	if (w.y >= 0.0 && w.y <= 1.0 && w.x > 1.0 && w.x <= 1.0 + H) return 2;
	if (w.x >= 0.0 && w.x <= 1.0 && w.y < 0.0 && w.y >= -H) return 3;
	if (w.y >= 0.0 && w.y <= 1.0 && w.x < 0.0 && w.x >= -H) return 4;
	return -1;
}

// voisin q de p : si q tombe dans un coin, on passe sur le mur adjacent (arete verticale de la boite)
vec2 wrapNeighbor(int rp, vec2 q) {
	if (q.x < 0.0 && q.y > 1.0) { if (rp == 1) return vec2(-(q.y - 1.0), 1.0 + q.x); if (rp == 4) return vec2(q.y - 1.0, 1.0 - q.x); }
	if (q.x > 1.0 && q.y > 1.0) { if (rp == 1) return vec2(q.y, 2.0 - q.x); if (rp == 2) return vec2(2.0 - q.y, q.x); }
	if (q.x > 1.0 && q.y < 0.0) { if (rp == 2) return vec2(1.0 + q.y, 1.0 - q.x); if (rp == 3) return vec2(1.0 - q.y, q.x - 1.0); }
	if (q.x < 0.0 && q.y < 0.0) { if (rp == 3) return vec2(q.y, -q.x); if (rp == 4) return vec2(-q.y, q.x); }
	return q;
}

void main()
{
	ivec2 ts = textureSize(sTD2DInputs[0], 0);
	ivec2 px = ivec2(gl_FragCoord.xy);
	vec2 uv = (vec2(px) + 0.5) / vec2(ts);
	vec2 w = toWorld(uv);
	int rp = region(w);
	if (rp < 0) { fragColor = vec4(0.0); return; }

	vec4 st = texelFetch(sTD2DInputs[0], px, 0);
	float reached = st.r, level = st.g, tr = st.b;
	float T = uT.x, dt = uT.y;
	// personnes presentes : chacune est un point de depart du reseau humain
	bool present = false;
	float halo = 0.0;
	for (int i = 0; i < 8; i++) {
		vec4 pp = texelFetch(sTD2DInputs[1], ivec2(i, 0), 0);
		if (pp.z < 0.5) continue;
		present = true;
		float d = distance(w, pp.xy);
		if (rp == 0) halo += exp(-d * d / 0.0012);
		if (d < uP.z && reached < 0.5) { reached = 1.0; tr = T; }
	}

	// propagation du front, y compris d'une face a l'autre
	if (present && reached < 0.5) {
		float cell = 2.0 / float(ts.x);
		bool near = false;
		for (int dy = -1; dy <= 1; dy++)
		for (int dx = -1; dx <= 1; dx++) {
			if (dx == 0 && dy == 0) continue;
			vec2 q = wrapNeighbor(rp, w + vec2(dx, dy) * cell);
			if (region(q) < 0) continue;
			vec2 quv = toUV(q);
			vec4 n = texelFetch(sTD2DInputs[0], clamp(ivec2(quv * vec2(ts)), ivec2(0), ts - 1), 0);
			if (n.r > 0.5) near = true;
		}
		if (near) {
			float prob = uT.z / cell * dt;
			prob *= mix(1.0, 0.2 + 1.6 * hash(floor(w * 40.0)), uD.y);   // front irregulier
			if (hash(vec2(px) + fract(T * 7.13)) < prob) { reached = 1.0; tr = T; }
		}
	}

	if (reached > 0.5) {
		if (present) level = min(1.0, level + dt / max(uT.w, 0.01));
		else level = max(0.0, level - dt * uD.x);
		if (!present && level <= 0.0) { reached = 0.0; tr = 0.0; }
	}
	fragColor = vec4(reached, level, tr, halo);
}
