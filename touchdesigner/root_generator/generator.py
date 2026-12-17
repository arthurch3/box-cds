# root_generator / generator
# Generation du reseau (croissance par marche aleatoire avec embranchements
# et evitement de collision) puis rasterisation en texture float :
#   R = temps d'arrivee (distance le long du reseau depuis la racine, en px)
#   G = couverture (antialiasing)
#   B = valeur aleatoire par branche (variations lumineuses)
#   A = epaisseur normalisee (0 = fine, 1 = tronc)
import math
import random
import numpy as np


def grow(W, H, seed, sx, sy, step=6.0, spacing=7.0, wobble=0.25,
         branch_prob=0.06, branch_angle=0.6, outward=0.05, init_branches=4,
         max_tips=400, max_nodes=30000, coverage=0.55, respawn=True):
	rng = random.Random(int(seed))
	cell = max(2.0, float(spacing))
	gw, gh = int(W / cell) + 1, int(H / cell) + 1
	grid = np.full((gh, gw), -1, dtype=np.int64)
	occ_target = coverage * gw * gh

	px, py, par, dist, bid = [sx], [sy], [-1], [0.0], [rng.random()]
	gx, gy = int(sx / cell), int(sy / cell)
	grid[min(gy, gh - 1), min(gx, gw - 1)] = 0
	occupied = 1
	anc_depth = int(math.ceil(cell / step)) + 2

	tips = []
	a0 = rng.random() * math.tau
	for k in range(int(init_branches)):
		tips.append([0, a0 + k * math.tau / init_branches + rng.gauss(0, 0.2), rng.random()])

	def ancestors(i):
		s = set()
		j = i
		for _ in range(anc_depth):
			if j < 0:
				break
			s.add(j)
			j = par[j]
		return s

	def try_step(i, ang):
		x = px[i] + step * math.cos(ang)
		y = py[i] + step * math.sin(ang)
		if x < 1 or y < 1 or x > W - 2 or y > H - 2:
			return None
		cx, cy = int(x / cell), int(y / cell)
		o = grid[cy, cx]
		if o >= 0 and o not in ancestors(i):
			return None
		return x, y, cx, cy, o

	fails = 0
	while len(px) < max_nodes:
		if not tips:
			if not respawn or occupied >= occ_target or fails > 400:
				break
			# relance une branche depuis un noeud existant pour couvrir le plan
			i = rng.randrange(len(px))
			tips.append([i, rng.random() * math.tau, rng.random()])
			fails += 1
		new_tips = []
		for i, ang, b in tips:
			# derive aleatoire + leger biais vers l'exterieur (depuis la racine)
			ang += rng.gauss(0, wobble)
			if outward > 0:
				oa = math.atan2(py[i] - sy, px[i] - sx)
				d = (oa - ang + math.pi) % math.tau - math.pi
				ang += d * outward
			res = try_step(i, ang)
			if res is None:
				alt = ang + (wobble * 2 + 0.3) * (1 if rng.random() < 0.5 else -1)
				res = try_step(i, alt)
				if res is None:
					continue
				ang = alt
			x, y, cx, cy, o = res
			n = len(px)
			px.append(x); py.append(y); par.append(i)
			dist.append(dist[i] + step); bid.append(b)
			if o < 0:
				occupied += 1
				fails = 0
			grid[cy, cx] = n
			new_tips.append([n, ang, b])
			if rng.random() < branch_prob and len(new_tips) < max_tips:
				sgn = 1 if rng.random() < 0.5 else -1
				ba = ang + sgn * branch_angle * (0.6 + 0.8 * rng.random())
				new_tips.append([n, ba, rng.random()])
				new_tips[-2][1] -= sgn * branch_angle * 0.25
			if len(px) >= max_nodes:
				break
		if len(new_tips) > max_tips:
			rng.shuffle(new_tips)
			new_tips = new_tips[:int(max_tips)]
		tips = new_tips

	px = np.array(px, np.float32); py = np.array(py, np.float32)
	par = np.array(par, np.int64); dist = np.array(dist, np.float32)
	bid = np.array(bid, np.float32)
	# nombre de descendants -> epaisseur (troncs epais pres de la racine)
	desc = np.ones(len(px), np.float32)
	for i in range(len(px) - 1, 0, -1):
		desc[par[i]] += desc[i]
	return px, py, par, dist, bid, desc


def rasterize(W, H, px, py, par, dist, bid, desc, thick_min=0.6, thick_max=5.0, thick_pow=0.45):
	n = len(px)
	dn = (desc / max(desc.max(), 1.0)) ** thick_pow
	rad = thick_min + (thick_max - thick_min) * dn
	child = np.arange(1, n)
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
