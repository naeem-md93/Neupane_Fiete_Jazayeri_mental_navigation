import os
import shutil
import numpy as np
from pathlib import Path
from tqdm import tqdm, trange

HERE = Path(__file__).parent
os.chdir(HERE)
print(f"You are here: {HERE}")


# Initialize Octave
from oct2py import Oct2Py

oc = Oct2Py()
oc.cd(str(HERE / "octave"))
# -------------------
# Initialize Fast Cython Port
from bls_fast import NegLogLikeWrapper

# -------------------
# Initialize Python port
from bls_src import forward_generate_data, NegLogLike
# -------------------

SEED = 0
np.random.seed(seed=SEED)
TS = np.tile(A=np.arange(1, 6) * 0.65, reps=100)

for i in range(50):
    WM, WP = np.random.uniform(low=0.01, high=1.0, size=2)
    OFFSET = np.random.uniform(low=-1, high=1)

    # Counter
    am = ap = 0.5
    init_wm, init_wp = np.random.uniform(low=0.01, high=1.0, size=2)
    init_offset = np.random.uniform(low=-1, high=1)

    g_data = forward_generate_data(ts=TS, wm=WM, wp=WP, offset=OFFSET, am=am, ap=ap)

    py_c = NegLogLike(params=[init_wm, init_wp, init_offset], ts_exp=TS, tp_exp=g_data["tp"], am=am, ap=ap)
    fast_c = NegLogLikeWrapper(w=[init_wm, init_wp, init_offset], ts=TS, tp=g_data["tp"], am=am, ap=ap)
    octave_c = oc.NegLogLikeCounter(
        TS,
        g_data["tp"],
        [init_wm, init_wp, init_offset],
        np.arange(0.65, 3.256, 0.1)
    )

    print(f"\n{i} | Counter")
    print(f"\tScores: [ref={octave_c}|py={py_c}|fast={fast_c}]")
    print(f"\tClose: [ref_vs_py={np.allclose(octave_c, py_c)}|ref_vs_fast={np.allclose(octave_c, fast_c)}|py_vs_fast={np.allclose(py_c, fast_c)}]")

    # Noncounter
    am = ap = 1.0
    init_wm, init_wp = np.random.uniform(low=0.01, high=1.0, size=2)
    init_offset = np.random.uniform(low=-1, high=1)

    g_data = forward_generate_data(ts=TS, wm=WM, wp=WP, offset=OFFSET, am=am, ap=ap)

    py_n = NegLogLike(params=[init_wm, init_wp, init_offset], ts_exp=TS, tp_exp=g_data["tp"], am=am, ap=ap)
    fast_n = NegLogLikeWrapper(w=[init_wm, init_wp, init_offset], ts=TS, tp=g_data["tp"], am=am, ap=ap)
    octave_n = oc.NegLogLikeNoncounter(
        TS,
        g_data["tp"],
        [init_wm, init_wp, init_offset],
        np.arange(0.65, 3.256, 0.1)
    )

    print(f"\n{i} | Noncounter")
    print(f"\tScores: [ref={octave_n}|py={py_n}|fast={fast_n}]")
    print(f"\tClose: [ref_vs_py={np.allclose(octave_n, py_n)}|ref_vs_fast={np.allclose(octave_n, fast_n)}|py_vs_fast={np.allclose(py_n, fast_n)}]")

os.remove(HERE / "octave" / "octave-workspace")