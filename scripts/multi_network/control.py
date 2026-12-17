# multi_network / control : horloge, regeneration, personne detectee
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
	c.par.Personpresent = False
	fb = c.op('human_feedback')
	if fb is not None:
		fb.par.resetpulse.pulse()

def person_enter(x=None, y=None):
	"""Une personne est detectee. Sans position : position aleatoire (en attendant le capteur)."""
	P = comp().par
	if x is None or y is None:
		if P.Personrandom:
			x, y = random.uniform(0.12, 0.88), random.uniform(0.12, 0.88)
		else:
			x, y = float(P.Personx), float(P.Persony)
	P.Personx = x
	P.Persony = y
	P.Personpresent = True

def person_leave():
	comp().par.Personpresent = False

def step_frame():
	P = comp().par
	if P.Play:
		P.Time = float(P.Time) + absTime.stepSeconds * float(P.Timescale)
	if P.Autoregen and not P.Personpresent and float(P.Time) >= float(P.Holdtime):
		regenerate()
