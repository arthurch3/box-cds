# multi_network_v1 / generator : generation CONTINUE de 4 reseaux (terre, eau, feu, air)
# + reseau humain (rouge) qui part de la position de chaque visiteur.
#
# BOITE : la grille est la boite depliee en croix (W = H = 2s) :
#   sol au centre (s x s), murs de hauteur s/2 autour (nord en haut, est a droite,
#   sud en bas, ouest a gauche ; le bas de chaque mur touche le sol).
#   Les coins de la croix sont vides : une pointe qui sort d'un mur par le cote
#   passe sur le mur voisin (rotation de 90 degres autour de l'arete verticale).
#
# Deux modes de rencontre :
#   eat     : grille d'occupation commune ; quand deux reseaux se touchent ils se connectent,
#             puis le plus lourd mange la couleur de l'autre (state_shader).
#   overlay : chaque reseau a sa grille, ils se superposent ; le poids regle la vitesse
#             et le calque (poids le plus fort au-dessus).
import math
import random
import numpy as np

HUMAN = 5

FLOOR, NORTH, EAST, SOUTH, WEST = 0, 1, 2, 3, 4


def face_of(x, y, W, H):
	"""face de la boite depliee sous le point (px), -1 = hors boite"""
	s = W * 0.5
	a, b = s * 0.5, s * 1.5
	if x < 0 or y < 0 or x >= W or y >= H:
		return -1
	inx, iny = a <= x < b, a <= y < b
	if inx and iny:
		return FLOOR
	if inx:
		return NORTH if y >= b else SOUTH
	if iny:
		return EAST if x >= b else WEST
	return -1


def wrap(x, y, src_face, W, H):
	"""point tombe dans un coin vide : on le replie sur le mur voisin.
	Renvoie (x, y, rotation en radians) ou None."""
	s = W * 0.5
	a, b = s * 0.5, s * 1.5
	if x < 0 or y < 0 or x >= W or y >= H:
		return None
	cx = a if x < a else b
	cy = a if y < a else b
	rx, ry = x - cx, y - cy
	for (nx, ny, rot) in ((-ry, rx, math.pi / 2), (ry, -rx, -math.pi / 2)):
		X, Y = cx + nx, cy + ny
		f = face_of(X, Y, W, H)
		if f > 0 and f != src_face:
			return X, Y, rot
	return None


def random_point(rng, W, H, margin=0.0):
	"""point aleatoire sur la boite (sol ou murs)"""
	for _ in range(200):
		x = rng.uniform(margin, 1 - margin) * W
		y = rng.uniform(margin, 1 - margin) * H
		if face_of(x, y, W, H) >= 0:
			return x, y
	return W * 0.5, H * 0.5


def snap_point(x, y, W, H):
	"""ramene un point de depart dans la boite (sur le sol s'il tombe dans un coin)"""
	if face_of(x, y, W, H) >= 0:
		return x, y
	s = W * 0.5
	return min(max(x, s * 0.5 + 2), s * 1.5 - 3), min(max(y, s * 0.5 + 2), s * 1.5 - 3)


def _stamp(W, H, X, Y, R, vals):
	"""Tamponne des disques antialiases. Renvoie la couverture et, pour chaque contribution,
	l'index pixel et les valeurs associees (liste)."""
	cov = np.zeros(H * W, np.float32)
	ri = np.ceil(R + 0.5).astype(np.int32)
	idx_all = []
	v_all = [[] for _ in vals]
	for r in np.unique(ri):
		m = ri == r
		ox, oy = np.meshgrid(np.arange(-r, r + 1), np.arange(-r, r + 1))
		ox = ox.ravel(); oy = oy.ravel()
		cx = np.floor(X[m])[:, None] + ox[None, :]
		cy = np.floor(Y[m])[:, None] + oy[None, :]
		dd = np.hypot(cx + 0.5 - X[m][:, None], cy + 0.5 - Y[m][:, None])
		w = np.clip(R[m][:, None] + 0.5 - dd, 0.0, 1.0)
		ok = (w > 0) & (cx >= 0) & (cy >= 0) & (cx < W) & (cy < H)
		idx_all.append((cy.astype(np.int64) * W + cx.astype(np.int64))[ok])
		np.maximum.at(cov, idx_all[-1], w[ok])
		for lst, v in zip(v_all, vals):
			lst.append(np.broadcast_to(v[m][:, None], ok.shape)[ok])
	return cov, np.concatenate(idx_all), [np.concatenate(l) for l in v_all]


def life_of(b, L, V):
	"""duree de vie d'une branche (s) : L +/- V, tiree de l'alea de la branche (meme formule dans les shaders)"""
	h = (b * 7.31 + 0.17) % 1.0
	return L * (1.0 + V * (2.0 * h - 1.0))


class Sim:
	"""Croissance CONTINUE : la simulation avance avec le temps de l'installation.
	Chaque branche a une duree de vie : elle se retracte (de la base vers la pointe) et
	libere la place, ou de nouvelles branches repoussent. Le reseau ne s'arrete jamais.

	nets : liste de dicts {id, x, y (px ou None = aleatoire), speed (px/s), delay (s),
	       branch_prob, branch_angle (rad), wobble, outward, init_branches, weight, human}
	p    : dict de parametres (voir control.params)"""

	def __init__(self, W, H, seed, nets, p):
		self.W, self.H = W, H
		self.rng = random.Random(int(seed))
		self.p = dict(p)
		self.cell = max(2.0, float(p['spacing']))
		self.gw, self.gh = int(W / self.cell) + 1, int(H / self.cell) + 1
		self.t = 0.0
		self.nets = {n['id']: dict(n) for n in nets}
		self.overlay = p['mode'] == 'overlay'
		self.grids = {}
		shared = np.full((self.gh, self.gw), -1, dtype=np.int64)
		for k in list(self.nets) + [HUMAN]:
			self.grids[k] = np.full((self.gh, self.gw), -1, dtype=np.int64) if self.overlay else shared
		self.px, self.py, self.par, self.dist, self.birth, self.bid, self.nid, self.fc = ([] for _ in range(8))
		self.byk = {k: [] for k in list(self.nets) + [HUMAN]}
		self.tips = {k: [] for k in self.byk}
		self.acc = {k: 0.0 for k in self.byk}
		self.roots = {}
		self.started = set()
		self.pending = []           # segments a dessiner (i, j, pont)
		self.lay = [np.zeros((W * H, 4), np.float32), np.zeros((W * H, 4), np.float32)]
		self.set_z()
		self.persons = {}           # id -> (x, y px, derniere graine)
		self.anc_depth = int(math.ceil(self.cell / float(p['step']))) + 2

	# ---------------------------------------------------------------- outils
	def set_z(self):
		"""ordre des calques : en superposition, le poids le plus fort passe au-dessus"""
		z = np.zeros(8, np.float64)
		for k, n in self.nets.items():
			z[k] = float(n['weight']) if self.overlay else 0.0
		z[HUMAN] = float(self.p['human']['weight']) + (0.0 if self.overlay else 1.0)
		self.zarr = z

	def life(self, i):
		return life_of(self.bid[i], self.p['life'], self.p['lifevar'])

	def alive(self, i):
		return self.t < self.birth[i] + self.life(i)

	def net(self, k):
		return self.nets.get(k) if k != HUMAN else self.p['human']

	def speed(self, k):
		n = self.net(k)
		s = max(float(n['speed']), 1.0)
		if self.overlay:            # superposition : le poids regle la vitesse
			s *= 0.25 + 1.5 * float(n['weight'])
		return s

	def _add(self, k, x, y, par, d, b, f):
		i = len(self.px)
		self.px.append(x); self.py.append(y); self.par.append(par); self.dist.append(d)
		self.birth.append(self.t); self.bid.append(b); self.nid.append(k); self.fc.append(f)
		self.byk[k].append(i)
		self.grids[k][int(y / self.cell), int(x / self.cell)] = i
		return i

	def new_root(self, k, x=None, y=None):
		n = self.net(k)
		if x is None:
			x, y = random_point(self.rng, self.W, self.H, 0.02)
		x, y = snap_point(min(max(x, 2), self.W - 3), min(max(y, 2), self.H - 3), self.W, self.H)
		i = self._add(k, x, y, -1, 0.0, self.rng.random(), face_of(x, y, self.W, self.H))
		self.roots[k] = (x, y)
		a0 = self.rng.random() * math.tau
		ib = max(1, int(n['init_branches']))
		for j in range(ib):
			self.tips[k].append([i, a0 + j * math.tau / ib + self.rng.gauss(0, 0.2), self.rng.random()])
		return i

	def ancestors(self, i):
		s = set(); j = i
		for _ in range(self.anc_depth):
			if j < 0:
				break
			s.add(j); j = self.par[j]
		return s

	def try_step(self, i, ang, k):
		W, H, step = self.W, self.H, float(self.p['step'])
		x = self.px[i] + step * math.cos(ang)
		y = self.py[i] + step * math.sin(ang)
		rot = 0.0
		if x < 1 or y < 1 or x > W - 2 or y > H - 2:
			return 'out'
		f = face_of(x, y, W, H)
		if f < 0:
			w = wrap(x, y, self.fc[i], W, H)
			if w is None:
				return 'out'
			x, y, rot = w
			if x < 1 or y < 1 or x > W - 2 or y > H - 2:
				return 'out'
			f = face_of(x, y, W, H)
		cx, cy = int(x / self.cell), int(y / self.cell)
		o = int(self.grids[k][cy, cx])
		if o >= 0 and self.alive(o) and o not in self.ancestors(i):
			# le reseau humain (mode eat) ne s'arrete pas sur les autres reseaux : il passe et les colonise
			if not (k == HUMAN and not self.overlay and self.nid[o] != HUMAN):
				return o
		return (x, y, cx, cy, f, rot)

	def respawn(self, k):
		"""relance des pointes depuis des noeuds vivants du reseau (ou une nouvelle racine)"""
		lst = self.byk[k]
		n = len(lst)
		for _ in range(6):
			if not n:
				break
			# de preference depuis les noeuds recents : les branches s'allongent au front de croissance
			# au lieu de produire des petits fragments au milieu des zones deja pleines
			i = lst[n - 1 - int(n * (self.rng.random() ** 3) * 0.6)]
			if self.alive(i):
				self.tips[k].append([i, self.rng.random() * math.tau, self.rng.random()])
				return True
		return False

	# ---------------------------------------------------------------- croissance
	def advance(self, t_target):
		step = float(self.p['step'])
		ks = [k for k in self.nets] + ([HUMAN] if (self.persons or self.tips[HUMAN]) else [])
		if not ks:
			self.t = t_target
			return
		vmax = max(self.speed(k) for k in ks)
		dt = step / vmax
		rng = self.rng
		while self.t < t_target:
			self.t += dt
			for k in ks:
				n = self.net(k)
				if k == HUMAN:
					self._human_tick(dt)
				else:
					if self.t < float(n['delay']):
						continue
					if k not in self.started:
						self.started.add(k)
						self.new_root(k, n.get('x'), n.get('y'))
					# densite : on relance des pointes depuis les branches vivantes (les nouvelles remplacent les anciennes)
					miss = int(self.p['density']) - len(self.tips[k])
					ok = True
					for _ in range(min(miss, 3)):
						ok = self.respawn(k) and ok
					if miss > 0 and not ok and not any(self.alive(i) for i in self.byk[k][-50:]) and rng.random() < dt * 0.5:
						self.new_root(k)
				tips = self.tips[k]
				if not tips:
					continue
				self.acc[k] += self.speed(k) * dt / step
				while self.acc[k] >= 1.0 and self.tips[k]:
					self.acc[k] -= 1.0
					self._grow_once(k, n)

	def _human_tick(self, dt):
		"""reseau humain : une racine a la position de chaque visiteur, relancee s'il bouge"""
		n = self.p['human']
		for pid, (x, y, last) in list(self.persons.items()):
			if last is None or self.t - last > float(n['reseed']):
				self.new_root(HUMAN, x, y)
				self.persons[pid] = (x, y, self.t)
		if self.persons:
			for _ in range(min(int(self.p['density']) - len(self.tips[HUMAN]), 3)):
				self.respawn(HUMAN)

	def _grow_once(self, k, n):
		rng = self.rng
		new_tips = []
		wob, outw = float(n['wobble']), float(n['outward'])
		rx, ry = self.roots.get(k, (self.W * 0.5, self.H * 0.5))
		for i, ang, b in self.tips[k]:
			if not self.alive(i):
				continue                      # la base de la pointe est morte : la pointe s'arrete
			ang += rng.gauss(0, wob)
			if outw > 0:
				oa = math.atan2(self.py[i] - ry, self.px[i] - rx)
				ang += ((oa - ang + math.pi) % math.tau - math.pi) * outw
			res = self.try_step(i, ang, k)
			if not isinstance(res, tuple):
				alt = ang + (wob * 2 + 0.3) * (1 if rng.random() < 0.5 else -1)
				res2 = self.try_step(i, alt, k)
				if isinstance(res2, tuple):
					res = res2; ang = alt
			if not isinstance(res, tuple):
				if res != 'out' and self.nid[res] != k and rng.random() < float(self.p['bridge_prob']):
					self.pending.append((i, res, k, True))     # point de contact entre reseaux
				continue
			x, y, cx, cy, f, rot = res
			ang += rot
			j = self._add(k, x, y, i, self.dist[i] + float(self.p['step']), b, f)
			self.pending.append((i, j, k, False))
			new_tips.append([j, ang, b])
			if rng.random() < float(n['branch_prob']):
				sgn = 1 if rng.random() < 0.5 else -1
				ba = ang + sgn * float(n['branch_angle']) * (0.6 + 0.8 * rng.random())
				new_tips.append([j, ba, rng.random()])
				new_tips[-2][1] -= sgn * float(n['branch_angle']) * 0.25
		mt = int(self.p['max_tips'])
		if len(new_tips) > mt:
			rng.shuffle(new_tips)
			new_tips = new_tips[:mt]
		self.tips[k] = new_tips

	# ---------------------------------------------------------------- dessin
	# Deux calques envoyes tels quels au GPU (pas de recomposition) :
	#   R = mort (s), G = couverture, B = id + alea*0.9 (point de contact : id + 0.95), A = naissance (s)
	# Calque 0 = reseau du dessus ; calque 1 = reseau en dessous (visible quand celui du dessus meurt).
	def layers(self):
		return [l.reshape(self.H, self.W, 4) for l in self.lay]

	def stamp(self):
		"""dessine les nouveaux segments dans les calques"""
		if not self.pending:
			return
		W, H = self.W, self.H
		pend = self.pending
		self.pending = []
		px, py = np.array(self.px, np.float32), np.array(self.py, np.float32)
		dist, birth = np.array(self.dist, np.float32), np.array(self.birth, np.float32)
		bid = np.array(self.bid, np.float32)
		P = np.array([(a, b, k, br) for a, b, k, br in pend], np.int64)
		a_i, b_i, own, isbr = P[:, 0], P[:, 1], P[:, 2], P[:, 3].astype(bool)
		lim = 2.5 * max(float(self.p['step']), self.cell)
		ok = np.hypot(px[b_i] - px[a_i], py[b_i] - py[a_i]) < lim
		a_i, b_i, own, isbr = a_i[ok], b_i[ok], own[ok], isbr[ok]
		if not len(a_i):
			return
		tmin, tmax, tsc = float(self.p['thick_min']), float(self.p['thick_max']), max(float(self.p['thick_scale']), 1.0)
		r0 = np.where(isbr, float(self.p['bridge_thick']), tmin + (tmax - tmin) * np.exp(-dist[a_i] / tsc))
		r1 = np.where(isbr, float(self.p['bridge_thick']), tmin + (tmax - tmin) * np.exp(-dist[b_i] / tsc))
		tb1 = np.where(isbr, self.t, birth[b_i])
		L, V = float(self.p['life']), float(self.p['lifevar'])
		bb = bid[b_i]
		life = life_of(bb, L, V)
		code = np.where(isbr, own + 0.95, own + bb * 0.9).astype(np.float32)
		k = 6
		tt = np.linspace(0.0, 1.0, k, dtype=np.float32)[None, :]
		lerp = lambda u, v: (u[:, None] * (1 - tt) + v[:, None] * tt).ravel()
		X = lerp(px[a_i], px[b_i]); Y = lerp(py[a_i], py[b_i])
		R = lerp(r0, r1); TB = lerp(birth[a_i], tb1)
		TD = TB + np.repeat(np.where(isbr, life_of(np.full(len(bb), 0.5, np.float32), L, V) * 0.5, life), k)
		CODE = np.repeat(code, k)
		cov, idx, (cv, tb, td) = _stamp(W, H, X, Y, R, [CODE, TB, TD])
		if not len(idx):
			return
		# un seul passage par pixel : on garde la premiere naissance, couverture max
		w = cov[idx]
		order = np.lexsort((tb, idx))
		idx, cv, tb, td, w = idx[order], cv[order], tb[order], td[order], w[order]
		first = np.ones(len(idx), bool)
		first[1:] = idx[1:] != idx[:-1]
		idx, cv, tb, td, w = idx[first], cv[first], tb[first], td[first], w[first]
		self._write(idx, cv, tb, td, w)

	def _write(self, idx, cv, tb, td, w):
		t = self.t
		L0, L1 = self.lay
		zt = self.zarr
		kn = np.floor(cv).astype(np.int64)
		zn = zt[kn]
		r0 = L0[idx]
		k0 = np.floor(r0[:, 2]).astype(np.int64)
		a0 = (r0[:, 1] > 0) & (r0[:, 0] > t)
		same0 = a0 & (k0 == kn)
		top = ~a0 | (~same0 & (zn > zt[k0]))
		# l'ancien calque du dessus (vivant, autre reseau) descend d'un cran
		down = top & a0
		if down.any():
			r1 = L1[idx[down]]
			a1 = (r1[:, 1] > 0) & (r1[:, 0] > t)
			k1 = np.floor(r1[:, 2]).astype(np.int64)
			mv = ~a1 | (zt[k0[down]] >= zt[k1])
			L1[idx[down][mv]] = r0[down][mv]
		newrow = np.stack([td, w, cv, tb], 1).astype(np.float32)
		L0[idx[top]] = newrow[top]
		if same0.any():
			L0[idx[same0], 1] = np.maximum(r0[same0, 1], w[same0])
		rest = ~top & ~same0
		if rest.any():
			ir = idx[rest]
			r1 = L1[ir]
			a1 = (r1[:, 1] > 0) & (r1[:, 0] > t)
			k1 = np.floor(r1[:, 2]).astype(np.int64)
			same1 = a1 & (k1 == kn[rest])
			put = ~a1 | (~same1 & (zn[rest] > zt[k1]))
			L1[ir[put]] = newrow[rest][put]
			if same1.any():
				L1[ir[same1], 1] = np.maximum(r1[same1, 1], w[rest][same1])

	def compact(self):
		"""oublie les noeuds morts depuis longtemps (memoire bornee)"""
		n = len(self.px)
		if n < int(self.p.get('max_nodes', 60000)):
			return
		keep = [i for i in range(n) if self.t < self.birth[i] + self.life(i) + 2.0]
		remap = {o: j for j, o in enumerate(keep)}
		for name in ('px', 'py', 'dist', 'birth', 'bid', 'nid', 'fc'):
			arr = getattr(self, name)
			setattr(self, name, [arr[i] for i in keep])
		self.par = [remap.get(self.par[i], -1) for i in keep]
		rm = np.full(n + 1, -1, np.int64)
		for o, j in remap.items():
			rm[o] = j
		seen = set()
		for k, g in self.grids.items():
			if id(g) in seen:
				continue
			seen.add(id(g))
			g[:] = rm[g]
		self.byk = {k: [remap[i] for i in v if i in remap] for k, v in self.byk.items()}
		self.tips = {k: [[remap[i], a, b] for i, a, b in v if i in remap] for k, v in self.tips.items()}
		self.pending = [(remap[a], remap[b], k, br) for a, b, k, br in self.pending if a in remap and b in remap]
