# multi_network / world : generation des elements de la boite (riviere, collines)
#
# Espace commun "deplie" (unites : 1 = cote du sol)
#   sol    : 0 <= x <= 1, 0 <= y <= 1
#   murs   : bandes de hauteur WALL_H autour du sol (nord y>1, est x>1, sud y<0, ouest x<0)
# Coordonnees locales d'un mur : u (0-1, de gauche a droite vu depuis l'interieur), z (0 = bas, WALL_H = haut).
import math
import random
import numpy as np

WALL_H = 0.5   # 1908 x 954 -> hauteur = moitie de la largeur


# ----------------------------------------------------------------- terre
def bumps(seed, n=36, margin=0.15):
	"""Collines / cuvettes de la carte topographique. Renvoie (n, 4) : x, y, rayon, amplitude."""
	r = random.Random(seed * 31 + 1)
	out = []
	for i in range(n):
		x = -margin + (1 + 2 * margin) * r.random()
		y = -margin + (1 + 2 * margin) * r.random()
		rad = 0.05 + 0.22 * r.random() ** 1.5
		amp = (0.35 + 0.65 * r.random()) * (1 if r.random() < 0.8 else -0.6)
		out.append((x, y, rad, amp))
	return np.array(out, np.float32)


# ----------------------------------------------------------------- eau
def _octilinear(a, b):
	"""Trajet 'metro' entre a et b : un troncon a 45 degres puis un troncon droit."""
	dx, dy = b[0] - a[0], b[1] - a[1]
	m = min(abs(dx), abs(dy))
	mid = (a[0] + math.copysign(m, dx), a[1] + math.copysign(m, dy))
	return [mid, b]


def river(seed, n=64, extend=0.18):
	"""Grande riviere qui traverse le sol (diagonale ou bord a bord, au hasard).
	Renvoie (n, 4) : xy organique, xy geometrique (meme nombre de points, completes)."""
	r = random.Random(seed * 53 + 7)
	mode = r.choice(['diagonal', 'across', 'across'])
	if mode == 'diagonal':
		c = r.randrange(4)
		corners = [(0, 0), (1, 1), (1, 0), (0, 1)]
		a = corners[c]; b = corners[c ^ 1]
		a = (a[0] + r.uniform(-0.1, 0.25) * (1 if a[0] == 0 else -1), a[1] + r.uniform(-0.1, 0.25) * (1 if a[1] == 0 else -1))
		b = (b[0] + r.uniform(-0.1, 0.25) * (1 if b[0] == 0 else -1), b[1] + r.uniform(-0.1, 0.25) * (1 if b[1] == 0 else -1))
	else:
		if r.random() < 0.5:
			a = (0.0, r.uniform(0.15, 0.85)); b = (1.0, r.uniform(0.15, 0.85))
		else:
			a = (r.uniform(0.15, 0.85), 0.0); b = (r.uniform(0.15, 0.85), 1.0)
		if r.random() < 0.5:
			a, b = b, a
	a = np.array(a, float); b = np.array(b, float)
	d = b - a
	L = np.linalg.norm(d); d /= L
	nrm = np.array([-d[1], d[0]])
	t = np.linspace(-extend / L, 1 + extend / L, n)
	off = np.zeros(n)
	for k in range(3):
		f = r.uniform(1.0, 2.6) * (k + 1) * 0.8
		off += r.uniform(0.04, 0.12) / (k + 1) * np.sin(t * math.pi * f + r.uniform(0, math.tau))
	off *= np.clip(np.minimum(t, 1 - t) * 6 + 0.4, 0, 1)
	pts = a[None, :] + (t * L)[:, None] * d[None, :] + off[:, None] * nrm[None, :]
	# version geometrique : quelques points de passage relies en "lignes de metro"
	keys = pts[np.linspace(0, n - 1, 7).astype(int)]
	geo = [tuple(keys[0])]
	for i in range(1, len(keys)):
		geo += _octilinear(geo[-1], tuple(keys[i]))
	geo = np.array(geo, float)
	g = np.repeat(geo[-1:], n, 0)
	g[:len(geo)] = geo
	return np.concatenate([pts, g], 1).astype(np.float32), len(geo)


def fit(w, h, cap=1280):
	s = min(1.0, cap / max(w, h))
	return max(1, int(round(w * s))), max(1, int(round(h * s)))
