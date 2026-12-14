import numpy as np
from scipy.optimize import minimize
from scipy.integrate import quad_vec


def pdf(x, mu, sd):
    return np.exp(-0.5 * ((x - mu) / sd) ** 2) / (sd * np.sqrt(2 * np.pi))


def noise_sd(mu, w, a):
    return w * mu ** a


def likelihood(x, mu, w, a):
    sd = noise_sd(mu, w, a)
    return pdf(x, mu, sd)


def Pts(t, m=-0.1026, c=0.5846):
    return t * m + c


def Ptmts(ts, tm, wm, am):
    return likelihood(tm, ts, wm, am)


def Ptpte(te, tp, wp, ap):
    return likelihood(tp, te, wp, ap)

def fbls(ts, tm, wm, am):
    numer, _ = quad_vec(lambda t: Pts(t) * Ptmts(t, tm, wm, am) * (t), ts.min(), ts.max(), epsabs=1e-10, epsrel=1e-6)
    denom, _ = quad_vec(lambda t: Pts(t) * Ptmts(t, tm, wm, am), ts.min(), ts.max(), epsabs=1e-10, epsrel=1e-6)
    return numer / denom

def Ptp(tp, ts, wm, wp, am, ap):
    lower = 0
    upper = 2 * ts.max()
    fun = lambda t: Ptpte(fbls(ts, t, wm, am), tp, wp, ap) * Ptmts(ts, t, wm, am)
    p, _ = quad_vec(f=fun, a=lower, b=upper, epsabs=1e-10, epsrel=1e-6)
    return p

def NegLogLike(params, ts_exp, tp_exp, am, ap):
    wm, wp, offset = params
    out = -np.sum(np.log(Ptp(tp_exp - offset, ts_exp, wm, wp, am, ap)))
    if wm < 0 or wp < 0:
        out = out + 1000
    return out


def forward_generate_data(ts, wm, wp, offset, am, ap):

    tm = np.random.normal(loc=ts, scale=wm * np.pow(ts, am))
    te = fbls(ts, tm, wm, am)
    tp = np.random.normal(loc=te, scale=wp * np.pow(te, ap)) + offset

    return dict(
        ts=ts,
        tm=tm, wm=wm, am=am,
        te=te,
        tp=tp, wp=wp, ap=ap, offset=offset
    )


def forward_fit_data(params, ts, tp, am, ap):

    fn = lambda w: NegLogLike(w, ts, tp, am, ap)

    res = minimize(
        fun=fn,
        x0=params,
        method="Nelder-Mead",
        # options=dict(xatol=1e-6, fatol=1e-6, maxiter=5000, maxfev=5000),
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


