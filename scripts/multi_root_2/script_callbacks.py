# multi_root_2 / script_callbacks : Script TOP "netmap"
# Construit les formes (rivieres, ilots, arbres), fait pousser les racines a l'interieur,
# puis rasterise le reseau. Ne recalcule que si un parametre de generation change.
import math

def onSetupParameters(scriptOp):
	return

def onPulse(par):
	return

def onCook(scriptOp):
	P = parent().par
	gen = op('generator').module
	W, H = int(P.Resolutionw), int(P.Resolutionh)
	seed = int(P.Seed)
	mode = P.Forme.eval()
	cell = max(2.0, float(P.Spacing))
	shapes = gen.build_shapes(
		W, H, cell, seed, mode,
		n_rivers=int(P.Rivers), river_width=float(P.Riverwidth), meander=float(P.Meander),
		n_islands=int(P.Islands), island_size=float(P.Islandsize),
		n_trees=int(P.Trees), tree_size=float(P.Treesize))
	px, py, par, dist, bid, desc, roots = gen.grow(
		W, H, seed, mode,
		step=float(P.Step), spacing=cell, wobble=float(P.Wobble), guide=float(P.Guide),
		branch_prob=float(P.Branchprob), branch_angle=math.radians(float(P.Branchangle)),
		init_branches=int(P.Initbranches), max_tips=int(P.Maxtips), max_nodes=int(P.Maxnodes),
		coverage=float(P.Coverage), respawn=bool(P.Fillplane), shapes=shapes)
	img, maxd = gen.rasterize(W, H, px, py, par, dist, bid, desc,
		thick_min=float(P.Thickmin), thick_max=float(P.Thickmax), thick_pow=float(P.Thickpow))
	scriptOp.copyNumpyArray(img)
	rtype = shapes[3]
	info = op('gen_info')
	info.clear()
	info.appendRows([['maxdist', maxd], ['nodes', len(px)], ['roots', len(roots)]])
	t = op('roots')
	t.clear()
	t.appendRow(['x', 'y', 'kind'])
	for (x, y, rid) in roots:
		t.appendRow([x / W, y / H, rtype[rid]])
	return
