# multi_network / world : generation des elements de la boite
#
# Espace commun "deplie" (unites : 1 = cote du sol)
#   sol    : 0 <= x <= 1, 0 <= y <= 1
#   murs   : bandes de hauteur WALL_H autour du sol (nord y>1, est x>1, sud y<0, ouest x<0)
#   Les murs touchent le sol par leur bas : ce qui sort du sol monte sur le bas du mur.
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


# ----------------------------------------------------------------- arbres
def _snap_angle(a, step=math.pi / 4):
	return round(a / step) * step


def _layout(r, n_min, n_max):
	"""Emplacements des arbres d'un mur : position u (0-1) et profondeur z (0 = tout pres, 1 = au loin)."""
	ntree = r.randint(int(n_min), max(int(n_min), int(n_max)))
	slots = np.linspace(0.06, 0.94, ntree) + np.array([r.uniform(-0.45, 0.45) / ntree for _ in range(ntree)])
	depths = [r.random() ** 0.8 for _ in range(ntree)]
	return [min(max(float(x), 0.03), 0.97) for x in slots], depths


def tree_bases(seed, face, n_min=3, n_max=5):
	"""Pieds d'arbres d'un mur, [(u, profondeur)] : meme tirage que trees()."""
	r = random.Random(seed * 97 + face * 1013)
	u, z = _layout(r, n_min, n_max)
	return list(zip(u, z))


def wall_to_world(face, u, z=0.0):
	"""Point d'un mur (u, hauteur z) -> espace deplie commun."""
	if face == 1: return (u, 1.0 + z)
	if face == 2: return (1.0 + z, 1.0 - u)
	if face == 3: return (1.0 - u, -z)
	return (-z, u)


def trees(seed, face, n_min=3, n_max=5, density=1.0, spread=1.0):
	"""Arbres d'un mur, en nuages de points. Renvoie (pts organiques, pts geometriques, arrivee, alea).
	La version geometrique a la meme structure mais angles a 45 degres, troncons droits, points alignes."""
	r = random.Random(seed * 97 + face * 1013)
	slots, depths = _layout(r, n_min, n_max)
	PO, PG, AR, RN, DZ = [], [], [], [], []
	grid = 0.0035
	cur = {'z': 0.0}

	def put(po, pg, arr):
		PO.append(po); PG.append((round(pg[0] / grid) * grid, round(pg[1] / grid) * grid))
		AR.append(arr); RN.append(r.random()); DZ.append(cur['z'])

	def branch(po, pg, ang, length, depth, dist, thick):
		steps = max(2, int(length / 0.006))
		a_o = ang
		a_g = _snap_angle(ang)
		seg = length / steps
		for s in range(steps):
			a_o += r.gauss(0, 0.10 * (1 - 0.75 * thick))
			a_o += (math.pi / 2 - a_o) * 0.08 * thick     # les troncs restent droits
			npo = (po[0] + seg * math.cos(a_o), po[1] + seg * math.sin(a_o))
			npg = (pg[0] + seg * math.cos(a_g), pg[1] + seg * math.sin(a_g))
			nx, nz = -math.sin(a_o), math.cos(a_o)
			gx, gz = -math.sin(a_g), math.cos(a_g)
			half = (0.0007 + 0.009 * thick) * cur['s']   # demi-epaisseur de la branche
			cnt = int(density * (4 + 70 * thick))
			for k in range(cnt):
				t = r.random()
				# points concentres sur le contour de la branche (effet "scan" de l'image de reference)
				w = r.choice((-1, 1)) * (1 - abs(r.gauss(0, 0.25))) if r.random() < 0.65 else r.uniform(-1, 1)
				w *= half
				put((po[0] + (npo[0] - po[0]) * t + nx * w, po[1] + (npo[1] - po[1]) * t + nz * w),
				    (pg[0] + (npg[0] - pg[0]) * t + gx * w, pg[1] + (npg[1] - pg[1]) * t + gz * w),
				    dist + seg * (s + t))
			po, pg = npo, npg
		dist += length
		if depth <= 0 or po[1] > WALL_H * 0.96:
			for k in range(int(density * 18)):         # petit bouquet de feuilles
				ox, oz = r.gauss(0, 0.006 * spread * cur['s']), r.gauss(0, 0.004 * cur['s'])
				put((po[0] + ox, po[1] + oz), (pg[0] + ox * 0.5, pg[1] + oz * 0.5), dist + 0.01)
			return
		nb = 2 if r.random() < 0.65 else 3
		lvl = 7 - depth
		for k in range(nb):
			side = (k - (nb - 1) / 2) * (1 if r.random() < 0.5 else -1)
			na = a_o + side * r.uniform(0.35, 0.75) * spread * (1 + 0.15 * lvl) + r.gauss(0, 0.12)
			# la couronne s'etale : les branches hautes tendent vers l'horizontale, sans retomber
			na = min(max(na, math.radians(8)), math.radians(172))
			branch(po, pg, na, length * r.uniform(0.62, 0.8), depth - 1, dist, thick * 0.6)

	# du plus lointain au plus proche : perspective (petits et hauts sur le mur au loin, grands et bas tout pres)
	for i in sorted(range(len(slots)), key=lambda k: -depths[k]):
		x, z = slots[i], depths[i]
		cur['z'] = z
		cur['s'] = 1.25 - 0.8 * z
		y0 = z * WALL_H * 0.3
		h = r.uniform(0.75, 1.0)
		branch((x, y0), (x, y0), math.pi / 2 + r.gauss(0, 0.05), WALL_H * 0.24 * h * cur['s'], 7, 0.0, 1.0)
	return (np.array(PO, np.float32), np.array(PG, np.float32),
	        np.array(AR, np.float32), np.array(RN, np.float32), np.array(DZ, np.float32))


def wall_map(seed, face, W, H, **kw):
	"""Texture du mur : R = densite organique, G = densite geometrique, B = arrivee (unites), A = alea."""
	po, pg, ar, rn, dz = trees(seed, face, **kw)
	img = np.zeros((H, W, 4), np.float32)
	arr = np.full(H * W, 1e9, np.float32)
	dens_o = np.zeros(H * W, np.float32); dens_g = np.zeros(H * W, np.float32)
	rnd = np.zeros(H * W, np.float32)
	for pts, dens in ((po, dens_o), (pg, dens_g)):
		if not len(pts):
			continue
		x = (pts[:, 0] * W).astype(np.int64)
		y = (pts[:, 1] / WALL_H * H).astype(np.int64)
		ok = (x >= 0) & (y >= 0) & (x < W) & (y < H)
		idx = y[ok] * W + x[ok]
		# profondeur : les arbres lointains sont plus sombres et fins, les plus proches flous (profondeur de champ)
		z = dz[ok]
		wgt = (0.35 + 0.65 * rn[ok]) * (1.0 - 0.6 * z)
		near = z < 0.22
		far = ~near
		np.add.at(dens, idx[far], wgt[far])
		xn, yn, wn = x[ok][near], y[ok][near], wgt[near]
		for ddx, ddy, k in ((0, 0, 0.45), (1, 0, 0.2), (-1, 0, 0.2), (0, 1, 0.2), (0, -1, 0.2),
		                   (1, 1, 0.1), (-1, 1, 0.1), (1, -1, 0.1), (-1, -1, 0.1)):
			xx, yy = xn + ddx, yn + ddy
			o2 = (xx >= 0) & (yy >= 0) & (xx < W) & (yy < H)
			np.add.at(dens, yy[o2] * W + xx[o2], wn[o2] * k)
		order = np.argsort(-ar[ok], kind='stable')
		arr[idx[order]] = np.minimum(arr[idx[order]], ar[ok][order])
		rnd[idx] = rn[ok]
	img[..., 0] = np.tanh(dens_o).reshape(H, W)
	img[..., 1] = np.tanh(dens_g).reshape(H, W)
	img[..., 2] = arr.reshape(H, W)
	img[..., 3] = rnd.reshape(H, W)
	return img, len(po)


def fit(w, h, cap=1280):
	s = min(1.0, cap / max(w, h))
	return max(1, int(round(w * s))), max(1, int(round(h * s)))
