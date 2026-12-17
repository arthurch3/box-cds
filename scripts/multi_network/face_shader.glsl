// multi_network / face_shader : rendu d'une face de la boite (ou de l'apercu deplie)
// Tous les reseaux sont des nuages de points ; seules les regles de placement different.
// Entrees : 0 = etat humain (espace deplie, A = halo des personnes), 1 = donnees (ligne 0 = collines, ligne 1 = riviere, ligne 2 = pieds d'arbres),
//           2 = arbres du mur (pour l'apercu : atlas des 4 murs, nord/est en bas, sud/ouest en haut)
// Espace commun : sol 0-1, murs de hauteur H autour (nord y>1, est x>1, sud y<0, ouest x<0).
uniform vec4 uFace;    // x = face (0 sol, 1 nord, 2 est, 3 sud, 4 ouest, 5 apercu deplie), y = nb collines, z = nb points riviere, w = nb points riviere geometrique
uniform vec4 uT;       // x = temps, y = hauteur des murs H, z = montee sur les murs (unites), w = luminosite globale
uniform vec4 uBg;      // fond rgb, w = respiration
uniform vec4 uCTerre;  // couleur terre, w = luminosite (0 = eteint)
uniform vec4 uCEau;
uniform vec4 uCArbre;
uniform vec4 uCAir;
uniform vec4 uCHum;    // couleur humaine (rouge), w = luminosite du reseau humain
uniform vec4 uTerre;   // x = densite des courbes, y = epaisseur (px), z = vitesse d'apparition (unites/s), w = scintillement
uniform vec4 uTerre2;  // xy = depart, z = delai (s), w = impulsions
uniform vec4 uEau;     // x = largeur, y = filets par largeur, z = vitesse du courant, w = turbulence (melange des filets)
uniform vec4 uEau2;    // x = tourbillons, y = delai, z = vitesse d'apparition (unites/s), w = scintillement
uniform vec4 uArbre;   // x = vitesse de croissance (unites/s), y = delai, z = scintillement, w = seve (impulsions)
uniform vec4 uAir;     // x = quantite, y = hauteur des panaches (fraction du mur), z = vitesse de montee, w = delai
uniform vec4 uSym;     // x = symbiose, y = la terre suit la riviere, z = air <-> arbres, w = scintillement air
uniform vec4 uSym2;    // x = jonction arbre -> courbes de niveau, y = ilots, z = taille des ilots (frequence), w = libre
uniform vec4 uHum;     // x = fin de l'etape couleur, y = debut de l'etape forme, z = force de la forme, w = taille des parcelles (unites)
uniform vec4 uHum2;    // w = eclat du front (xyz plus utilises)
uniform vec4 uPulse;   // x = intensite, y = vitesse, z = longueur d'onde, w = finesse

out vec4 fragColor;

#define PI 3.14159265
// hachages sans sin() : stables sur tous les GPU, meme avec de grandes coordonnees
float hash1(float p) { p = fract(p * 0.1031); p *= p + 33.33; p *= p + p; return fract(p); }
float hash2(vec2 p) { vec3 p3 = fract(vec3(p.xyx) * 0.1031); p3 += dot(p3, p3.yzx + 33.33); return fract((p3.x + p3.y) * p3.z); }
float noise3(vec3 p) {
	vec3 i = floor(p), f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	float n = dot(i, vec3(1.0, 57.0, 113.0));
	return mix(mix(mix(hash1(n), hash1(n + 1.0), f.x), mix(hash1(n + 57.0), hash1(n + 58.0), f.x), f.y),
	           mix(mix(hash1(n + 113.0), hash1(n + 114.0), f.x), mix(hash1(n + 170.0), hash1(n + 171.0), f.x), f.y), f.z);
}
float fbm(vec3 p) { float a = 0.5, s = 0.0; for (int i = 0; i < 4; i++) { s += a * noise3(p); p *= 2.03; a *= 0.5; } return s; }
float aaLine(float x, float widthPx) {   // ligne antialiasee sur les entiers de x
	float fw = max(fwidth(x), 1e-5);
	float d = abs(fract(x + 0.5) - 0.5) / fw;
	return 1.0 - smoothstep(widthPx * 0.5, widthPx * 0.5 + 1.0, d);
}

// face + uv -> point de l'espace commun ; hgt = hauteur sur le mur ; L = abscisse continue autour de la piece
vec2 faceToWorld(int f, vec2 uv, float H, out float hgt, out float L) {
	hgt = (f == 0) ? 0.0 : uv.y * H;
	if (f == 1) { L = uv.x;       return vec2(uv.x, 1.0 + hgt); }
	if (f == 2) { L = 1.0 + uv.x; return vec2(1.0 + hgt, 1.0 - uv.x); }
	if (f == 3) { L = 2.0 + uv.x; return vec2(1.0 - uv.x, -hgt); }
	if (f == 4) { L = 3.0 + uv.x; return vec2(-hgt, uv.x); }
	L = 0.0; return uv;
}
// apercu deplie : point de l'espace commun -> face et uv locaux
int worldToFace(vec2 w, float H, out vec2 uv) {
	if (w.x >= 0.0 && w.x <= 1.0 && w.y >= 0.0 && w.y <= 1.0) { uv = w; return 0; }
	if (w.x >= 0.0 && w.x <= 1.0 && w.y > 1.0 && w.y <= 1.0 + H) { uv = vec2(w.x, (w.y - 1.0) / H); return 1; }
	if (w.y >= 0.0 && w.y <= 1.0 && w.x > 1.0 && w.x <= 1.0 + H) { uv = vec2(1.0 - w.y, (w.x - 1.0) / H); return 2; }
	if (w.x >= 0.0 && w.x <= 1.0 && w.y < 0.0 && w.y >= -H) { uv = vec2(1.0 - w.x, -w.y / H); return 3; }
	if (w.y >= 0.0 && w.y <= 1.0 && w.x < 0.0 && w.x >= -H) { uv = vec2(w.y, -w.x / H); return 4; }
	uv = vec2(0.0); return -1;
}
bool gPreview = false;
vec2 treeUV(int f, vec2 uv) {   // en apercu, la texture des arbres est un atlas 2 x 2
	if (!gPreview) return uv;
	vec2 o = (f == 1) ? vec2(0.0, 0.0) : (f == 2) ? vec2(0.5, 0.0) : (f == 3) ? vec2(0.0, 0.5) : vec2(0.5, 0.5);
	return o + clamp(uv, 0.001, 0.999) * 0.5;
}
vec4 treeTex(int f, vec2 uv) {
	ivec2 s = textureSize(sTD2DInputs[2], 0);
	return texelFetch(sTD2DInputs[2], clamp(ivec2(treeUV(f, uv) * vec2(s)), ivec2(0), s - 1), 0);
}
float crown(int f, vec2 uv) {   // presence d'arbres autour (flou), pour les echanges air <-> arbres
	return textureLod(sTD2DInputs[2], treeUV(f, uv), gPreview ? 4.0 : 5.0).r;
}

// nuage de points : une cellule = au plus un point, visible avec la probabilite dens
float pointCell(vec2 p, float dens, float seed, out float rnd) {
	vec2 c = mod(floor(p), 4096.0);   // modulo : le hachage reste precis quand le temps avance
	vec2 o = vec2(hash2(c + seed), hash2(c + seed + 17.3)) * 0.6 + 0.2;
	rnd = hash2(c + seed + 5.1);
	float vis = hash2(c + seed + 3.7) < dens ? 1.0 : 0.0;
	return smoothstep(0.42, 0.12, length(fract(p) - o)) * vis;
}
#define PTS 430.0   // points par unite (cote du sol)

// parcelles agricoles (l'humain remplace les courbes de niveau) : rectangles emboites ou sillons
float parcels(vec2 w, float s) {
	float cx = floor(w.x / s);
	float hx = hash1(cx * 3.7 + 1.0);
	float sy = s * (0.55 + 0.9 * hx);
	float yy = w.y + hx * s;
	float cy = floor(yy / sy);
	vec2 lo = vec2(w.x - cx * s, yy - cy * sy);
	vec2 sz = vec2(s, sy);
	float d = min(min(lo.x, sz.x - lo.x), min(lo.y, sz.y - lo.y));
	float hc = hash2(vec2(cx, cy) + 4.1);
	float sp = s * 0.15;
	float fw = max(fwidth(w.x), 1e-5);
	float edge = 1.0 - smoothstep(0.8, 2.0, d / fw);
	float l;
	if (hc < 0.45) l = aaLine(d / sp, 1.0);                                      // rectangles emboites
	else if (hc < 0.72) l = aaLine(lo.x / (sp * 0.6), 1.0) * step(sp * 0.4, d);  // sillons verticaux
	else if (hc < 0.95) l = aaLine(lo.y / (sp * 0.6), 1.0) * step(sp * 0.4, d);  // sillons horizontaux
	else l = 0.0;                                                                // jachere
	return max(l * 0.6, edge);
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

void main()
{
	int face = int(uFace.x + 0.5);
	float H = uT.y, T = uT.x;
	vec2 uv = vUV.st;
	float hgt, L;
	vec2 w;
	if (face == 5) {   // apercu deplie
		gPreview = true;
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
	float organic = 1.0 - formF;

	vec3 col = uBg.rgb;
	float breath = 1.0 + uBg.w * sin(T * 1.3);

	// =============================================================== SOL : terre + eau
	if (!isWall) {
		float wR = max(uEau.x, 1e-3);
		float dO, sO, dG, sG, dR, sR;
		riverDist(w, int(uFace.z), false, dO, sO);
		if (formF > 0.001) { riverDist(w, int(uFace.w), true, dG, sG); dR = mix(dO, dG, formF); sR = mix(sO, sG, formF); }
		else { dR = dO; sR = sO; }
		float q = dR / wR, aq = abs(q);

		// partage terre / eau : la berge est decoupee par du bruit -> ilots dans le courant, bras d'eau dans la terre
		float isl = fbm(vec3(w * max(uSym2.z, 0.5), 3.1)) - 0.5;
		isl = mix(isl, (floor(isl * 6.0 + 0.5)) / 6.0, formF);
		float F = (aq - 1.0) + uSym2.y * isl * 3.2;       // > 0 : terre, < 0 : eau
		float land = smoothstep(0.0, 0.3, F);
		float waterM = 1.0 - smoothstep(-0.35, 0.15, F);

		// pieds des arbres du premier plan : jonction en anneaux concentriques
		float rr = 0.07;
		float tbH = 0.0, tbD = 1e9;
		for (int i = 0; i < 64; i++) {
			vec4 b = texelFetch(sTD2DInputs[1], ivec2(i, 2), 0);
			if (b.w < 0.5) break;
			vec2 dv = w - b.xy;
			float d = mix(length(dv), max(abs(dv.x), abs(dv.y)), formF);
			tbH += exp(-(d * d) / (rr * rr));
			tbD = min(tbD, d);
		}
		float tbNear = exp(-pow(tbD / rr, 2.0)) * uSym2.x;

		// ---- TERRE : courbes de niveau dessinees en nuages de points, autour des ilots
		if (uCTerre.w > 0.0 && land > 0.0) {
			float h = 0.0;
			int nb = int(uFace.y);
			for (int i = 0; i < 64; i++) {
				if (i >= nb) break;
				vec4 b = texelFetch(sTD2DInputs[1], ivec2(i, 0), 0);
				vec2 dv = w - b.xy;
				float dist = mix(length(dv), max(abs(dv.x), abs(dv.y)), formF);
				h += b.w * exp(-(dist * dist) / (b.z * b.z));
			}
			h += uSym2.x * 0.9 * tbH;
			float x = h * uTerre.x + 0.5;
			// pres de l'eau, les courbes epousent les berges et entourent les ilots
			x = mix(x, F * 1.4 + 0.5, uSym.y * exp(-pow(F / 2.2, 2.0)) * (1.0 - tbNear));
			float line = aaLine(x, uTerre.y * 2.2);
			float pf = smoothstep(0.45, 1.0, formF);
			if (pf > 0.001) line = mix(line, parcels(w, max(uHum.w, 0.01)), pf);
			float k = floor(x + 0.5);
			float major = mod(k, 5.0) == 0.0 ? 1.0 : 0.75;
			float R = (T - uTerre2.z) * uTerre.z;
			float rev = smoothstep(R, R - 0.08, distance(w, uTerre2.xy));
			float dens = (line * major * 0.9 + 0.025) * land * rev;
			float rnd;
			float pt = pointCell(w * PTS, dens, 1.0, rnd);
			float fl = 1.0 - uTerre.w * (0.5 + 0.5 * sin(T * (1.0 + 4.0 * rnd) + rnd * 60.0));
			float pul = 1.0 + uTerre2.w * pow(0.5 + 0.5 * cos((k * 0.35 - T * uPulse.y * 0.01) * 2.0 * PI), max(uPulse.w, 0.5));
			vec3 c = uCTerre.rgb;
			c = mix(c, uCEau.rgb, uSym.x * 0.6 * exp(-pow(F / 0.5, 2.0)));   // symbiose : berges bleutees
			c = mix(c, uCArbre.rgb, tbNear * 0.7);                           // jonction : anneaux couleur arbre
			col += c * uCTerre.w * pt * (0.6 + 0.9 * rnd) * fl * pul;
		}

		// ---- EAU : filets de particules qui s'entremelent comme un fluide, avec profondeur
		if (uCEau.w > 0.0 && waterM > 0.0) {
			float sRev = (T - uEau2.y) * uEau2.z;
			float flowIn = smoothstep(sRev, sRev - 0.1, sR);
			if (flowIn > 0.0) {
				vec2 P = vec2(sR / wR, q);   // espace du courant : x le long de la riviere, y en travers
				// tourbillons : on enroule l'espace autour de centres repartis le long du courant
				float cellE = 5.0;
				float k0 = floor(P.x / cellE);
				for (int j = -1; j <= 1; j++) {
					float kk = k0 + float(j);
					float he = hash1(kk * 13.1 + 2.0);
					if (he < 0.3) continue;
					vec2 cE = vec2((kk + 0.5 + 0.6 * (hash1(kk * 7.7) - 0.5)) * cellE, (hash1(kk * 3.3) - 0.5) * 1.8);
					vec2 e = P - cE;
					float rad = 0.9 + 0.9 * he;
					float a = uEau2.x * organic * 4.0 * exp(-dot(e, e) / (rad * rad)) * (he > 0.65 ? 1.0 : -1.0);
					a += uEau2.x * organic * 0.5 * exp(-dot(e, e) / (rad * rad)) * sin(T * 0.07 + he * 20.0);   // le tourbillon respire
					float cs = cos(a), sn = sin(a);
					P = cE + mat2(cs, sn, -sn, cs) * e;
				}
				// melange : les filets se croisent et s'imbriquent
				vec3 wq = vec3(P * 0.6, T * 0.04);
				P += uEau.w * organic * 1.4 * vec2(fbm(wq) - 0.5, fbm(wq + 9.7) - 0.5);
				// zones d'ombre et de lumiere (profondeur)
				float shade = 0.3 + 1.0 * smoothstep(0.3, 0.72, fbm(vec3(P * 0.35 + 4.0, T * 0.03)));
				vec3 cw = vec3(0.0);
				for (int layer = 0; layer < 2; layer++) {
					float fl0 = float(layer);
					float lanes = uEau.y * (1.0 + 0.9 * fl0);              // couche lointaine : plus fine et plus dense
					float cl = 1.1 - 0.4 * fl0;                             // longueur d'une cellule le long du courant
					float yy = P.y * lanes + fl0 * 0.5;
					float lane = floor(yy);
					float hl = hash1(lane * 7.7 + fl0 * 31.0);
					float X = P.x / cl - T * uEau.z * (0.35 + 0.3 * hl) * (1.0 - 0.4 * fl0) + hl * 10.0;
					float cell = mod(floor(X), 4096.0);
					float fx = fract(X);
					float hc = hash2(vec2(cell, lane) + fl0 * 7.3);
					float dens = waterM * flowIn * (0.4 + 0.6 * noise3(vec3(P * 0.8, fl0)));
					float vis = hc < dens ? 1.0 : 0.0;
					float oy = 0.3 + 0.4 * hash2(vec2(cell, lane) + 2.9);
					float fwY = max(fwidth(yy), 1e-5);
					float thick = (layer == 0 ? 1.7 : 1.0);
					float across = 1.0 - smoothstep(thick * 0.5, thick * 0.5 + 1.0, abs(fract(yy) - oy) / fwY);
					float len = 0.45 + 0.4 * hash2(vec2(lane, cell) + 5.5);
					float st = 0.05 + (0.9 - len) * hash2(vec2(cell, lane) + 8.1);
					float tip = st + len;
					float fwX = max(fwidth(X), 1e-5);
					float along = smoothstep(st, tip, fx) * (1.0 - smoothstep(tip - fwX, tip, fx));   // queue qui s'efface, tete brillante
					float rnd = hash2(vec2(cell, lane) + 1.7);
					float tw = 1.0 - uEau2.w * (0.5 + 0.5 * sin(T * (2.0 + 5.0 * rnd) + rnd * 50.0));
					vec3 c = mix(uCEau.rgb, vec3(1.0), 0.15 + 0.6 * rnd * along);
					c *= layer == 0 ? 1.0 : 0.42;   // couche du fond plus sombre
					cw += c * across * along * tw * (0.5 + 0.7 * rnd) * vis;
				}
				// particules isolees entre les filets
				float rnd2;
				float dust = pointCell(w * PTS + vec2(T * 3.0, 0.0), waterM * 0.05, 11.0, rnd2);
				cw += uCEau.rgb * dust * 0.5;
				col += cw * shade * uCEau.w;
			}
		}
	}

	// =============================================================== MURS : arbres + air (spores)
	if (isWall) {
		float plume = 0.0;
		// ARBRES : nuages de points, a differentes distances
		if (uCArbre.w > 0.0) {
			vec4 tr = treeTex(face, uv);
			float dens = mix(tr.r, tr.g, formF);
			if (dens > 0.0) {
				float grow = (T - uArbre.y) * uArbre.x;
				float rev = smoothstep(grow, grow - 0.02, tr.b);
				float rnd = tr.a;
				float tw = 1.0 - uArbre.z * (0.5 + 0.5 * sin(T * (1.5 + 5.0 * rnd) + rnd * 60.0));
				vec3 c = uCArbre.rgb;
				vec3 soil = mix(uCTerre.rgb, uCEau.rgb, 0.4);
				float sap = pow(0.5 + 0.5 * cos((tr.b * 12.0 - T * uPulse.y * 0.006) * 2.0 * PI), max(uPulse.w, 0.5));   // la seve monte
				c = mix(c, soil, uSym.x * 0.6 * exp(-tr.b / 0.03));
				c += soil * sap * uArbre.w * uSym.x;
				float baseFade = smoothstep(0.0, 0.035, tr.b);   // le pied du tronc sort de la brume
				col += c * dens * rev * tw * uCArbre.w * mix(1.0, baseFade, uSym2.x);
			}
		}
		// AIR : spores / pollen qui sortent des feuillages et montent vers le ciel
		if (uCAir.w > 0.0) {
			float on = smoothstep(uAir.w, uAir.w + 6.0, T);
			float reach = max(uAir.y, 0.05) * 0.5;
			float sway = sin(hgt * 18.0 + T * 0.4 + L * 9.0) * 0.012 * organic;
			// les spores naissent dans les feuillages (couronnes) et montent : on regarde le feuillage situe en dessous
			float cr0 = crown(face, uv);
			plume = smoothstep(0.14, 0.45, cr0) * 0.7;
			for (int k = 1; k <= 5; k++) {
				float dy = float(k) / 5.0 * reach;
				plume = max(plume, smoothstep(0.14, 0.45, crown(face, vec2(uv.x - sway * float(k), max(uv.y - dy, 0.0)))) * (1.0 - float(k) * 0.17));
			}
			float upper = smoothstep(0.3, 1.0, uv.y) * 0.03;   // un peu de pollen deja haut dans le ciel
			float dens = (plume * 0.22 + upper * (0.5 + noise3(vec3(L * 6.0, hgt * 6.0, T * 0.05)))) * uAir.x * on;
			vec2 g = vec2(L * 320.0 + sway * 320.0, (hgt - T * uAir.z * 1.5) * 320.0);
			float rnd;
			float pt = pointCell(g, dens, 9.0, rnd);
			if (formF > 0.0) pt *= mix(1.0, step(0.5, fract(g.x / 3.0)) * step(0.5, fract(g.y / 3.0)) + 0.3, formF);   // les spores s'alignent sur une trame
			float tw = 1.0 - uSym.w * (0.5 + 0.5 * sin(T * (1.0 + 4.0 * rnd) + rnd * 30.0));
			vec3 ac = mix(uCArbre.rgb, uCAir.rgb, clamp(1.0 - smoothstep(0.14, 0.45, cr0) * uSym.z * 1.5, 0.0, 1.0));   // vertes en sortant des feuilles, blanches en montant
			col += ac * pt * tw * (0.4 + 0.8 * rnd) * uCAir.w + uCAir.rgb * plume * 0.012 * uCAir.w * on;
		}
	}

	// ---- pulsation globale et respiration
	col *= uT.w * breath;

	// ---- colonisation humaine : d'abord la couleur vire au rouge
	float lum = dot(col - uBg.rgb, vec3(0.3, 0.59, 0.11));
	col = mix(col, uBg.rgb + uCHum.rgb * lum * 1.3, colorF);

	// ---- front humain : eclat bref sur les reseaux existants au moment ou ils sont atteints
	if (hs.r > 0.5) {
		float since = T - hs.b;
		col += uCHum.rgb * max(lum, 0.0) * 2.0 * exp(-since / 0.6) * uHum2.w;
	}
	// presence des personnes au sol (halo + ondes)
	if (!isWall && hs.a > 0.002) {
		col += uCHum.rgb * uCHum.w * (hs.a * 1.2 + aaLine(hs.a * 6.0 - T * 0.6, 1.0) * hs.a * 0.5);
	}
	fragColor = TDOutputSwizzle(vec4(col, 1.0));
}
