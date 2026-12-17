// multi_root_2 / net_shader
// Entree 0 : carte du reseau (R = temps d'arrivee px, G = couverture, B = forme + alea branche, A = epaisseur)
// Entree 1 : points de depart (16x1 : x, y, forme, actif)
uniform vec4 uFront;      // x = front (px), y = maxdist, z = temps (s), w = longueur du front (px)
uniform vec4 uColRoot;    // couleur pres de la racine
uniform vec4 uColTip;     // couleur aux extremites
uniform vec4 uColFront;   // couleur du front de propagation
uniform vec4 uBg;         // fond
uniform vec4 uPulse;      // x = amplitude, y = vitesse (px/s), z = longueur d'onde (px), w = nettete
uniform vec4 uLight;      // x = luminosite, y = variation d'intensite, z = echelle variation (px), w = scintillement
uniform vec4 uFrontGlow;  // x = intensite front, y = gradient couleur (exposant), z = epaisseur->luminosite, w = fondu apparition (px)
uniform vec4 uRoot;       // z = intensite halo des points de depart, w = taille halo
uniform vec4 uColRiver;   // couleur des racines-rivieres, w = force de la teinte par forme
uniform vec4 uColIsland;  // couleur des racines-ilots
uniform vec4 uColTree;    // couleur des racines-arbres
uniform vec4 uPulse2;     // x = pulsation globale amplitude, y = frequence (Hz), z = pulses depuis la racine (0/1), w = res aspect

out vec4 fragColor;

vec3 shapeCol(float k) {
	return k < 0.5 ? uColRiver.rgb : (k < 1.5 ? uColIsland.rgb : uColTree.rgb);
}

void main()
{
	// lecture par UV : independant de la resolution de sortie (licence, projecteurs...)
	ivec2 tsize = textureSize(sTD2DInputs[0], 0);
	ivec2 px = clamp(ivec2(vUV.st * vec2(tsize)), ivec2(0), tsize - 1);
	vec4 d = texelFetch(sTD2DInputs[0], px, 0);
	float arrive = d.r;
	float cov = d.g;
	float kind = floor(d.b);
	float rnd = fract(d.b);
	float th = d.a;
	float front = uFront.x;
	float maxd = max(uFront.y, 1.0);
	float t = uFront.z;

	vec3 col = uBg.rgb;

	// halos des points de depart (sources, cotes des ilots, pieds des arbres)
	vec2 uv = vUV.st;
	float pulseR = 0.75 + 0.25 * sin(t * 3.0);
	for (int i = 0; i < 16; i++) {
		vec4 r = texelFetch(sTD2DInputs[1], ivec2(i, 0), 0);
		if (r.a < 0.5) continue;
		vec2 dr = (uv - r.xy) * vec2(uPulse2.w, 1.0);
		float g0 = uRoot.z * exp(-dot(dr, dr) / max(uRoot.w * uRoot.w, 1e-6)) * pulseR;
		col += mix(uColFront.rgb, shapeCol(r.b), 0.5) * g0 * clamp(front / 40.0, 0.0, 1.0);
	}

	if (cov > 0.0 && arrive < front) {
		float behind = front - arrive;
		float appear = clamp(behind / max(uFrontGlow.w, 1.0), 0.0, 1.0);

		// couleur : gradient racine -> extremites
		float g = pow(clamp(arrive / maxd, 0.0, 1.0), uFrontGlow.y);
		vec3 base = mix(uColRoot.rgb, uColTip.rgb, g);
		// teinte par forme : eau, terre, arbres
		base = mix(base, shapeCol(kind) * mix(1.0, 0.55, g), uColRiver.w);

		// variation d'intensite le long des branches
		float v = 0.5 + 0.5 * sin(arrive / max(uLight.z, 1.0) * 6.2831 + rnd * 40.0);
		v = mix(v, 0.5 + 0.5 * sin(arrive / max(uLight.z, 1.0) * 2.7 + rnd * 17.0), 0.5);
		float inten = mix(1.0, 0.25 + 0.75 * v, uLight.y);
		inten *= mix(1.0, 0.6 + 0.8 * th, uFrontGlow.z);

		// scintillement par branche
		float fl = 1.0 - uLight.w * (0.5 + 0.5 * sin(t * (2.0 + 6.0 * rnd) + rnd * 100.0));
		inten *= fl;

		// impulsions lumineuses qui parcourent le reseau depuis la racine
		float ph = (arrive - t * uPulse.y) / max(uPulse.z, 1.0);
		if (uPulse2.z < 0.5) ph += rnd * 3.0;
		float pulse = pow(0.5 + 0.5 * cos(ph * 6.2831), max(uPulse.w, 0.01));
		inten += uPulse.x * pulse;

		// respiration globale
		inten *= 1.0 + uPulse2.x * sin(t * 6.2831 * uPulse2.y);

		vec3 c = base * inten * uLight.x;

		// front de propagation incandescent
		float tip = exp(-behind / max(uFront.w, 1.0));
		c += uColFront.rgb * tip * uFrontGlow.x;

		col += c * cov * appear;
	}
	fragColor = TDOutputSwizzle(vec4(col, 1.0));
}
