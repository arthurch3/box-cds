# Script TOPs de generation (collines + riviere, arbres des 4 murs, atlas pour l'apercu).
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
		img = np.zeros((2, 64, 4), np.float32)
		img[0, :len(b)] = b[:64]
		img[1, :len(r)] = r[:64]
		scriptOp.copyNumpyArray(img)
		_info('river_geo_points', ng)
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
