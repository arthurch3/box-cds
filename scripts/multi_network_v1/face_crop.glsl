// multi_network_v1 / face_crop : extrait une face de la boite depliee
// Entree 0 : rendu final de la boite depliee (carre, sol au centre, murs autour)
// Chaque mur est vu depuis l'interieur de la piece, bas du mur en bas de l'image :
//   nord : de l'ouest (gauche) a l'est (droite)   est : du nord au sud
//   sud  : de l'est a l'ouest                     ouest : du sud au nord
uniform vec4 uFace;   // x = face (0 sol, 1 nord, 2 est, 3 sud, 4 ouest)
out vec4 fragColor;
void main()
{
	vec2 uv = vUV.st;           // u : gauche -> droite, v : bas -> haut
	int f = int(uFace.x + 0.5);
	vec2 a;                      // coordonnees dans la boite depliee (0-1)
	if (f == 0)      a = vec2(0.25 + 0.5 * uv.x, 0.25 + 0.5 * uv.y);
	else if (f == 1) a = vec2(0.25 + 0.5 * uv.x, 0.75 + 0.25 * uv.y);
	else if (f == 2) a = vec2(0.75 + 0.25 * uv.y, 0.75 - 0.5 * uv.x);
	else if (f == 3) a = vec2(0.75 - 0.5 * uv.x, 0.25 - 0.25 * uv.y);
	else             a = vec2(0.25 - 0.25 * uv.y, 0.25 + 0.5 * uv.x);
	fragColor = TDOutputSwizzle(texture(sTD2DInputs[0], a));
}
