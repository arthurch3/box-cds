# Script TOP : genere la carte du reseau quand un parametre de generation change.
import math, random

def onSetupParameters(scriptOp):
	return

def onPulse(par):
	return

def onCook(scriptOp):
	P = parent().par
	gen = op('generator').module
	W, H = int(P.Resolutionw), int(P.Resolutionh)
	seed = int(P.Seed)
	if P.Startmode.eval() == 'manual':
		sx, sy = float(P.Startx) * W, float(P.Starty) * H
	else:
		r = random.Random(seed * 7919 + 13)
		m = float(P.Startmargin)
		sx = (m + (1 - 2 * m) * r.random()) * W
		sy = (m + (1 - 2 * m) * r.random()) * H
	sx = min(max(sx, 2), W - 3); sy = min(max(sy, 2), H - 3)
	px, py, par, dist, bid, desc = gen.grow(
		W, H, seed, sx, sy,
		step=float(P.Step), spacing=float(P.Spacing), wobble=float(P.Wobble),
		branch_prob=float(P.Branchprob), branch_angle=math.radians(float(P.Branchangle)),
		outward=float(P.Outwardbias), init_branches=int(P.Initbranches),
		max_tips=int(P.Maxtips), max_nodes=int(P.Maxnodes),
		coverage=float(P.Coverage), respawn=bool(P.Fillplane))
	img, maxd = gen.rasterize(W, H, px, py, par, dist, bid, desc,
		thick_min=float(P.Thickmin), thick_max=float(P.Thickmax), thick_pow=float(P.Thickpow))
	scriptOp.copyNumpyArray(img)
	info = op('gen_info')
	info.clear()
	info.appendRows([['maxdist', maxd], ['nodes', len(px)], ['rootx', sx / W], ['rooty', sy / H]])
	return
