import numpy as np
from bls_src_fast import BLSModel


m = BLSModel()
res = []
TS = np.tile(A=np.arange(1, 6) * 0.65, reps=100)
TP = np.random.normal(loc=TS, scale=0.2)


res = m.nll_fast(y=TP - 0.01, ts=TS, wm=0.15, am=0.5, wp=0.20, ap=0.5) 
print(res)