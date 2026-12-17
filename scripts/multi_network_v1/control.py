# multi_network_v1 / control : generation continue, etats repos / action, visiteurs
# La simulation (generator.Sim) avance avec le parametre Time ; toutes les "Updateinterval"
# secondes, les nouveaux segments sont dessines et envoyes au GPU (Script TOPs netmap / netmap2).
import math
import random

NETS = [(1, 'Terre'), (2, 'Eau'), (3, 'Feu'), (4, 'Air')]
# parametres qui demandent de repartir de zero
STRUCT = {'Atlasres', 'Spacing', 'Step', 'Colonmode', 'Seed', 'Startmode', 'Startmargin'}
for _k, _n in NETS:
	STRUCT |= {_n + 'enable', _n + 'startx', _n + 'starty', _n + 'delay'}

_S = {'sim': None, 'last': -1e9}


def comp():
	return parent()


def gen():
	return op('generator').module


def get_sim():
	return _S['sim']


def params():
	P = comp().par
	return dict(
		spacing=float(P.Spacing), step=float(P.Step), mode=P.Colonmode.eval(),
		life=float(P.Lifetime), lifevar=float(P.Lifevar), density=int(P.Density),
		bridge_prob=float(P.Bridgeprob), max_tips=int(P.Maxtips), max_nodes=int(P.Maxnodes),
		thick_min=float(P.Thickmin), thick_max=float(P.Thickmax), thick_scale=float(P.Thickscale),
		bridge_thick=float(P.Bridgethick),
		human=dict(speed=float(P.Humanspeed), weight=float(P.Humanweight),
			branch_prob=float(P.Humanbranchprob), branch_angle=math.radians(float(P.Humanbranchangle)),
			wobble=float(P.Humanwobble), outward=float(P.Humanoutward),
			init_branches=int(P.Humaninitbranches), reseed=float(P.Humanreseed)))


def nets():
	C = comp()
	P = C.par
	W = int(P.Atlasres)
	fixed = P.Startmode.eval() != 'random'
	out = []
	for k, nm in NETS:
		g = lambda s: C.par[nm + s].eval()
		if not g('enable'):
			continue
		out.append(dict(id=k,
			x=float(g('startx')) * W if fixed else None, y=float(g('starty')) * W if fixed else None,
			speed=max(float(g('speed')), 1.0), delay=max(float(g('delay')), 0.0),
			branch_prob=float(g('branchprob')), branch_angle=math.radians(float(g('branchangle'))),
			wobble=float(g('wobble')), outward=float(g('outward')),
			init_branches=int(g('initbranches')), weight=float(g('weight'))))
	return out


def regenerate(new_seed=None):
	P = comp().par
	if new_seed is not None:
		P.Seed = int(new_seed)
	elif P.Randomseed:
		P.Seed = random.randint(0, 99999)
	restart()


def restart():
	C = comp()
	P = C.par
	W = int(P.Atlasres)
	_S['sim'] = gen().Sim(W, W, int(P.Seed), nets(), params())
	_S['last'] = -1e9
	P.Time = 0.0
	fb = C.op('state_feedback')
	if fb is not None:
		fb.par.resetpulse.pulse()
	update()


# ------------------------------------------------------------------ visiteurs
def _col(header, names):
	for n in [s.strip().lower() for s in names.split(',') if s.strip()]:
		if n in header:
			return header.index(n)
	return None


def persons():
	"""Visiteurs : clusters Augmenta (DAT d'entree in_clusters) + visiteur de test (trig).
	Renvoie une liste (id, x, y) en coordonnees du sol (0-1)."""
	C = comp()
	P = C.par
	out = []
	dat = C.op('in_clusters')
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
					pid = dat[r, ci].val if ci is not None else str(r)
				except (ValueError, TypeError):
					continue
				if P.Clusterswapxy:
					x, y = y, x
				if P.Clusterflipx:
					x = 1.0 - x
				if P.Clusterflipy:
					y = 1.0 - y
				out.append(('a' + str(pid), min(max(x, 0.0), 1.0), min(max(y, 0.0), 1.0)))
	if P.Personpresent:
		out.append(('manuel', float(P.Personx), float(P.Persony)))
	return out


def person_enter(x=None, y=None):
	"""Visiteur de test. Sans position : position aleatoire (en attendant le capteur)."""
	P = comp().par
	if x is None or y is None:
		if P.Personrandom:
			x, y = random.uniform(0.1, 0.9), random.uniform(0.1, 0.9)
		else:
			x, y = float(P.Personx), float(P.Persony)
	P.Personx = x
	P.Persony = y
	P.Personpresent = True


def person_leave():
	comp().par.Personpresent = False


def _sync_persons(sim, W):
	pts = persons()
	seen = set()
	for pid, x, y in pts:
		ax, ay = (0.25 + 0.5 * x) * W, (0.25 + 0.5 * y) * W      # le sol est au centre de la boite depliee
		seen.add(pid)
		old = sim.persons.get(pid)
		sim.persons[pid] = (ax, ay, old[2] if old else None)
	for pid in list(sim.persons):
		if pid not in seen:
			del sim.persons[pid]
	return pts


# ------------------------------------------------------------------ mise a jour
def update():
	C = comp()
	P = C.par
	sim = _S['sim']
	if sim is None:
		restart()
		return
	W = sim.W
	sim.p.update(params())
	for n in nets():
		if n['id'] in sim.nets:
			for key in ('speed', 'branch_prob', 'branch_angle', 'wobble', 'outward', 'init_branches', 'weight'):
				sim.nets[n['id']][key] = n[key]
	sim.set_z()
	pts = _sync_persons(sim, W)
	T = float(P.Time)
	sim.advance(T + float(P.Updateinterval) * max(float(P.Timescale), 0.0) + 0.05)
	sim.stamp()
	sim.compact()
	_S['last'] = T
	C.op('netmap').cook(force=True)
	C.op('netmap2').cook(force=True)
	info = C.op('gen_info')
	info.clear()
	info.appendRow(['key', 'value'])
	info.appendRows([['nodes', len(sim.px)], ['persons', len(pts)], ['state', 'action' if pts else 'repos']])
	for k, nm in NETS:
		r = sim.roots.get(k)
		info.appendRows([['x%d' % k, r[0] / W if r else 0.5], ['y%d' % k, r[1] / W if r else 0.5], ['on%d' % k, 1 if r else 0]])
	if pts:
		info.appendRows([['hx', 0.25 + 0.5 * pts[-1][1]], ['hy', 0.25 + 0.5 * pts[-1][2]], ['hon', 1]])
	else:
		info.appendRows([['hx', 0.5], ['hy', 0.5], ['hon', 0]])
	P.Nodesinfo = len(sim.px)
	P.Personcount = len(pts)
	P.Stateinfo = 'action' if pts else 'repos'


def step_frame():
	P = comp().par
	if P.Play:
		P.Time = float(P.Time) + absTime.stepSeconds * float(P.Timescale)
	if _S['sim'] is None or float(P.Time) - _S['last'] >= float(P.Updateinterval) * max(float(P.Timescale), 0.0) or float(P.Time) < _S['last']:
		update()
