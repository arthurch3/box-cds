// multi_network_v1 / render_shader : rendu des reseaux (generation continue) sur la boite depliee
// Entree 0 : calque du dessus ; entree 1 : calque du dessous ; entree 2 : etat de colonisation (calque du dessus)
// Calques : R = mort (s), G = couverture, B = id + alea*0.9 (point de contact : id + 0.95), A = naissance (s)
// Ids : 1 terre, 2 eau, 3 feu, 4 air, 5 humain (rouge, colonisateur)
uniform vec4 uT;        // x = temps (s), y = longueur du front (px), z = eclat du front, w = fondu apparition (px)
uniform vec4 uCol1;     // couleur terre (rgb), w = luminosite
uniform vec4 uCol2;     // couleur eau
uniform vec4 uCol3;     // couleur feu
uniform vec4 uCol4;     // couleur air
uniform vec4 uSp;       // vitesses effectives de croissance (px/s)
uniform vec4 uDl;       // delais (s)
uniform vec4 uFl;       // scintillement par reseau
uniform vec4 uPulse;    // x = intensite, y = vitesse (px/s), z = espacement (px), w = finesse
uniform vec4 uLight;    // x = luminosite globale, y = variation d'intensite, z = echelle variation (px), w = troncs plus lumineux
uniform vec4 uColon;    // x = eclat de colonisation, y = duree de l'eclat (s), z = duree de transition de couleur (s), w = eclat des ponts
uniform vec4 uBg;       // fond (rgb), w = respiration
uniform vec4 uRoot;     // x = halo racine, y = taille halo, z = aspect (w/h), w = frequence respiration
uniform vec4 uR12;      // positions racines 1 et 2 (uv)
uniform vec4 uR34;      // positions racines 3 et 4 (uv)
uniform vec4 uOn;       // reseaux actifs (0/1)
uniform vec4 uIdle;     // couleur de repos (vert, rgb), w = 1 : tous les reseaux naturels en vert
uniform vec4 uHum;      // couleur du reseau humain (rgb), w = luminosite
uniform vec4 uHum2;     // x = vitesse humain (px/s), y = scintillement humain, z = mode (0 mange, 1 superposition), w = duree de retraction (s)
uniform vec4 uHumP;     // xy = position du dernier visiteur (uv), z = visiteur present, w = eclat de la retraction

out vec4 fragColor;

float comp4(vec4 v, int i) { return i == 1 ? v.x : (i == 2 ? v.y : (i == 3 ? v.z : v.w)); }
vec4 colOf(int i) {
	if (i == 5) return uHum;
	vec4 c = i == 1 ? uCol1 : (i == 2 ? uCol2 : (i == 3 ? uCol3 : uCol4));
	// etat de repos : tous les reseaux naturels sont verts (chacun garde une nuance de sa couleur)
	return vec4(mix(c.rgb, mix(uIdle.rgb, c.rgb, 0.12), uIdle.w), c.w);
}
float speedOf(int i) { return i == 5 ? uHum2.x : comp4(uSp, i); }
float flickOf(int i) { return i == 5 ? uHum2.y : comp4(uFl, i); }

// couleur d'un pixel d'un calque (rgb) et son opacite (a)
vec4 shade(vec4 m, vec4 st, bool useState, float T)
{
	if (m.g <= 0.0 || T < m.a || T >= m.r) return vec4(0.0);
	int id = int(floor(m.b + 1e-4));
	if (id < 1 || id > 5) return vec4(0.0);
	float fb = fract(m.b);
	bool bridge = fb > 0.92;
	float rnd = bridge ? 0.5 : fb / 0.9;
	float age = T - m.a;
	float left = m.r - T;                       // temps avant la retraction complete
	float sp = max(speedOf(id), 1.0);
	float behind = age * sp;                    // distance derriere le front de croissance (px)

	int owner = id, prev = id;
	float since = 1e3;
	if (useState && uHum2.z < 0.5 && abs(st.a - m.a) < 1e-3 && st.r > 0.5) {
		owner = int(st.r + 0.5);
		prev = int(st.b + 0.5);
		if (prev < 1) prev = owner;
		since = T - st.g;
	}
	float tr = smoothstep(0.0, max(uColon.z, 1e-3), since);
	vec4 c0 = colOf(prev), c1 = colOf(owner);
	vec3 base = mix(c0.rgb * c0.w, c1.rgb * c1.w, tr);

	float appear = clamp(behind / max(uT.w, 1.0), 0.0, 1.0);
	// retraction : la branche s'eteint de sa base vers sa pointe
	float rd = max(uHum2.w, 1e-3);
	float fade = smoothstep(0.0, rd, left);
	float dpx = m.a * sp;                       // position le long de la branche (px)
	float v = 0.5 + 0.5 * sin(dpx / max(uLight.z, 1.0) * 6.2831 + rnd * 40.0);
	v = mix(v, 0.5 + 0.5 * sin(dpx / max(uLight.z, 1.0) * 2.7 + rnd * 17.0), 0.5);
	float inten = mix(1.0, 0.25 + 0.75 * v, uLight.y);
	inten *= 1.0 - flickOf(owner) * (0.5 + 0.5 * sin(T * (2.0 + 9.0 * rnd) + rnd * 100.0));
	float ph = (dpx - T * uPulse.y) / max(uPulse.z, 1.0);
	inten += uPulse.x * pow(0.5 + 0.5 * cos(ph * 6.2831), max(uPulse.w, 0.01));
	inten *= 1.0 + uBg.w * sin(T * 6.2831 * uRoot.w);

	vec3 c = base * inten * uLight.x;
	// front de croissance
	c += mix(c1.rgb, vec3(1.0), 0.6) * exp(-behind / max(uT.y, 1.0)) * uT.z;
	// lueur de la retraction (la branche se consume avant de disparaitre)
	c += mix(c1.rgb, vec3(1.0), 0.3) * (1.0 - fade) * fade * 4.0 * uHumP.w;
	// eclat au moment ou un reseau en mange un autre
	if (owner != prev)
		c += mix(c1.rgb, vec3(1.0), 0.5) * uColon.x * exp(-max(since, 0.0) / max(uColon.y, 1e-3));
	// points de contact entre reseaux
	if (bridge) c += vec3(1.0) * uColon.w * (0.6 + 0.4 * sin(T * 5.0 + rnd * 20.0));
	return vec4(c, m.g * appear * fade);
}

void main()
{
	vec2 uv = vUV.st;
	float T = uT.x;
	// coins vides de la croix (hors boite) : noir
	{
		float a = 0.25, b = 0.75;
		bool ix = uv.x >= a && uv.x < b, iy = uv.y >= a && uv.y < b;
		if (!ix && !iy) { fragColor = TDOutputSwizzle(vec4(0.0, 0.0, 0.0, 1.0)); return; }
	}
	ivec2 tsize = textureSize(sTD2DInputs[0], 0);
	ivec2 p = clamp(ivec2(uv * vec2(tsize)), ivec2(0), tsize - 1);
	vec4 m0 = texelFetch(sTD2DInputs[0], p, 0);
	vec4 m1 = texelFetch(sTD2DInputs[1], p, 0);
	ivec2 ssize = textureSize(sTD2DInputs[2], 0);
	vec4 st = texelFetch(sTD2DInputs[2], clamp(ivec2(uv * vec2(ssize)), ivec2(0), ssize - 1), 0);

	vec3 col = uBg.rgb;
	// halos des derniers points de depart
	vec2 rp[4] = vec2[4](uR12.xy, uR12.zw, uR34.xy, uR34.zw);
	for (int i = 1; i <= 4; i++) {
		if (comp4(uOn, i) < 0.5) continue;
		float started = clamp((T - comp4(uDl, i)) * 4.0, 0.0, 1.0);
		vec2 dr = (uv - rp[i - 1]) * vec2(uRoot.z, 1.0);
		float g = uRoot.x * exp(-dot(dr, dr) / max(uRoot.y * uRoot.y, 1e-6));
		g *= 0.75 + 0.25 * sin(T * 3.0 + float(i) * 1.7);
		col += mix(colOf(i).rgb, vec3(1.0), 0.5) * g * started;
	}
	// halo du visiteur
	if (uHumP.z > 0.5) {
		vec2 dr = (uv - uHumP.xy) * vec2(uRoot.z, 1.0);
		float g = uRoot.x * 1.5 * exp(-dot(dr, dr) / max(uRoot.y * uRoot.y, 1e-6)) * (0.75 + 0.25 * sin(T * 6.0));
		col += mix(uHum.rgb, vec3(1.0), 0.4) * g;
	}
	vec4 L1 = shade(m1, st, false, T);
	vec4 L0 = shade(m0, st, true, T);
	vec3 under = col + L1.rgb * L1.a;
	// calque du dessus : il cache celui du dessous
	col = mix(under, col + L0.rgb, clamp(L0.a, 0.0, 1.0));
	fragColor = TDOutputSwizzle(vec4(col, 1.0));
}
