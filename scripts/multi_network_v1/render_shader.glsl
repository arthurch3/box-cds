// multi_network_v1 / render_shader : rendu commun des 4 reseaux, sur la boite depliee (sol + 4 murs)
// Entree 0 : carte des reseaux ; entree 1 : etat de colonisation
uniform vec4 uT;        // x = temps (s), y = longueur du front (px), z = eclat du front, w = fondu apparition (px)
uniform vec4 uCol1;     // couleur terre (rgb), w = luminosite terre
uniform vec4 uCol2;     // couleur eau
uniform vec4 uCol3;     // couleur feu
uniform vec4 uCol4;     // couleur air
uniform vec4 uSp;       // vitesses de croissance (px/s)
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

out vec4 fragColor;

float comp4(vec4 v, int i) { return i == 1 ? v.x : (i == 2 ? v.y : (i == 3 ? v.z : v.w)); }
vec4 colOf(int i) { return i == 1 ? uCol1 : (i == 2 ? uCol2 : (i == 3 ? uCol3 : uCol4)); }

void main()
{
	ivec2 tsize = textureSize(sTD2DInputs[0], 0);
	ivec2 p = clamp(ivec2(vUV.st * vec2(tsize)), ivec2(0), tsize - 1);
	vec4 m = texelFetch(sTD2DInputs[0], p, 0);
	ivec2 ssize = textureSize(sTD2DInputs[1], 0);
	vec4 st = texelFetch(sTD2DInputs[1], clamp(ivec2(vUV.st * vec2(ssize)), ivec2(0), ssize - 1), 0);
	float T = uT.x;
	vec3 col = uBg.rgb;
	// coins vides de la croix (hors boite) : noir
	{
		float s = 0.5, a = 0.25, b = 0.75;
		vec2 q = vUV.st;
		bool ix = q.x >= a && q.x < b, iy = q.y >= a && q.y < b;
		if (!ix && !iy) { fragColor = TDOutputSwizzle(vec4(0.0, 0.0, 0.0, 1.0)); return; }
	}

	// halos des points de depart
	vec2 uv = vUV.st;
	vec2 rp[4] = vec2[4](uR12.xy, uR12.zw, uR34.xy, uR34.zw);
	for (int i = 1; i <= 4; i++) {
		if (comp4(uOn, i) < 0.5) continue;
		float started = clamp((T - comp4(uDl, i)) * 4.0, 0.0, 1.0);
		vec2 dr = (uv - rp[i - 1]) * vec2(uRoot.z, 1.0);
		float g = uRoot.x * exp(-dot(dr, dr) / max(uRoot.y * uRoot.y, 1e-6));
		g *= 0.75 + 0.25 * sin(T * 3.0 + float(i) * 1.7);
		col += mix(colOf(i).rgb, vec3(1.0), 0.5) * g * started;
	}

	int id = int(floor(m.b + 1e-4));
	int owner = int(st.r + 0.5);
	if (m.g > 0.0 && id >= 1 && id <= 4) {
		float rnd = fract(m.b) / 0.9;
		float front = (T - comp4(uDl, id)) * comp4(uSp, id);
		float behind = front - m.r;
		if (behind >= 0.0) {
			if (owner < 1) owner = id;
			int prev = int(st.b + 0.5);
			if (prev < 1) prev = owner;
			float since = T - st.g;
			float tr = smoothstep(0.0, max(uColon.z, 1e-3), since);
			vec4 c0 = colOf(prev), c1 = colOf(owner);
			vec3 base = mix(c0.rgb * c0.w, c1.rgb * c1.w, tr);
			bool bridge = m.a < -0.5;
			float th = max(m.a, 0.0);

			float appear = clamp(behind / max(uT.w, 1.0), 0.0, 1.0);
			float v = 0.5 + 0.5 * sin(m.r / max(uLight.z, 1.0) * 6.2831 + rnd * 40.0);
			v = mix(v, 0.5 + 0.5 * sin(m.r / max(uLight.z, 1.0) * 2.7 + rnd * 17.0), 0.5);
			float inten = mix(1.0, 0.25 + 0.75 * v, uLight.y);
			inten *= mix(1.0, 0.6 + 0.8 * th, uLight.w);
			float fl = comp4(uFl, owner);
			inten *= 1.0 - fl * (0.5 + 0.5 * sin(T * (2.0 + 9.0 * rnd) + rnd * 100.0));
			float ph = (m.r - T * uPulse.y) / max(uPulse.z, 1.0);
			inten += uPulse.x * pow(0.5 + 0.5 * cos(ph * 6.2831), max(uPulse.w, 0.01));
			inten *= 1.0 + uBg.w * sin(T * 6.2831 * uRoot.w);

			vec3 c = base * inten * uLight.x;
			// front de croissance
			c += mix(c1.rgb, vec3(1.0), 0.6) * exp(-behind / max(uT.y, 1.0)) * uT.z;
			// eclat au moment de la colonisation
			if (owner != prev)
				c += mix(c1.rgb, vec3(1.0), 0.5) * uColon.x * exp(-max(since, 0.0) / max(uColon.y, 1e-3));
			// points de contact entre reseaux
			if (bridge) c += vec3(1.0) * uColon.w * (0.6 + 0.4 * sin(T * 5.0 + rnd * 20.0));
			col += c * m.g * appear;
		}
	}
	fragColor = TDOutputSwizzle(vec4(col, 1.0));
}
