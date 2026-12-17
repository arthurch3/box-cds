# multi_network_v1 / script_callbacks : Script TOP "netmap"
# Genere la carte des 4 reseaux sur la boite depliee (sol + 4 murs) quand un parametre de generation change.
import math, random

NETS = [(1, 'Terre'), (2, 'Eau'), (3, 'Feu'), (4, 'Air')]

def onSetupParameters(scriptOp):
	return

def onPulse(par):
	return

def onCook(scriptOp):
	C = parent()
	P = C.par
	gen = op('generator').module
	W = H = int(P.Atlasres)                 # boite depliee : carre 2s x 2s (sol = s)
	seed = int(P.Seed)
	rnd_start = P.Startmode.eval() == 'random'
	r = random.Random(seed * 7919 + 13)
	m = float(P.Startmargin)
	nets = []
	for k, nm in NETS:
		g = lambda s: C.par[nm + s].eval()
		rx, ry = gen.random_point(r, W, H, m * 0.5)
		if not g('enable'):
			continue
		sx, sy = (rx, ry) if rnd_start else (float(g('startx')) * W, float(g('starty')) * H)
		sx, sy = gen.snap_point(sx, sy, W, H)
		nets.append(dict(id=k, x=sx, y=sy, speed=max(float(g('speed')), 1.0),
			delay=max(float(g('delay')), 0.0), branch_prob=float(g('branchprob')),
			branch_angle=math.radians(float(g('branchangle'))), wobble=float(g('wobble')),
			outward=float(g('outward')), init_branches=int(g('initbranches'))))
	info = op('gen_info')
	info.clear()
	info.appendRow(['key', 'value'])
	if not nets:
		import numpy as np
		scriptOp.copyNumpyArray(np.zeros((H, W, 4), np.float32))
		info.appendRows([['nodes', 0], ['maxtime', 0], ['bridges', 0]])
		for k, nm in NETS:
			info.appendRows([['x%d' % k, 0.5], ['y%d' % k, 0.5], ['on%d' % k, 0]])
		return
	A = gen.grow(W, H, seed, nets, step=float(P.Step), spacing=float(P.Spacing),
		max_nodes=int(P.Maxnodes), coverage=float(P.Coverage), fill=bool(P.Fillplane),
		bridge_prob=float(P.Bridgeprob), max_tips=int(P.Maxtips))
	speeds = {n['id']: n['speed'] for n in nets}
	delays = {n['id']: n['delay'] for n in nets}
	img = gen.rasterize(W, H, A, speeds, delays, thick_min=float(P.Thickmin),
		thick_max=float(P.Thickmax), thick_pow=float(P.Thickpow), bridge_thick=float(P.Bridgethick))
	scriptOp.copyNumpyArray(img)
	maxtime = 0.0
	for n in nets:
		msk = A['nid'] == n['id']
		if msk.any():
			maxtime = max(maxtime, n['delay'] + float(A['dist'][msk].max()) / n['speed'])
	info.appendRows([['nodes', len(A['px'])], ['maxtime', maxtime], ['bridges', len(A['bridges'])]])
	on = {n['id']: n for n in nets}
	for k, nm in NETS:
		n = on.get(k)
		info.appendRows([['x%d' % k, n['x'] / W if n else 0.5], ['y%d' % k, n['y'] / H if n else 0.5], ['on%d' % k, 1 if n else 0]])
	# nouvelle carte -> on relance la croissance et la colonisation depuis zero
	run("op('control').module.restart()", delayFrames=1, fromOP=me)
	return
