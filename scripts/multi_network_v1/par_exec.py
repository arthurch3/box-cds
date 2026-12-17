def onPulse(par):
	c = op('control').module
	if par.name == 'Regenerate':
		c.regenerate()
	elif par.name == 'Restart':
		c.restart()
	return
