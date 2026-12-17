// multi_network_v1 / state_shader : simulation de colonisation (boucle feedback)
// Sur la boite depliee : les voisins d'un pixel au bord d'un mur sont cherches sur le mur voisin.
// Entree 0 : etat precedent (feedback) ; entree 1 : carte des reseaux
// Etat : R = proprietaire (0 = rien, 1 terre, 2 eau, 3 feu, 4 air)
//        G = temps du dernier changement de proprietaire (s)
//        B = proprietaire precedent
//        A = 1 si le pixel est deja atteint par la croissance
uniform vec4 uT;      // x = temps (s), y = dt (s), z = vitesse de colonisation (px/s par unite de poids), w = seuil de couverture
uniform vec4 uW;      // poids 0-1 : terre, eau, feu, air
uniform vec4 uSp;     // vitesses de croissance (px/s)
uniform vec4 uDl;     // delais de depart (s)
uniform vec4 uC;      // x = graine aleatoire, y = difference de poids minimale

out vec4 fragColor;

float hash(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7)) + uC.x * 0.137) * 43758.5453); }
float comp4(vec4 v, int i) { return i == 1 ? v.x : (i == 2 ? v.y : (i == 3 ? v.z : v.w)); }

// face de la boite depliee (carre 2s x 2s) : 0 sol, 1 nord, 2 est, 3 sud, 4 ouest, -1 coin vide
int faceOf(vec2 q, vec2 size) {
	float s = size.x * 0.5, a = s * 0.5, b = s * 1.5;
	if (q.x < 0.0 || q.y < 0.0 || q.x >= size.x || q.y >= size.y) return -1;
	bool ix = q.x >= a && q.x < b, iy = q.y >= a && q.y < b;
	if (ix && iy) return 0;
	if (ix) return q.y >= b ? 1 : 3;
	if (iy) return q.x >= b ? 2 : 4;
	return -1;
}

// voisin d'un pixel : s'il tombe dans un coin vide, on le replie sur le mur voisin
ivec2 neighbor(ivec2 p, ivec2 d, ivec2 tsize) {
	vec2 size = vec2(tsize);
	vec2 q = vec2(p + d) + 0.5;
	if (faceOf(q, size) >= 0) return p + d;
	float s = size.x * 0.5, a = s * 0.5, b = s * 1.5;
	if (q.x < 0.0 || q.y < 0.0 || q.x >= size.x || q.y >= size.y) return p;
	vec2 c = vec2(q.x < a ? a : b, q.y < a ? a : b);
	vec2 r = q - c;
	int fp = faceOf(vec2(p) + 0.5, size);
	vec2 q1 = c + vec2(-r.y, r.x);
	vec2 q2 = c + vec2(r.y, -r.x);
	int f1 = faceOf(q1, size), f2 = faceOf(q2, size);
	if (f1 > 0 && f1 != fp) return ivec2(floor(q1));
	if (f2 > 0 && f2 != fp) return ivec2(floor(q2));
	return p;
}

void main()
{
	ivec2 tsize = textureSize(sTD2DInputs[1], 0);
	ivec2 p = clamp(ivec2(vUV.st * vec2(tsize)), ivec2(0), tsize - 1);
	vec4 st = texelFetch(sTD2DInputs[0], p, 0);
	vec4 m = texelFetch(sTD2DInputs[1], p, 0);
	float T = uT.x;
	if (m.g < uT.w) { fragColor = vec4(0.0); return; }

	int id = int(floor(m.b + 1e-4));
	if (id < 1 || id > 4) { fragColor = vec4(0.0); return; }

	// croissance : le pixel est atteint quand delai + distance / vitesse <= temps
	bool reached = (m.r <= (T - comp4(uDl, id)) * comp4(uSp, id));
	int owner = int(st.r + 0.5);
	float tflip = st.g;
	float prev = st.b;
	if (!reached) { fragColor = vec4(0.0); return; }
	if (owner == 0) { owner = id; tflip = T; prev = float(id); }

	// colonisation : un voisin plus fort peut prendre le pixel
	float wo = comp4(uW, owner);
	float best = 0.0;
	int bestId = 0;
	for (int dy = -1; dy <= 1; dy++) {
		for (int dx = -1; dx <= 1; dx++) {
			if (dx == 0 && dy == 0) continue;
			ivec2 q = clamp(neighbor(p, ivec2(dx, dy), tsize), ivec2(0), tsize - 1);
			vec4 n = texelFetch(sTD2DInputs[0], q, 0);
			int no = int(n.r + 0.5);
			if (no < 1 || no == owner || n.a < 0.5) continue;
			float dw = comp4(uW, no) - wo;
			if (dw > best) { best = dw; bestId = no; }
		}
	}
	if (bestId > 0 && best > uC.y) {
		float prob = clamp(uT.z * best * uT.y, 0.0, 1.0);
		if (hash(vec2(p) + fract(T * 13.1)) < prob) {
			prev = float(owner);
			owner = bestId;
			tflip = T;
		}
	}
	fragColor = vec4(float(owner), tflip, prev, 1.0);
}
