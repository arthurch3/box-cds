// multi_network / face_shader : rendu d'une face de la boite (ou de l'apercu deplie)
// Direction artistique "nature immersive" : une seule palette pour les murs et le sol (vert foret profond,
// mousse, vert-jaune naturel, brume turquoise). Aucune particule : uniquement des matieres continues.
//   murs : vegetation abstraite en coups de pinceau, balayee par le vent (masses d'ombre et de lumiere, brume)
//   sol  : ilots topographiques fermes separes par des veines organiques, et un ruisseau en couches qui se chevauchent
// Entrees : 0 = etat humain (espace deplie, A = halo des personnes), 1 = donnees (ligne 1 = riviere)
// Espace commun : sol 0-1, murs de hauteur H autour (nord y>1, est x>1, sud y<0, ouest x<0).
uniform vec4 uFace;    // x = face (0 sol, 1 nord, 2 est, 3 sud, 4 ouest, 5 apercu deplie), z = nb points riviere, w = nb points riviere geometrique
uniform vec4 uT;       // x = temps, y = hauteur des murs H, w = luminosite globale
uniform vec4 uBg;      // vert foret profond (fond), w = respiration
uniform vec4 uP1;      // vert foret
uniform vec4 uP2;      // vert mousse
uniform vec4 uP3;      // vert-jaune lumineux (naturel)
uniform vec4 uP4;      // brume turquoise, w = quantite de brume
uniform vec4 uWall;    // x = echelle de la vegetation, y = force du vent, z = vitesse du vent, w = luminosite des murs
uniform vec4 uWall2;   // x = finesse des brins, y = perspective atmospherique, z = grain, w = rafales
uniform vec4 uSol;     // x = taille des ilots (par unite), y = densite des courbes, z = epaisseur des courbes (px), w = largeur des veines
uniform vec4 uSol2;    // x = luminosite des courbes, y = respiration des courbes, z = luminosite du sol, w = forme organique (deformation)
uniform vec4 uEau;     // x = largeur, y = lignes par largeur, z = vitesse du courant, w = turbulence
uniform vec4 uEau2;    // x = profondeur (contraste des couches), y = berge sombre (largeur), z = luminosite, w = scintillement
uniform vec4 uCHum;    // couleur humaine (rouge), w = luminosite du reseau humain
uniform vec4 uHum;     // x = fin de l'etape couleur, y = debut de l'etape forme, z = force de la forme, w = taille des parcelles (unites)
uniform vec4 uHum2;    // w = eclat du front
uniform vec4 uPulse;   // x = intensite, y = vitesse, z = longueur d'onde, w = finesse

out vec4 fragColor;

#define PI 3.14159265
#define TAU 6.2831853
// hachages sans sin() : stables sur tous les GPU, meme avec de grandes coordonnees
float hash1(float p) { p = fract(p * 0.1031); p *= p + 33.33; p *= p + p; return fract(p); }
float hash2(vec2 p) { vec3 p3 = fract(vec3(p.xyx) * 0.1031); p3 += dot(p3, p3.yzx + 33.33); return fract((p3.x + p3.y) * p3.z); }
vec2 hash22(vec2 p) { vec3 p3 = fract(vec3(p.xyx) * vec3(0.1031, 0.1030, 0.0973)); p3 += dot(p3, p3.yzx + 33.33); return fract((p3.xx + p3.yz) * p3.zy); }
float noise3(vec3 p) {
	vec3 i = floor(p), f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	float n = dot(i, vec3(1.0, 57.0, 113.0));
	return mix(mix(mix(hash1(n), hash1(n + 1.0), f.x), mix(hash1(n + 57.0), hash1(n + 58.0), f.x), f.y),
	           mix(mix(hash1(n + 113.0), hash1(n + 114.0), f.x), mix(hash1(n + 170.0), hash1(n + 171.0), f.x), f.y), f.z);
}
float fbm(vec3 p) { float a = 0.5, s = 0.0; for (int i = 0; i < 4; i++) { s += a * noise3(p); p *= 2.03; a *= 0.5; } return s; }
float fbm2(vec3 p) { return 0.65 * noise3(p) + 0.35 * noise3(p * 2.07 + 11.0); }
float aaLine(float x, float widthPx) {   // ligne antialiasee sur les entiers de x
	float fw = max(fwidth(x), 1e-5);
	float d = abs(fract(x + 0.5) - 0.5) / fw;
	return 1.0 - smoothstep(widthPx * 0.5, widthPx * 0.5 + 1.0, d);
}

// face + uv -> point de l'espace commun ; hgt = hauteur sur le mur ; L = abscisse continue autour de la piece (0-4)
vec2 faceToWorld(int f, vec2 uv, float H, out float hgt, out float L) {
	hgt = (f == 0) ? 0.0 : uv.y * H;
	if (f == 1) { L = uv.x;       return vec2(uv.x, 1.0 + hgt); }
	if (f == 2) { L = 1.0 + uv.x; return vec2(1.0 + hgt, 1.0 - uv.x); }
	if (f == 3) { L = 2.0 + uv.x; return vec2(1.0 - uv.x, -hgt); }
	if (f == 4) { L = 3.0 + uv.x; return vec2(-hgt, uv.x); }
	L = 0.0; return uv;
}
int worldToFace(vec2 w, float H, out vec2 uv) {
	if (w.x >= 0.0 && w.x <= 1.0 && w.y >= 0.0 && w.y <= 1.0) { uv = w; return 0; }
	if (w.x >= 0.0 && w.x <= 1.0 && w.y > 1.0 && w.y <= 1.0 + H) { uv = vec2(w.x, (w.y - 1.0) / H); return 1; }
	if (w.y >= 0.0 && w.y <= 1.0 && w.x > 1.0 && w.x <= 1.0 + H) { uv = vec2(1.0 - w.y, (w.x - 1.0) / H); return 2; }
	if (w.x >= 0.0 && w.x <= 1.0 && w.y < 0.0 && w.y >= -H) { uv = vec2(1.0 - w.x, -w.y / H); return 3; }
	if (w.y >= 0.0 && w.y <= 1.0 && w.x < 0.0 && w.x >= -H) { uv = vec2(w.y, -w.x / H); return 4; }
	uv = vec2(0.0); return -1;
}

// degrade naturel commun aux murs et au sol : foret profond -> foret -> mousse -> vert-jaune
vec3 ramp(float t) {
	t = clamp(t, 0.0, 1.0);
	vec3 c = mix(uBg.rgb, uP1.rgb, smoothstep(0.0, 0.35, t));
	c = mix(c, uP2.rgb, smoothstep(0.3, 0.7, t));
	return mix(c, uP3.rgb, smoothstep(0.65, 1.0, t));
}
// fond commun : sous-bois sombre qui respire lentement, avec des nappes de brume
vec3 ambient(vec3 p, float T) {
	float n = fbm(p * 1.3 + vec3(0.0, 0.0, T * 0.012));
	vec3 c = ramp(0.08 + 0.32 * n);
	float mist = smoothstep(0.5, 0.85, fbm(p * 0.6 + vec3(7.0, 7.0, T * 0.01))) * uP4.w;
	return mix(c, uP4.rgb * 0.55, mist * 0.6);
}
// abscisse autour de la piece -> cercle : le bruit des murs se referme sans couture aux coins
vec3 ring3(float L, float hgt, float k) {
	float a = L / 4.0 * TAU, R = 4.0 / TAU * k;
	return vec3(cos(a) * R, sin(a) * R, hgt * k);
}

// Voronoi (F1, F2), periodique en x si per > 0 ; metrique : 0 = ronde, 1 = carree (colonisation humaine)
void voro(vec2 p, float per, float metric, float jit, float t, out float f1, out float f2, out vec2 id, out vec2 dv) {
	vec2 c0 = floor(p);
	f1 = 9.0; f2 = 9.0; id = vec2(0.0); dv = vec2(0.0);
	for (int j = -1; j <= 1; j++)
	for (int i = -1; i <= 1; i++) {
		vec2 c = c0 + vec2(i, j);
		vec2 cid = per > 0.0 ? vec2(mod(c.x, per), c.y) : c;
		vec2 h = hash22(cid + 3.7);
		vec2 o = mix(vec2(0.5), 0.15 + 0.7 * h + 0.06 * vec2(sin(t * 0.21 + h.x * TAU), cos(t * 0.17 + h.y * TAU)), jit);
		vec2 d = p - (c + o);
		float r = mix(length(d), max(abs(d.x), abs(d.y)), metric);
		if (r < f1) { f2 = f1; f1 = r; id = cid; dv = d; }
		else if (r < f2) { f2 = r; }
	}
}

// distance signee a la riviere et abscisse le long de la riviere
void riverDist(vec2 w, int n, bool geo, out float d, out float s) {
	d = 1e9; s = 0.0;
	float acc = 0.0, best = 1e9;
	vec2 a = geo ? texelFetch(sTD2DInputs[1], ivec2(0, 1), 0).zw : texelFetch(sTD2DInputs[1], ivec2(0, 1), 0).xy;
	for (int i = 1; i < 64; i++) {
		if (i >= n) break;
		vec4 t = texelFetch(sTD2DInputs[1], ivec2(i, 1), 0);
		vec2 b = geo ? t.zw : t.xy;
		vec2 ab = b - a;
		float l = length(ab);
		if (l > 1e-6) {
			float h = clamp(dot(w - a, ab) / (l * l), 0.0, 1.0);
			vec2 c = a + ab * h;
			float dd = distance(w, c);
			if (dd < best) {
				best = dd;
				float sg = sign(ab.x * (w.y - a.y) - ab.y * (w.x - a.x));
				d = dd * (sg == 0.0 ? 1.0 : sg);
				s = acc + h * l;
			}
			acc += l;
		}
		a = b;
	}
}

// ------------------------------------------------------------------ MURS
// coups de pinceau alignes sur un champ de vent : chaque cellule porte des brins orientes,
// melanges en douceur avec ses voisines (texture "feuillage / herbes hautes", sans dessiner de feuille)
float strokes(float L, float hgt, float s, float seed, float T, float windT, float gust, float formF) {
	float per = max(1.0, floor(4.0 * s + 0.5));          // periodique autour de la piece
	vec2 g = vec2(L * per / 4.0, hgt * per / 4.0);
	vec2 c0 = floor(g);
	float acc = 0.0, ks = 0.0;
	for (int j = -1; j <= 1; j++)
	for (int i = -1; i <= 1; i++) {
		vec2 c = c0 + vec2(i, j);
		vec2 cid = vec2(mod(c.x, per), c.y);
		vec2 hh = hash22(cid + seed);
		vec2 cc = c + 0.5 + (hh - 0.5) * 0.6;
		vec2 dd = g - cc;
		float k = max(0.0, 1.0 - length(dd) / 1.25); k *= k;
		if (k <= 0.0) continue;
		float Lc = cc.x * 4.0 / per, hc = cc.y * 4.0 / per;
		// orientation : les brins montent, ondulent selon un champ lent, et se couchent sous le vent
		float th = PI * 0.5 + 2.2 * (noise3(ring3(Lc, hc, 2.2) + vec3(seed)) - 0.5);
		th += uWall.y * (0.3 * sin(windT * 0.9 + Lc * PI + hc * 6.0 + hh.x * 2.0) + 0.7 * gust * sin(windT * 1.6 + Lc * TAU));
		th = mix(th, floor(th / (PI / 4.0) + 0.5) * (PI / 4.0), formF);   // l'humain redresse et aligne
		float cs = cos(th), sn = sin(th);
		vec2 lq = vec2(cs * dd.x + sn * dd.y, -sn * dd.x + cs * dd.y);   // x le long du brin, y en travers
		float n = noise3(vec3(lq.y * uWall2.x * mix(1.0, 1.6, formF), lq.x * mix(0.8, 0.15, formF) + hh.y * 5.0, hh.x * 9.0 + T * 0.03));
		acc += n * k; ks += k;
	}
	float v = acc / max(ks, 1e-4);
	return smoothstep(0.32, 0.72, v);
}

vec3 walls(float L, float hgt, float H, float T, float formF) {
	float v = hgt / H;                                   // 0 bas, 1 haut
	float windT = T * uWall.z;
	vec3 P = ring3(L, hgt, 1.0);
	float gust = smoothstep(0.35, 0.85, noise3(ring3(L, hgt, 0.9) + vec3(-windT * 0.25, 0.0, 1.3))) * uWall2.w;   // rafales
	// masses de vegetation : grandes zones d'ombre et de lumiere qui respirent avec le vent
	vec3 drift = vec3(0.0, 0.0, T * 0.015) + vec3(sin(windT * 0.2), 0.0, 0.0) * 0.08 * uWall.y;
	float m = fbm(P * uWall.x + drift);
	float m2 = fbm(P * uWall.x * 2.3 + drift * 1.6 + 5.0);
	float masses = smoothstep(0.28, 0.78, m * 0.7 + m2 * 0.3);
	// deux echelles de brins : fins au loin (dans l'ombre), larges au premier plan (dans la lumiere)
	float sA = strokes(L, hgt, 34.0 * uWall.x / 1.6, 3.7, T, windT, gust, formF);
	float sB = strokes(L, hgt, 15.0 * uWall.x / 1.6, 11.3, T, windT, gust, formF);
	float st = mix(sA, sB, smoothstep(0.35, 0.8, masses));
	// couleur : jamais de noir, du vert foret profond au vert-jaune
	vec3 base = ramp(0.12 + 0.45 * masses);
	vec3 hi = ramp(0.35 + 0.65 * masses);
	vec3 col = mix(base * 0.75, hi, st * (0.35 + 0.65 * masses));
	// lumiere de canopee vers le haut, sous-bois plus sombre en bas
	col *= 0.72 + 0.45 * smoothstep(0.0, 1.0, v);
	// trouee de brume turquoise (perspective atmospherique)
	float mist = smoothstep(0.42, 0.75, fbm(P * 0.7 + vec3(3.0, 1.0, T * 0.006))) * uP4.w * (0.4 + 0.6 * smoothstep(0.1, 0.9, v));
	col = mix(col, mix(uP4.rgb * 0.55, uP4.rgb, st * 0.6), mist * uWall2.y);
	col *= 1.0 + (hash2(floor(vec2(L, hgt) * 900.0)) - 0.5) * uWall2.z * 0.12;   // grain tres fin (matiere)
	return col * uWall.w;
}

// ------------------------------------------------------------------ SOL
vec3 floorView(vec2 w, float T, float formF) {
	float organic = 1.0 - formF;
	vec3 col = ambient(vec3(w * 1.4, 0.0), T) * 0.85;
	float wR = max(uEau.x, 1e-3);
	float dO, sO, dG, sG, dR, sR;
	riverDist(w, int(uFace.z), false, dO, sO);
	if (formF > 0.001) { riverDist(w, int(uFace.w), true, dG, sG); dR = mix(dO, dG, formF); sR = mix(sO, sG, formF); }
	else { dR = dO; sR = sO; }
	float q = dR / wR, aq = abs(q);
	// berges organiques : le bord de l'eau ondule doucement
	float bankN = (fbm(vec3(w * 6.0, 2.0)) - 0.5) * 0.5 * organic;
	float bq = aq + bankN;
	float gap = uEau2.y;                                 // veine sombre entre l'eau et la terre (largeur, en largeurs de riviere)

	// ---- TERRE : ilots fermes, separes par des veines organiques (facon "leafy")
	vec2 p = w * uSol.x;
	vec3 wp = vec3(w * 2.2, 5.0);
	p += uSol2.w * organic * 0.9 * vec2(fbm(wp) - 0.5, fbm(wp + 4.3) - 0.5);   // bords ondules
	float f1, f2; vec2 id, dv;
	voro(p, 0.0, formF, 1.0, 0.0, f1, f2, id, dv);
	float cell = 1.0 / max(uSol.x, 0.5);
	float hI = hash2(id);
	float edge = (f2 - f1) * 0.5 * cell;                 // distance au bord de la cellule (unites)
	float circ = (0.62 + 0.15 * hI - f1) * cell;          // distance a un contour arrondi
	float kk = 0.05 * cell;
	float hm = clamp(0.5 + 0.5 * (circ - edge) / kk, 0.0, 1.0);
	edge = mix(circ, edge, hm) - kk * hm * (1.0 - hm);   // union douce : ilots arrondis, jamais anguleux
	float veinW = uSol.w * cell * (0.55 + 0.9 * noise3(vec3(w * 9.0, 1.0)));
	float dBank = (bq - 1.0 - gap) * wR;                 // distance a la berge (exterieur)
	float db = min(edge - veinW, dBank);                 // > 0 : dans un ilot
	if (db > 0.0) {
		// remplissage : bords lumineux, coeur plus sombre et sauge, comme une feuille
		float blob = fbm(vec3(w * 8.0 + hI * 9.0, T * 0.01));
		float inner = smoothstep(0.0, 0.06, db);
		vec3 fill = mix(ramp(0.4 + 0.2 * hI), mix(uP1.rgb, uP4.rgb * 0.45, 0.3), inner * smoothstep(0.3, 0.7, blob));
		fill *= 0.42 + 0.2 * (1.0 - inner);
		// courbes de niveau fermees qui se resserrent vers le coeur de l'ilot
		float x = db * uSol.y;
		float ring = aaLine(x, uSol.z) * (1.0 - 0.6 * smoothstep(0.02, 0.12, db));
		float breathe = 1.0 - uSol2.y * (0.5 + 0.5 * sin(T * 0.35 - floor(x + 0.5) * 0.6 + hI * TAU));
		vec3 lineC = mix(uP3.rgb, vec3(0.75, 0.85, 0.62), 0.3) * 0.85;
		float soft = smoothstep(0.0, 0.004, db);          // le bord de l'ilot se fond dans la veine
		col = mix(col, fill, soft * 0.9);
		col += lineC * ring * uSol2.x * breathe * soft;
	}
	// ---- EAU : ruisseau calme, lignes en couches qui se chevauchent (profondeur)
	float waterM = 1.0 - smoothstep(0.92, 1.0, bq);
	// veines : sombres, mais jamais noires
	col = mix(col, uBg.rgb * 0.6, (1.0 - smoothstep(-0.004, 0.0, db)) * 0.5 * (1.0 - waterM));
	if (waterM > 0.0) {
		float depthQ = 1.0 - aq * aq;                    // plus profond au milieu
		vec3 deep = mix(uBg.rgb, uP4.rgb, 0.18) * 0.7;
		vec3 wc = mix(mix(uP4.rgb * 0.3, uP1.rgb, 0.45), deep, depthQ * uEau2.x);
		float tf = T * uEau.z * 0.06;
		for (int l = 0; l < 3; l++) {
			float fl = float(l);                         // 0 = fond, 2 = surface
			vec2 P = vec2(sR / wR, q);
			vec3 wq = vec3(P * vec2(0.35, 0.9) + fl * 3.1, T * 0.015);
			P += uEau.w * organic * (0.9 - 0.2 * fl) * vec2(fbm(wq) - 0.5, fbm(wq + 7.7) - 0.5);
			float lanes = uEau.y * (0.6 + 0.35 * fl);
			float y = P.y * lanes + 0.6 * sin(P.x * (0.5 + 0.2 * fl) - tf * (0.6 + 0.3 * fl) + fl * 2.0) * organic;
			float dl = abs(fract(y) - 0.5) * 2.0;        // 0 au centre de la ligne
			float width = 0.18 - 0.05 * fl;
			float band = exp(-dl * dl / (width * width));
			// courant : longues ondulations de lumiere qui glissent doucement
			float flow = 0.45 + 0.55 * smoothstep(0.2, 0.9, noise3(vec3(P.x * 0.45 - tf * (1.0 + 0.4 * fl), floor(y) * 1.7, fl)));
			float tw = 1.0 - uEau2.w * (0.5 + 0.5 * sin(T * 0.6 + floor(y) * 2.3 + fl));
			vec3 lc = fl < 0.5 ? mix(uP4.rgb, uBg.rgb, 0.6) : (fl < 1.5 ? mix(uP4.rgb, uP1.rgb, 0.3) * 0.8 : mix(uP4.rgb, vec3(0.8, 0.92, 0.86), 0.35));
			lc = mix(lc, uP2.rgb, 0.25 * smoothstep(0.5, 1.0, aq));   // les bords prennent la couleur de la mousse
			float a = band * flow * tw * (0.3 + 0.3 * fl) * uEau2.z;
			wc = mix(wc, lc, clamp(a, 0.0, 1.0));
		}
		col = mix(col, wc, waterM);
	}
	return col * uSol2.z;
}

void main()
{
	int face = int(uFace.x + 0.5);
	float H = uT.y, T = uT.x;
	vec2 uv = vUV.st;
	float hgt, L;
	vec2 w;
	if (face == 5) {   // apercu deplie
		vec2 cw = uv * 2.0 - 0.5;
		vec2 fuv;
		int f = worldToFace(cw, H, fuv);
		if (f < 0) { fragColor = TDOutputSwizzle(vec4(0.0, 0.0, 0.0, 1.0)); return; }
		face = f; uv = fuv;
	}
	w = faceToWorld(face, uv, H, hgt, L);
	bool isWall = face != 0;

	// ---- reseau humain : niveau de colonisation a cet endroit
	vec4 hs = texture(sTD2DInputs[0], (w + 0.5) * 0.5);
	float level = hs.g;
	float colorF = smoothstep(0.0, max(uHum.x, 1e-3), level);
	float formF = smoothstep(uHum.y, 1.0, level) * uHum.z;

	vec3 col = isWall ? walls(L, hgt, H, T, formF) : floorView(w, T, formF);
	col *= uT.w * (1.0 + uBg.w * sin(T * 0.4));

	// ---- colonisation humaine : la nature vire progressivement au rouge
	float lum = dot(col, vec3(0.3, 0.59, 0.11));
	col = mix(col, uCHum.rgb * lum * 1.6, colorF);
	if (hs.r > 0.5) {
		float since = T - hs.b;
		col += uCHum.rgb * lum * 1.5 * exp(-since / 0.8) * uHum2.w;
	}
	if (!isWall && hs.a > 0.002) {
		col += uCHum.rgb * uCHum.w * hs.a * 0.6;
	}
	fragColor = TDOutputSwizzle(vec4(col, 1.0));
}
