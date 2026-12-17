# multi_network_v1 / script_callbacks : Script TOPs "netmap" (calque du dessus) et "netmap2" (calque du dessous)
# Recopie les calques de la simulation continue (control.update les fait cuire a chaque mise a jour).
# Canaux : R = mort (s), G = couverture, B = id + alea*0.9, A = naissance (s)
import numpy as np

def onSetupParameters(scriptOp):
	return

def onPulse(par):
	return

def onCook(scriptOp):
	sim = op('control').module.get_sim()
	if sim is None:
		W = int(parent().par.Atlasres)
		scriptOp.copyNumpyArray(np.zeros((W, W, 4), np.float32))
		return
	scriptOp.copyNumpyArray(sim.layers()[0 if scriptOp.name == 'netmap' else 1])
	return
