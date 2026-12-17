# root_generator / control : regeneration, propagation, auto-regeneration
import random

def comp():
	return parent()

def regenerate(new_seed=None):
	P = comp().par
	if new_seed is not None:
		P.Seed = int(new_seed)
	elif P.Randomseed:
		P.Seed = random.randint(0, 99999)
	restart()

def restart():
	P = comp().par
	P.Front = 0.0
	P.Progress = 0.0
	comp().store('hold', 0.0)

def maxdist():
	try:
		return float(op('gen_info')['maxdist', 1].val)
	except Exception:
		return 1.0

def step_frame():
	c = comp()
	P = c.par
	md = maxdist()
	dt = absTime.stepSeconds
	front = float(P.Front)
	limit = md + float(P.Frontlength) * 6 + 10
	if P.Play and front < limit:
		front = min(front + dt * float(P.Speed), limit)
		P.Front = front
	P.Progress = min(front / max(md, 1.0), 1.0)
	if P.Autoregen and front >= limit:
		h = c.fetch('hold', 0.0) + dt
		c.store('hold', h)
		if h >= float(P.Holdtime):
			regenerate()
