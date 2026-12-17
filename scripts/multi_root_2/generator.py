# multi_root_2 / generator
# Meme principe que root_generator (croissance de racines avec embranchements et
# evitement de collision), mais la croissance est CONTRAINTE par des formes :
#   - riviere : les racines restent dans le lit et suivent le courant (lignes paralleles, tresses)
#   - ilots   : les racines restent dans l'ilot et suivent ses courbes de niveau (anneaux concentriques)
#   - arbres  : un tronc monte puis se ramifie en eventail dans le houppier
# Chaque forme = une region (masque) + un champ de direction + ses propres points de depart.
# Sortie (texture float) :
#   R = temps d'arrivee (distance le long du reseau depuis le point de depart de la forme, px)
#   G = couverture (antialiasing)
#   B = type de forme + alea par branche : floor(B) = 0 riviere, 1 ilot, 2 arbre ; fract(B) = alea
#   A = epaisseur normalisee
import math
import random
import numpy as np

RIVER, ISLAND, TREE = 0, 1, 2


# ------------------------------------------------------------------ outils
def _noise1(rng, n=6):
	"""petite fonction periodique lisse (somme de sinus) pour onduler les contours"""
	terms = [(rng.uniform(0.5, 1.0) / (k + 1), k + 1, rng.random() * math.tau) for k in range(n)]
	def f(t):
		return sum(a * math.sin(k * t + p) for a, k, p in terms)
	return f


def _river_path(rng, W, H, meander):
	"""ligne centrale d'une riviere qui traverse l'ecran d'un bord a l'autre"""
	side = rng.randrange(4)
	edge = lambda s, u: [(u * W, -0.05 * H), (W * 1.05, u * H), (u * W, H * 1.05), (-0.05 * W, u * H)][s]
	a = edge(side, rng.uniform(0.15, 0.85))
	b = edge((side + rng.choice([1, 2, 2, 2, 3])) % 4, rng.uniform(0.15, 0.85))
	ax, ay = a; bx, by = b
	L = math.hypot(bx - ax, by - ay)
	nx, ny = -(by - ay) / L, (bx - ax) / L
	f = _noise1(rng, 4)
	pts = []
	for i in range(240):
		t = i / 239.0
		off = meander * min(W, H) * 0.16 * f(t * math.pi * 2.0) * math.sin(math.pi * t) ** 0.5
		pts.append((ax + (bx - ax) * t + nx * off, ay + (by - ay) * t + ny * off))
	return np.array(pts, np.float32)


def _dist_to_path(gx, gy, path):
	"""distance de chaque cellule a la polyligne + abscisse curviligne"""
	d = np.full(gx.shape, np.inf, np.float32)
	s = np.zeros(gx.shape, np.float32)
	seg = np.hypot(np.diff(path[:, 0]), np.diff(path[:, 1]))
	cum = np.concatenate([[0], np.cumsum(seg)])
	for i in range(len(path) - 1):
		x0, y0 = path[i]; x1, y1 = path[i + 1]
		vx, vy = x1 - x0, y1 - y0
		ll = vx * vx + vy * vy + 1e-9
		t = np.clip(((gx - x0) * vx + (gy - y0) * vy) / ll, 0, 1)
		dd = np.hypot(gx - (x0 + t * vx), gy - (y0 + t * vy))
		m = dd < d
		d[m] = dd[m]; s[m] = cum[i] + t[m] * seg[i]
	return d, s


# ------------------------------------------------------------------ formes
def build_shapes(W, H, cell, seed, mode, n_rivers=1, river_width=0.09, meander=1.0,
                 n_islands=7, island_size=0.16, n_trees=4, tree_size=0.72):
	"""Retourne les champs sur la grille de collision :
	   region (int, -1 = vide), ang (direction preferee), kind (0 = suivre la ligne, 1 = suivre le sens),
	   et la liste des points de depart [(x, y, region, angle)]."""
	rng = random.Random(int(seed) * 31 + 7)
	gw, gh = int(W / cell) + 1, int(H / cell) + 1
	gx, gy = np.meshgrid((np.arange(gw) + 0.5) * cell, (np.arange(gh) + 0.5) * cell)
	region = np.full((gh, gw), -1, np.int32)
	ang = np.zeros((gh, gw), np.float32)
	line = np.ones((gh, gw), bool)          # True : champ de lignes (sens indifferent)
	rtype = []                              # type de chaque region
	starts = []
	S = min(W, H)
	use_r = mode in ('paysage', 'riviere')
	use_i = mode in ('paysage', 'ilots')
	use_t = mode in ('arbres', 'foret')

	# --- rivieres
	water = np.zeros((gh, gw), bool)
	if use_r:
		for k in range(int(n_rivers)):
			path = _river_path(rng, W, H, meander)
			d, s = _dist_to_path(gx, gy, path)
			wv = _noise1(rng, 3)
			wid = river_width * S * (1.0 + 0.3 * np.vectorize(lambda u: wv(u * 0.01))(s)).astype(np.float32)
			m = (d < wid) & (region < 0)
			rid = len(rtype); rtype.append(RIVER)
			region[m] = rid
			water |= d < wid * 1.25
			# direction = tangente de la ligne centrale (gradient de l'abscisse)
			sy_, sx_ = np.gradient(s)
			ang[m] = np.arctan2(sy_, sx_)[m]
			line[m] = False                 # l'eau coule dans un sens
			# sources : en amont, reparties sur la largeur
			x0, y0 = path[2]; x1, y1 = path[6]
			a0 = math.atan2(y1 - y0, x1 - x0)
			for j in range(5):
				o = (j - 2) / 2.5 * river_width * S * 0.7
				sx = min(max(x0 - math.sin(a0) * o, 2), W - 3)
				sy = min(max(y0 + math.cos(a0) * o, 2), H - 3)
				starts.append((sx, sy, rid, a0))

	# --- ilots : contours ondules, ils evitent l'eau
	if use_i:
		placed = []
		tries = 0
		while len(placed) < int(n_islands) and tries < 400:
			tries += 1
			R = island_size * S * rng.uniform(0.6, 1.3)
			cx = rng.uniform(R * 0.6, W - R * 0.6); cy = rng.uniform(R * 0.6, H - R * 0.6)
			if any(math.hypot(cx - px, cy - py) < (R + pr) * 0.85 for px, py, pr in placed):
				continue
			f = _noise1(rng, 5)
			th = np.arctan2(gy - cy, gx - cx)
			rr = R * (1.0 + 0.22 * np.vectorize(f)(th)).astype(np.float32)
			phi = np.hypot(gx - cx, gy - cy) / rr        # 1 = cote
			full = phi < 1.0
			m = full & (region < 0) & ~water
			if m.sum() < 12 or m.sum() < 0.97 * full.sum():
				continue                                 # un ilot reste entier : il ne touche pas l'eau
			placed.append((cx, cy, R))
			rid = len(rtype); rtype.append(ISLAND)
			region[m] = rid
			py_, px_ = np.gradient(phi)
			ang[m] = (np.arctan2(py_, px_) + math.pi / 2)[m]   # le long des courbes de niveau
			# depart : sur la cote, la ou l'ilot existe vraiment
			ys, xs = np.nonzero(m & (phi > 0.8))
			if len(xs) == 0:
				ys, xs = np.nonzero(m)
			k = rng.randrange(len(xs))
			starts.append((float(gx[ys[k], xs[k]]), float(gy[ys[k], xs[k]]), rid, float(ang[ys[k], xs[k]])))

	# --- arbres : tronc vertical puis houppier en eventail (y croissant = vers le haut)
	if use_t:
		n = 1 if mode == 'arbres' else int(n_trees)
		for k in range(n):
			sc = tree_size * (1.3 if n == 1 else rng.uniform(0.55, 1.0))
			bx = W * ((k + 0.5) / n + rng.uniform(-0.15, 0.15) / n)
			hgt = H * 0.95 * sc
			crown_y = hgt * rng.uniform(0.3, 0.42)       # hauteur ou le tronc se divise
			cr = hgt * 0.42                              # rayon du houppier
			ccx, ccy = bx, crown_y + cr * 0.75
			f = _noise1(rng, 5)
			th = np.arctan2(gy - ccy, gx - ccx)
			rr = cr * (1.0 + 0.18 * np.vectorize(f)(th)).astype(np.float32)
			crown = (np.hypot((gx - ccx) / 1.05, gy - ccy) < rr) & (gy > crown_y * 0.8)
			trunk = (np.abs(gx - bx) < max(cell * 3, cr * 0.09)) & (gy < crown_y + cell * 2)
			m = (crown | trunk) & (region < 0)
			rid = len(rtype); rtype.append(TREE)
			region[m] = rid
			# direction : en eventail depuis un point sous le houppier
			fy = crown_y - cr * 0.5
			a = np.arctan2(gy - fy, (gx - bx) * 1.2)
			a = np.where(gy < crown_y, math.pi / 2, a)
			ang[m] = a[m]
			line[m] = False
			starts.append((bx, 2.0, rid, math.pi / 2))
	return region, ang, line, rtype, starts


# ------------------------------------------------------------------ croissance
def grow(W, H, seed, mode='paysage', step=4.0, spacing=6.0, wobble=0.2, guide=0.6,
         branch_prob=0.06, branch_angle=0.6, init_branches=3, max_tips=500, max_nodes=30000,
         coverage=0.7, respawn=True, shapes=None):
	rng = random.Random(int(seed))
	cell = max(2.0, float(spacing))
	region, fang, fline, rtype, starts = shapes
	gh, gw = region.shape
	grid = np.full((gh, gw), -1, dtype=np.int64)
	area = max(1, int((region >= 0).sum()))
	occ_target = coverage * area
	anc_depth = int(math.ceil(cell / step)) + 2

	px, py, par, dist, bid, reg = [], [], [], [], [], []
	tips = []
	occupied = 0
	roots = []
	for (sx, sy, rid, a0) in starts:
		cx, cy = min(int(sx / cell), gw - 1), min(int(sy / cell), gh - 1)
		if grid[cy, cx] >= 0:
			continue
		n = len(px)
		px.append(sx); py.append(sy); par.append(-1); dist.append(0.0)
		bid.append(rng.random()); reg.append(rid)
		grid[cy, cx] = n; occupied += 1
		roots.append((sx, sy, rid))
		k_n = 1 if rtype[rid] == TREE else int(init_branches)
		for k in range(k_n):
			da = 0.0 if k_n == 1 else (k / (k_n - 1) - 0.5) * 1.2
			if rtype[rid] == ISLAND and k % 2 == 1:
				da = math.pi                         # autour de l'ilot dans les deux sens
			tips.append([n, a0 + da + rng.gauss(0, 0.1), rng.random()])

	def ancestors(i):
		s = set(); j = i
		for _ in range(anc_depth):
			if j < 0:
				break
			s.add(j); j = par[j]
		return s

	def try_step(i, a):
		x = px[i] + step * math.cos(a); y = py[i] + step * math.sin(a)
		if x < 1 or y < 1 or x > W - 2 or y > H - 2:
			return None
		cx, cy = int(x / cell), int(y / cell)
		if region[cy, cx] != reg[i]:             # la forme contraint la croissance
			return None
		o = grid[cy, cx]
		if o >= 0 and o not in ancestors(i):
			return None
		return x, y, cx, cy, o

	fails = 0
	while len(px) < max_nodes:
		if not tips:
			if not respawn or occupied >= occ_target or fails > 600 or not px:
				break
			i = rng.randrange(len(px))
			cx, cy = int(px[i] / cell), int(py[i] / cell)
			a = float(fang[cy, cx])
			# relance : perpendiculaire au champ (nouvelle ligne / nouvel anneau / nouvelle branche)
			a += (math.pi / 2 if rng.random() < 0.5 else -math.pi / 2) * (0.6 if rtype[reg[i]] == TREE else 1.0)
			tips.append([i, a, rng.random()])
			fails += 1
		new_tips = []
		for i, a, b in tips:
			t = rtype[reg[i]]
			cx, cy = int(px[i] / cell), int(py[i] / cell)
			fa = float(fang[cy, cx])
			d = (fa - a + math.pi) % math.tau - math.pi
			if fline[cy, cx] and abs(d) > math.pi / 2:  # champ de lignes : sens le plus proche
				d = d - math.copysign(math.pi, d)
			a += d * guide + rng.gauss(0, wobble)
			res = try_step(i, a)
			if res is None:
				for alt in (a + 0.5, a - 0.5, a + 1.0, a - 1.0):
					res = try_step(i, alt)
					if res is not None:
						a = alt
						break
				if res is None:
					continue
			x, y, cx, cy, o = res
			n = len(px)
			px.append(x); py.append(y); par.append(i); dist.append(dist[i] + step)
			bid.append(b); reg.append(reg[i])
			if o < 0:
				occupied += 1; fails = 0
			grid[cy, cx] = n
			new_tips.append([n, a, b])
			bp = branch_prob * (2.2 if (t == TREE and fang[cy, cx] != math.pi / 2) else 1.0)
			if rng.random() < bp and len(new_tips) < max_tips:
				sgn = 1 if rng.random() < 0.5 else -1
				ba = a + sgn * branch_angle * (0.6 + 0.8 * rng.random())
				new_tips.append([n, ba, rng.random()])
			if len(px) >= max_nodes:
				break
		if len(new_tips) > max_tips:
			rng.shuffle(new_tips)
			new_tips = new_tips[:int(max_tips)]
		tips = new_tips

	px = np.array(px, np.float32); py = np.array(py, np.float32)
	par = np.array(par, np.int64); dist = np.array(dist, np.float32)
	kind = np.array([rtype[r] for r in reg], np.float32)
	bid = np.array(bid, np.float32) * 0.98 + kind      # floor = type de forme
	desc = np.ones(len(px), np.float32)
	for i in range(len(px) - 1, -1, -1):
		if par[i] >= 0:
			desc[par[i]] += desc[i]
	# epaisseur relative a chaque forme (sinon la riviere ecrase les petits ilots)
	top = np.arange(len(px))
	for _ in range(64):
		pp = par[top]
		m = pp >= 0
		if not m.any():
			break
		top[m] = pp[m]
	desc = desc / np.maximum(desc[top], 1.0)
	return px, py, par, dist, bid, desc, roots


def rasterize(W, H, px, py, par, dist, bid, desc, thick_min=0.6, thick_max=5.0, thick_pow=0.45):
	n = len(px)
	dn = (desc / max(desc.max(), 1.0)) ** thick_pow
	rad = thick_min + (thick_max - thick_min) * dn
	child = np.nonzero(par >= 0)[0]
	p = par[child]
	k = 6
	t = np.linspace(0.0, 1.0, k, dtype=np.float32)[None, :]
	X = (px[p][:, None] * (1 - t) + px[child][:, None] * t).ravel()
	Y = (py[p][:, None] * (1 - t) + py[child][:, None] * t).ravel()
	D = (dist[p][:, None] * (1 - t) + dist[child][:, None] * t).ravel()
	R = (rad[p][:, None] * (1 - t) + rad[child][:, None] * t).ravel()
	B = np.repeat(bid[child], k)
	T = (dn[p][:, None] * (1 - t) + dn[child][:, None] * t).ravel()

	img = np.zeros((H, W, 4), np.float32)
	arr = np.full(H * W, np.inf, np.float32)
	cov = np.zeros(H * W, np.float32)
	bb = np.zeros(H * W, np.float32)
	tt = np.zeros(H * W, np.float32)
	ri = np.ceil(R + 0.5).astype(np.int32)
	idx_all, d_all, b_all, t_all = [], [], [], []
	for r in np.unique(ri):
		m = ri == r
		ox, oy = np.meshgrid(np.arange(-r, r + 1), np.arange(-r, r + 1))
		ox = ox.ravel(); oy = oy.ravel()
		cx = np.floor(X[m])[:, None] + ox[None, :]
		cy = np.floor(Y[m])[:, None] + oy[None, :]
		dd = np.hypot(cx + 0.5 - X[m][:, None], cy + 0.5 - Y[m][:, None])
		w = np.clip(R[m][:, None] + 0.5 - dd, 0.0, 1.0)
		ok = (w > 0) & (cx >= 0) & (cy >= 0) & (cx < W) & (cy < H)
		idx = (cy.astype(np.int64) * W + cx.astype(np.int64))[ok]
		np.maximum.at(cov, idx, w[ok])
		shape = ok.shape
		idx_all.append(idx)
		d_all.append(np.broadcast_to(D[m][:, None], shape)[ok])
		b_all.append(np.broadcast_to(B[m][:, None], shape)[ok])
		t_all.append(np.broadcast_to(T[m][:, None], shape)[ok])
	idx = np.concatenate(idx_all); dv = np.concatenate(d_all)
	bv = np.concatenate(b_all); tv = np.concatenate(t_all)
	order = np.argsort(-dv, kind='stable')  # le plus petit temps d'arrivee ecrit en dernier
	idx = idx[order]
	arr[idx] = dv[order]; bb[idx] = bv[order]; tt[idx] = tv[order]
	arr[~np.isfinite(arr)] = 1e9
	img[..., 0] = arr.reshape(H, W)
	img[..., 1] = cov.reshape(H, W)
	img[..., 2] = bb.reshape(H, W)
	img[..., 3] = tt.reshape(H, W)
	return img, float(dist.max())
