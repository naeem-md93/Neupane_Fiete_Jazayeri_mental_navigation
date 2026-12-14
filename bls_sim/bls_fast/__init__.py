import numpy as np
from scipy.optimize import minimize

from .build.release.bls_src_fast import BLSModel


def fast_generate_data(ts, wm, wp, offset, am, ap, rtol=1e-10):
    m = BLSModel()
    tm = np.random.normal(loc=ts, scale=wm * np.pow(ts, am))
    te = np.array([m.fbls_one(t, wm, am, rtol=rtol)[0] for t in tm])
    tp = np.random.normal(loc=te, scale=wp * np.pow(te, ap)) + offset

    return dict(
        ts=ts,
        tm=tm, wm=wm, am=am,
        te=te,
        tp=tp, wp=wp, ap=ap, offset=offset
    )

def NegLogLikeWrapper(w, ts, tp, am, ap, rtol=1e-8):
    m = BLSModel()
    wm, wp, offset = w
    res, err = m.nll_fast(tp - offset, ts, wm, wp, am, ap, rtol=rtol)
    return res

def fast_fit_data(params, ts, tp, am, ap):

    fn = lambda w: NegLogLikeWrapper(w, ts, tp, am, ap)

    res = minimize(
        fun=fn,
        x0=params,
        method="Nelder-Mead",
    )

    return dict(
        w_init=params,
        ts=ts,
        tp=tp,
        am=am,
        ap=ap,
        opt_w=res.x,
        opt_score=res.fun,
        opt_success=res.success,
    )

