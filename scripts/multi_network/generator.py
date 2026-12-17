# multi_network / generator
# Croissance simultanee de plusieurs reseaux (terre, eau, feu, air) sur une grille
# d'occupation commune. Quand une pointe rencontre un autre reseau, elle s'y connecte
# (pont / point de contact) : c'est par ces connexions que la colonisation passe.
#
# Texture produite (float32) :
#   R = distance le long du reseau depuis sa racine (px)
#   G = couverture (antialiasing)
#   B = id du reseau (1..4) + fraction = valeur aleatoire de branche (id + rnd*0.9)
#   A = epaisseur normalisee (0 = fine, 1 = tronc) ; les ponts valent -1
import math
import random
import numpy as np


def grow(W, H, seed, nets, step=4.0, spacing=6.0, max_nodes=30000, coverage=0.6,
         fill=True, bridge_prob=0.6, max_tips=600):
	"""nets : liste de dicts {id, x, y (px), speed, delay, branch_prob, branch_angle (rad),
	wobble, outward, init_branches}"""
	rng = random.Random(int(seed))
	cell = max(2.0, float(spacing))
	gw, gh = int(W / cell) + 1, int(H / cell) + 1
	grid = np.full((gh, gw), -1, dtype=np.int64)
	occ_target = coverage * gw * gh
	anc_depth = int(math.ceil(cell / step)) + 2

	px, py, par, dist, bid, nid = [], [], [], [], [], []
	tips = {}      # id reseau -> liste de [noeud, angle, rnd]
	acc = {}       # pas accumules (vitesse relative)
	roots = {}
	byid = {}
	occupied = 0
	for n in nets:
		k = n['id']
		byid[k] = n
		x = min(max(n['x'], 2), W - 3); y = min(max(n['y'], 2), H - 3)
		i = len(px)
		px.append(x); py.append(y); par.append(-1); dist.append(0.0)
		bid.append(rng.random()); nid.append(k)
		cx, cy = int(x / cell), int(y / cell)
		if grid[cy, cx] < 0:
			occupied += 1
		grid[cy, cx] = i
		roots[k] = (x, y)
		a0 = rng.random() * math.tau
		ib = max(1, int(n['init_branches']))
		tips[k] = [[i, a0 + j * math.tau / ib + rng.gauss(0, 0.2), rng.random()] for j in range(ib)]
		acc[k] = 0.0
	bridges = []   # (noeud pointe, noeud touche)

	def ancestors(i):
		s = set(); j = i
		for _ in range(anc_depth):
			if j < 0:
				break
			s.add(j); j = par[j]
		return s

	def try_step(i, ang):
		x = px[i] + step * math.cos(ang)
		y = py[i] + step * math.sin(ang)
		if x < 1 or y < 1 or x > W - 2 or y > H - 2:
			return 'out'
		cx, cy = int(x / cell), int(y / cell)
		o = int(grid[cy, cx])
		if o >= 0 and o not in ancestors(i):
			return o
		return (x, y, cx, cy, o)

	vmax = max(n['speed'] for n in nets) or 1.0
	t = 0.0
	dt = step / vmax                      # le reseau le plus rapide fait 1 pas par tour
	fails = 0
	while len(px) < max_nodes:
		t += dt
		if not any(tips.values()):
			if not fill or occupied >= occ_target or fails > 400 or not px:
				break
			i = rng.randrange(len(px))
			tips[nid[i]].append([i, rng.random() * math.tau, rng.random()])
			fails += 1
		for n in nets:
			k = n['id']
			if t < n['delay'] or not tips[k]:
				continue
			acc[k] += n['speed'] * dt / step
			while acc[k] >= 1.0 and tips[k]:
				acc[k] -= 1.0
				new_tips = []
				for i, ang, b in tips[k]:
					ang += rng.gauss(0, n['wobble'])
					if n['outward'] > 0:
						rx, ry = roots[k]
						oa = math.atan2(py[i] - ry, px[i] - rx)
						ang += ((oa - ang + math.pi) % math.tau - math.pi) * n['outward']
					res = try_step(i, ang)
					if not isinstance(res, tuple):
						alt = ang + (n['wobble'] * 2 + 0.3) * (1 if rng.random() < 0.5 else -1)
						res2 = try_step(i, alt)
						if isinstance(res2, tuple):
							res = res2; ang = alt
					if not isinstance(res, tuple):
						# rencontre d'un autre reseau -> connexion
						if res != 'out' and nid[res] != k and rng.random() < bridge_prob:
							bridges.append((i, res))
						continue
					x, y, cx, cy, o = res
					j = len(px)
					px.append(x); py.append(y); par.append(i)
					dist.append(dist[i] + step); bid.append(b); nid.append(k)
					if o < 0:
						occupied += 1
						fails = 0
					grid[cy, cx] = j
					new_tips.append([j, ang, b])
					if rng.random() < n['branch_prob']:
						sgn = 1 if rng.random() < 0.5 else -1
						ba = ang + sgn * n['branch_angle'] * (0.6 + 0.8 * rng.random())
						new_tips.append([j, ba, rng.random()])
						new_tips[-2][1] -= sgn * n['branch_angle'] * 0.25
					if len(px) >= max_nodes:
						break
				if len(new_tips) > max_tips:
					rng.shuffle(new_tips)
					new_tips = new_tips[:int(max_tips)]
				tips[k] = new_tips
				if len(px) >= max_nodes:
					break

	A = dict(px=np.array(px, np.float32), py=np.array(py, np.float32),
	         par=np.array(par, np.int64), dist=np.array(dist, np.float32),
	         bid=np.array(bid, np.float32), nid=np.array(nid, np.int32),
	         bridges=np.array(bridges, np.int64).reshape(-1, 2))
	desc = np.ones(len(px), np.float32)
	for i in range(len(px) - 1, -1, -1):
		if par[i] >= 0:
			desc[par[i]] += desc[i]
	A['desc'] = desc
	return A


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


def rasterize(W, H, A, speeds, delays, thick_min=0.5, thick_max=3.2, thick_pow=0.45, bridge_thick=0.7):
	"""speeds / delays : dict id -> valeur. Aux croisements, le pixel garde le reseau
	arrive en premier (delai + distance / vitesse)."""
	px, py, par, dist, bid, nid, desc = A['px'], A['py'], A['par'], A['dist'], A['bid'], A['nid'], A['desc']
	n = len(px)
	dn = np.zeros(n, np.float32)
	for k in np.unique(nid):
		m = nid == k
		dn[m] = (desc[m] / max(desc[m].max(), 1.0)) ** thick_pow
	rad = thick_min + (thick_max - thick_min) * dn
	k = 6
	t = np.linspace(0.0, 1.0, k, dtype=np.float32)[None, :]
	child = np.nonzero(par >= 0)[0]
	p = par[child]
	br = A['bridges']
	a_i = np.concatenate([p, br[:, 0]]); b_i = np.concatenate([child, br[:, 1]])
	isbr = np.concatenate([np.zeros(len(child), bool), np.ones(len(br), bool)])
	src = np.concatenate([child, br[:, 0]])
	own = nid[src]
	d0 = dist[a_i]
	d1 = np.where(isbr, dist[a_i] + np.hypot(px[b_i] - px[a_i], py[b_i] - py[a_i]), dist[b_i])
	r0 = np.where(isbr, bridge_thick, rad[a_i]); r1 = np.where(isbr, bridge_thick, rad[b_i])
	t0 = np.where(isbr, -1.0, dn[a_i]); t1 = np.where(isbr, -1.0, dn[b_i])
	rnd = np.where(isbr, 0.5, bid[src])
	lerp = lambda a, b: (a[:, None] * (1 - t) + b[:, None] * t).ravel()
	X = lerp(px[a_i], px[b_i]); Y = lerp(py[a_i], py[b_i])
	D = lerp(d0, d1); R = lerp(r0, r1); T = lerp(t0, t1)
	O = np.repeat(own, k)
	B = O.astype(np.float32) + np.repeat(rnd, k).astype(np.float32) * 0.9
	sp = np.array([max(float(speeds.get(o, 1.0)), 1e-3) for o in range(8)], np.float32)
	dl = np.array([float(delays.get(o, 0.0)) for o in range(8)], np.float32)
	TA = dl[O] + D / sp[O]
	cov, idx, (dv, bv, tv, tav) = _stamp(W, H, X, Y, R, [D, B, T, TA])
	order = np.argsort(-tav, kind='stable')  # le premier arrive ecrit en dernier
	idx = idx[order]
	arr = np.full(H * W, 1e9, np.float32); bb = np.zeros(H * W, np.float32); tt = np.zeros(H * W, np.float32)
	arr[idx] = dv[order]; bb[idx] = bv[order]; tt[idx] = tv[order]
	img = np.zeros((H, W, 4), np.float32)
	img[..., 0] = arr.reshape(H, W)
	img[..., 1] = cov.reshape(H, W)
	img[..., 2] = bb.reshape(H, W)
	img[..., 3] = tt.reshape(H, W)
	return img
