# multi_network_v1 / par_exec
def onPulse(par):
	c = op('control').module
	if par.name == 'Regenerate':
		c.regenerate()
	elif par.name == 'Restart':
		c.restart()
	elif par.name == 'Persontrig':
		c.person_enter()
	elif par.name == 'Personrelease':
		c.person_leave()
	return

def onValueChange(par, prev):
	c = op('control').module
	if par.name in c.STRUCT:
		run("op('control').module.restart()", delayFrames=1, fromOP=me)
	return
