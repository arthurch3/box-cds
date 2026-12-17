# multi_network / control : horloge, regeneration, reset de la simulation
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
	c = comp()
	c.par.Time = 0.0
	c.store('hold', 0.0)
	fb = c.op('state_feedback')
	if fb is not None:
		fb.par.resetpulse.pulse()

def info(key, default=0.0):
	try:
		return float(op('gen_info')[key, 1].val)
	except Exception:
		return default

def step_frame():
	c = comp()
	P = c.par
	dt = absTime.stepSeconds
	if P.Play:
		P.Time = float(P.Time) + dt * float(P.Timescale)
	if P.Autoregen and float(P.Time) >= info('maxtime') + float(P.Holdtime):
		regenerate()
