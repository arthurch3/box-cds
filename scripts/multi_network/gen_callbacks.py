# Script TOPs de generation (collines + riviere + pieds d'arbres, arbres des 4 murs, atlas pour l'apercu)
# et des personnes presentes (clusters Augmenta + trig manuel).
# Chaque Script TOP se recalcule quand le seed ou un de ses parametres change.
FACES = {'trees_n': 1, 'trees_e': 2, 'trees_s': 3, 'trees_w': 4}

def onSetupParameters(scriptOp):
	return

def onPulse(par):
	return

def _info(key, val):
	t = op('gen_info')
	if t[key, 1] is None:
		t.appendRow([key, val])
	else:
		t[key, 1] = val

def _col(header, names):
	for n in [s.strip().lower() for s in names.split(',') if s.strip()]:
		if n in header:
			return header.index(n)
	return None

def persons():
	"""Personnes presentes : clusters Augmenta (DAT d'entree) + personne manuelle (trig).
	Renvoie une liste (id, x, y) en coordonnees du sol (0-1)."""
	P = parent().par
	out = []
	dat = op('in_clusters')
	if P.Clusterenable and dat is not None and dat.numRows > 1:
		header = [c.val.strip().lower() for c in dat.row(0)]
		ci, cx, cy = _col(header, P.Clusteridcol.eval()), _col(header, P.Clusterxcol.eval()), _col(header, P.Clusterycol.eval())
		if cx is not None and cy is not None:
			x0, x1 = float(P.Clusterxrange1), float(P.Clusterxrange2)
			y0, y1 = float(P.Clusteryrange1), float(P.Clusteryrange2)
			for r in range(1, dat.numRows):
				try:
					x = (float(dat[r, cx].val) - x0) / ((x1 - x0) or 1.0)
					y = (float(dat[r, cy].val) - y0) / ((y1 - y0) or 1.0)
					pid = float(dat[r, ci].val) if ci is not None else float(r)
				except (ValueError, TypeError):
					continue
				if P.Clusterswapxy:
					x, y = y, x
				if P.Clusterflipx:
					x = 1.0 - x
				if P.Clusterflipy:
					y = 1.0 - y
				out.append((pid, min(max(x, 0.0), 1.0), min(max(y, 0.0), 1.0)))
	if P.Personpresent:
		out.append((-1.0, float(P.Personx), float(P.Persony)))
	return out

def onCook(scriptOp):
	P = parent().par
	W = op('world').module
	seed = int(P.Seed)
	name = scriptOp.name
	if name == 'data':
		# ligne 0 : collines (x, y, rayon, amplitude) ; ligne 1 : riviere (xy organique, xy geometrique)
		import numpy as np
		b = W.bumps(seed, n=int(P.Terrecount))
		r, ng = W.river(seed)
		img = np.zeros((3, 64, 4), np.float32)
		img[0, :len(b)] = b[:64]
		img[1, :len(r)] = r[:64]
		# ligne 2 : pieds des arbres dans l'espace commun (x, y, mur, 1) -> jonctions terre / eau / racines
		k = 0
		for face in (1, 2, 3, 4):
			for u, z in W.tree_bases(seed, face, int(P.Arbremin), int(P.Arbremax)):
				if k < 64 and z < 0.22:   # seuls les arbres du premier plan touchent le sol
					x, y = W.wall_to_world(face, u)
					img[2, k] = (x, y, face, 1.0)
					k += 1
		scriptOp.copyNumpyArray(img)
		_info('river_geo_points', ng)
		_info('tree_bases', k)
	elif name == 'persons':
		import numpy as np
		pts = persons()
		img = np.zeros((1, 8, 4), np.float32)
		for i, (pid, x, y) in enumerate(pts[:8]):
			img[0, i] = (x, y, 1.0, pid)
		scriptOp.copyNumpyArray(img)
		_info('persons', len(pts))
	elif name == 'trees_atlas':
		# atlas 2 x 2 des 4 murs a demi-resolution, pour l'apercu deplie
		import numpy as np
		tiles = []
		for n in ('trees_n', 'trees_e', 'trees_s', 'trees_w'):
			a = op(n).numpyArray()
			h2, w2 = a.shape[0] // 2 * 2, a.shape[1] // 2 * 2
			a = a[:h2, :w2].reshape(h2 // 2, 2, w2 // 2, 2, 4)
			t = np.empty((h2 // 2, w2 // 2, 4), np.float32)
			t[..., 0:2] = a[..., 0:2].max(axis=(1, 3))
			t[..., 2] = a[..., 2].min(axis=(1, 3))
			t[..., 3] = a[..., 3].max(axis=(1, 3))
			tiles.append(t)
		row0 = np.concatenate([tiles[0], tiles[1]], 1)
		row1 = np.concatenate([tiles[2], tiles[3]], 1)
		scriptOp.copyNumpyArray(np.concatenate([row0, row1], 0))
	elif name in FACES:
		wd, hd = W.fit(int(P.Wallresw), int(P.Wallresh))
		img, n = W.wall_map(seed, FACES[name], wd, hd,
			n_min=int(P.Arbremin), n_max=int(P.Arbremax),
			density=float(P.Arbredensity), spread=float(P.Arbrespread))
		scriptOp.copyNumpyArray(img)
		_info('points_' + name, n)
	return
