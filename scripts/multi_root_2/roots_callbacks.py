# multi_root_2 / roots_callbacks : Script TOP "roots_tex"
# Texture 16x1 des points de depart (r = x, g = y, b = type de forme, a = actif) pour les halos.
import numpy as np

def onSetupParameters(scriptOp):
	return

def onPulse(par):
	return

def onCook(scriptOp):
	img = np.zeros((1, 16, 4), np.float32)
	t = op('roots')
	for i in range(1, min(t.numRows, 17)):
		img[0, i - 1] = [float(t[i, 0]), float(t[i, 1]), float(t[i, 2]), 1.0]
	scriptOp.copyNumpyArray(img)
	return
