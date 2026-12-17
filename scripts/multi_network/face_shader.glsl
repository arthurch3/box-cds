// multi_network / face_shader : rendu d'une face de la boite (ou de l'apercu deplie)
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
uniform vec4 uEau;     // x = largeur, y = nb de lignes, z = vitesse du courant, w = turbulence
uniform vec4 uEau2;    // x = tourbillons, y = delai, z = vitesse d'apparition (unites/s), w = scintillement
uniform vec4 uArbre;   // x = vitesse de croissance (unites/s), y = delai, z = scintillement, w = seve (impulsions)
uniform vec4 uAir;     // x = quantite, y = descente (fraction du mur), z = derive, w = delai
uniform vec4 uSym;     // x = symbiose, y = la terre suit la riviere, z = air <-> arbres, w = scintillement air
uniform vec4 uSym2;   // x = jonction arbre -> courbes de niveau, y = racines, z = longueur des racines (unites), w = libre
uniform vec4 uHum;     // x = fin de l'etape couleur, y = debut de l'etape forme, z = force de la forme, w = taille des parcelles (unites)
uniform vec4 uHum2;    // w = eclat du front (xyz plus utilises)
uniform vec4 uPulse;   // x = intensite, y = vitesse, z = longueur d'onde, w = finesse

out vec4 fragColor;

#define PI 3.14159265
float hash1(float n) { return fract(sin(n) * 43758.5453); }
float hash2(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }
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

	vec3 col = uBg.rgb;
	float breath = 1.0 + uBg.w * sin(T * 1.3);

	// ---- sol (et bas des murs) : terre + riviere
	float climb = isWall ? 1.0 - smoothstep(0.0, max(uT.z, 1e-4), hgt) : 1.0;
	vec3 floorTint = vec3(0.0);
	float dR = 1e9, sR = 0.0, wR = max(uEau.x, 1e-3);
	if (climb > 0.001) {
		float dO, sO, dG, sG;
		riverDist(w, int(uFace.z), false, dO, sO);
		if (formF > 0.001) { riverDist(w, int(uFace.w), true, dG, sG); dR = mix(dO, dG, formF); sR = mix(sO, sG, formF); }
		else { dR = dO; sR = sO; }

		float q = dR / wR, aq = abs(q);
		float land = smoothstep(1.0, 1.35, aq);                     // pas de terre dans le lit de la riviere
		float nearRiv = exp(-pow(max(aq - 0.8, 0.0) / 2.5, 2.0));    // proximite de l'eau (pour les fusions)

		// pieds d'arbres (jonction mur / sol)
		float rr = max(uSym2.z, 1e-3) * 0.55;
		float tbH = 0.0, tbD = 1e9;
		vec2 tbP = vec2(0.0), tbN = vec2(0.0, 1.0);
		for (int i = 0; i < 64; i++) {
			vec4 b = texelFetch(sTD2DInputs[1], ivec2(i, 2), 0);
			if (b.w < 0.5) break;
			vec2 dv = w - b.xy;
			float d = mix(length(dv), max(abs(dv.x), abs(dv.y)), formF);
			tbH += exp(-(d * d) / (rr * rr));
			if (d < tbD) {
				tbD = d; tbP = b.xy;
				int bf = int(b.z + 0.5);
				tbN = bf == 1 ? vec2(0.0, -1.0) : bf == 2 ? vec2(-1.0, 0.0) : bf == 3 ? vec2(0.0, 1.0) : vec2(1.0, 0.0);
			}
		}
		float tbNear = exp(-pow(tbD / rr, 2.0)) * uSym2.x;

		// RACINES : les arbres plongent dans le sol, et fusionnent avec l'eau
		float rootMask = 0.0;
		if (uSym2.y > 0.0 && uCArbre.w > 0.0 && tbD < uSym2.z * 2.5) {
			vec2 rel = w - tbP;
			float r = length(rel);
			float fwd = dot(rel, tbN);
			float ang = atan(dot(rel, vec2(-tbN.y, tbN.x)), fwd);
			float wob = (1.0 - formF) * 0.9 * (noise3(vec3(r * 16.0, ang * 2.0, tbP.x * 31.0 + tbP.y * 17.0)) - 0.5);
			float y = (ang + wob) / PI * 7.0;
			float ri = floor(y + 0.5);
			float lr = uSym2.z * (0.35 + 0.8 * hash1(ri * 7.3 + tbP.x * 13.0 + tbP.y * 5.0)) * (1.0 + 1.5 * nearRiv);
			float grow = (T - uArbre.y) * uArbre.x * 1.5;
			float fade = (1.0 - smoothstep(lr * 0.5, lr, r)) * smoothstep(grow, grow - 0.02, r);
			float line = aaLine(y, 1.4) * step(0.0, fwd + 0.002) * step(abs(ang), 1.5);
			vec2 gp = floor(w * 700.0);                                  // en nuage de points, comme les arbres
			float pts = 0.35 + 0.65 * step(0.35, hash2(gp));
			rootMask = line * fade * uSym2.y * (isWall ? climb : 1.0);
			vec3 rc = mix(uCArbre.rgb, mix(uCEau.rgb, vec3(1.0), 0.35), nearRiv * uSym.x);
			float tw = 1.0 - uArbre.z * (0.5 + 0.5 * sin(T * 2.3 + hash2(gp) * 40.0));
			col += rc * rootMask * pts * tw * uCArbre.w * 0.9;
		}

		// TERRE : courbes de niveau autour de la riviere ; parcelles quand l'humain colonise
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
			// jonction : le pied des arbres devient un reseau concentrique topographique
			h += uSym2.x * 0.9 * tbH;
			float x = h * uTerre.x + 0.5;
			// la terre se forme autour de la riviere : les courbes suivent les berges
			float bk = aq - 1.0;
			x = mix(x, bk * 1.6 + 0.5, uSym.y * exp(-pow(bk / 2.5, 2.0)) * (1.0 - tbNear));
			float line = aaLine(x, uTerre.y);
			// l'humain fige la terre en parcelles carrees et rectangulaires
			float pf = smoothstep(0.45, 1.0, formF);
			if (pf > 0.001) line = mix(line, parcels(w, max(uHum.w, 0.01)), pf);
			float k = floor(x + 0.5);
			float major = mod(k, 5.0) == 0.0 ? 1.6 : 1.0;
			float var = 0.55 + 0.45 * noise3(vec3(w * 7.0, T * 0.15));
			float fl = 1.0 - uTerre.w * (0.5 + 0.5 * sin(T * (1.0 + 3.0 * hash1(k)) + hash1(k * 3.1) * 40.0));
			float pul = 1.0 + uTerre2.w * pow(0.5 + 0.5 * cos((k * 0.35 - T * uPulse.y * 0.01) * 2.0 * PI), max(uPulse.w, 0.5));
			float R = (T - uTerre2.z) * uTerre.z;
			float rev = smoothstep(R, R - 0.08, distance(w, uTerre2.xy));
			vec3 c = uCTerre.rgb * uCTerre.w * line * major * var * fl * pul * rev;
			// symbiose : la terre se teinte d'eau pres de la riviere
			c = mix(c, uCEau.rgb * uCTerre.w * line * var * rev, uSym.x * 0.6 * exp(-pow(bk / 1.2, 2.0)));
			// jonction : les anneaux autour des pieds d'arbres prennent la couleur des arbres
			c = mix(c, uCArbre.rgb * uCTerre.w * line * var * fl * rev, tbNear * 0.7);
			col += c * climb * land;
			floorTint += uCTerre.rgb * rev * land;
		}

		// EAU : grande riviere en longues lignes de courant + tourbillons
		if (uCEau.w > 0.0) {
			float bank = 1.0 - smoothstep(0.75, 1.35, abs(q));
			float sRev = (T - uEau2.y) * uEau2.z;
			float flowIn = smoothstep(sRev, sRev - 0.1, sR);
			if (bank > 0.0 && flowIn > 0.0) {
				float turb = uEau.w * (1.0 - formF);
				float y = q * uEau.y + turb * (0.6 * sin(sR * 11.0 + q * 2.0 - T * 0.4) + 1.2 * (fbm(vec3(sR * 4.0, q * 1.5, T * 0.08)) - 0.5));
				float li = floor(y + 0.5);
				float line = aaLine(y, 1.2);
				float hl = hash1(li * 7.7);
				float streak = pow(0.5 + 0.5 * sin(sR * (18.0 + 14.0 * hl) - T * uEau.z * (0.7 + 0.6 * hl) + hl * 6.28), 3.0);
				float fl = 1.0 - uEau2.w * (0.5 + 0.5 * sin(T * (2.0 + 5.0 * hl) + hl * 50.0));
				vec3 c = mix(uCEau.rgb, vec3(1.0), 0.15 + 0.6 * streak) * (0.25 + 0.95 * streak) * line * fl;
				// tourbillons au bord du courant (carres quand l'humain colonise)
				float sp = 6.0 * wR;
				float kk = floor(sR / sp + 0.5);
				float he = hash1(kk * 13.1);
				if (uEau2.x > 0.0 && he > 0.35) {
					vec2 ec = vec2(kk * sp, (he > 0.67 ? 0.7 : -0.7) * wR);
					vec2 e = vec2(sR, dR) - ec;
					float er = mix(length(e), max(abs(e.x), abs(e.y)), formF);
					float rad = 0.85 * wR;
					float inE = 1.0 - smoothstep(rad * 0.7, rad, er);
					float ang = atan(e.y, e.x);
					float ring = aaLine(er / wR * uEau.y * 0.9, 1.1);
					float spin = pow(0.5 + 0.5 * sin(ang * 2.0 - T * uEau.z * 0.25 / max(er, 0.01) * 0.05 + er * 40.0), 2.0);
					vec3 ce = mix(uCEau.rgb, vec3(1.0), 0.5 * spin) * ring * (0.3 + 0.9 * spin);
					c = mix(c, ce, inE * uEau2.x);
				}
				// symbiose : bords de la riviere teintes de terre
				c = mix(c, c * 0.5 + uCTerre.rgb * length(c) * 0.5, uSym.x * 0.5 * smoothstep(0.5, 1.2, abs(q)));
				// fusion eau / racines : le courant s'efface et se teinte la ou les racines boivent
				c = mix(c, c * 0.35 + uCArbre.rgb * length(c) * 0.5, clamp(rootMask * 1.5, 0.0, 1.0));
				col += c * uCEau.w * bank * flowIn * climb;
				floorTint += uCEau.rgb * bank * flowIn;
			}
		}
	}

	// ---- murs : arbres en nuages de points + air
	if (isWall) {
		float airMask = 0.0;
		// AIR : nuages de points diffus qui descendent du haut
		if (uCAir.w > 0.0) {
			float on = smoothstep(uAir.w, uAir.w + 6.0, T);
			float top = smoothstep(H * (1.0 - uAir.y), H, hgt);
			float ang = L / 4.0 * 2.0 * PI;
			vec3 p = vec3(cos(ang) * 4.0 / (2.0 * PI) * 6.0, sin(ang) * 4.0 / (2.0 * PI) * 6.0, (hgt + T * uAir.z) * 6.0);
			vec3 pq = mix(p, floor(p * 1.5) / 1.5, formF);
			float dens = smoothstep(0.35, 0.8, fbm(pq + vec3(0.0, 0.0, T * 0.02))) * top * uAir.x * on;
			// points : une cellule = un point au hasard
			vec2 g = vec2(L * 260.0, (hgt + T * uAir.z) * 260.0);
			vec2 ci = floor(g);
			vec2 off = mix(vec2(hash2(ci), hash2(ci + 17.3)), vec2(0.5), formF);
			float pd = length(fract(g) - off);
			float pt = smoothstep(0.38, 0.12, pd) * step(hash2(ci + 3.1), dens);
			float tw = 1.0 - uSym.w * (0.5 + 0.5 * sin(T * (1.0 + 4.0 * hash2(ci + 5.0)) + hash2(ci) * 30.0));
			vec3 ac = uCAir.rgb * (0.5 + 0.5 * hash2(ci + 9.0));
			// echange air <-> arbres : l'air se teinte pres des couronnes
			float cr = crown(face, uv);
			ac = mix(ac, uCArbre.rgb, clamp(cr * 6.0, 0.0, 1.0) * uSym.z * 0.6);
			col += ac * pt * tw * uCAir.w + uCAir.rgb * dens * 0.06 * uCAir.w;
			airMask = dens;
		}
		// ARBRES
		if (uCArbre.w > 0.0) {
			vec4 tr = treeTex(face, uv);
			float dens = mix(tr.r, tr.g, formF);
			if (dens > 0.0) {
				float grow = (T - uArbre.y) * uArbre.x;
				float rev = smoothstep(grow, grow - 0.02, tr.b);
				float rnd = tr.a;
				float tw = 1.0 - uArbre.z * (0.5 + 0.5 * sin(T * (1.5 + 5.0 * rnd) + rnd * 60.0));
				vec3 c = uCArbre.rgb;
				// symbiose sol -> arbres : la base prend la couleur du sol, la seve monte
				vec3 soil = mix(uCTerre.rgb, uCEau.rgb, 0.4);
				c = mix(c, soil, uSym.x * 0.7 * exp(-hgt / 0.05));
				float sap = pow(0.5 + 0.5 * cos((tr.b * 12.0 - T * uPulse.y * 0.006) * 2.0 * PI), max(uPulse.w, 0.5));   // la seve monte depuis le sol
				c += soil * sap * uArbre.w * uSym.x;
				// echange air -> arbres : la couronne blanchit sous l'air
				c = mix(c, uCAir.rgb, clamp(airMask * 2.0, 0.0, 1.0) * uSym.z * 0.5);
				float baseFade = mix(1.0, smoothstep(0.0, 0.06, hgt), uSym2.x * 0.85);   // le tronc se fond dans les anneaux du sol
				col += c * dens * rev * tw * uCArbre.w * baseFade;
			}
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
