# Script TOPs de generation (riviere, collines)
# et des personnes presentes (clusters Augmenta + trig manuel).
# Chaque Script TOP se recalcule quand le seed ou un de ses parametres change.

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
		b = W.bumps(seed, n=36)
		r, ng = W.river(seed)
		img = np.zeros((2, 64, 4), np.float32)
		img[0, :len(b)] = b[:64]
		img[1, :len(r)] = r[:64]
		scriptOp.copyNumpyArray(img)
		_info('river_geo_points', ng)
	elif name == 'persons':
		import numpy as np
		pts = persons()
		img = np.zeros((1, 8, 4), np.float32)
		for i, (pid, x, y) in enumerate(pts[:8]):
			img[0, i] = (x, y, 1.0, pid)
		scriptOp.copyNumpyArray(img)
		_info('persons', len(pts))
	return
