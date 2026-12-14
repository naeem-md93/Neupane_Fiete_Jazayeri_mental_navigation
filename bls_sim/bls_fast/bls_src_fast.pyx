# cython: language_level=3, boundscheck=False, 

import numpy as np

cimport cython
from libc.math cimport sqrt, pow, M_PI, log, exp, fabs


cdef double GK21_X[21]
GK21_X[:] = [
    -0.995657163025808080735527280689003, -0.973906528517171720077964012084452,
    -0.930157491355708226001207180059508, -0.865063366688984510732096688423493,
    -0.780817726586416897063717578345042, -0.679409568299024406234327365114874,
    -0.562757134668604683339000099272694, -0.433395394129247190799265943165784,
    -0.294392862701460198131126603103866, -0.148874338981631210884826001129720,
     0.0,
     0.148874338981631210884826001129720,  0.294392862701460198131126603103866,
     0.433395394129247190799265943165784,  0.562757134668604683339000099272694,
     0.679409568299024406234327365114874,  0.780817726586416897063717578345042,
     0.865063366688984510732096688423493,  0.930157491355708226001207180059508,
     0.973906528517171720077964012084452,  0.995657163025808080735527280689003,
]


cdef double GK21_WK[21]
GK21_WK[:] = [
    0.011694638867371874278064396062192, 0.032558162307964727478818972459390,
    0.054755896574351996031381300244580, 0.075039674810919952767043140916190,
    0.093125454583697605535065465083366, 0.109387158802297641899210590325805,
    0.123491976262065851077208980223048, 0.134709217311473325928054001771707,
    0.142775938577060080797094273138717, 0.147739104901338491374841515972068,
    0.149445554002916905664936468389821,
    0.147739104901338491374841515972068, 0.142775938577060080797094273138717,
    0.134709217311473325928054001771707, 0.123491976262065851077208980223048,
    0.109387158802297641899210590325805, 0.093125454583697605535065465083366,
    0.075039674810919952767043140916190, 0.054755896574351996031381300244580,
    0.032558162307964727478818972459390, 0.011694638867371874278064396062192,
]


cdef double GK21_WG[21]
GK21_WG[:] = [
    0.0, 0.066671344308688137593568809893332, 0.0,
    0.149451349150580593145776339657697, 0.0, 0.219086362515982043995534934228163,
    0.0, 0.269266719309996355091226921569469, 0.0,
    0.295524224714752870173892994651338, 0.0, 0.295524224714752870173892994651338,
    0.0, 0.269266719309996355091226921569469, 0.0,
    0.219086362515982043995534934228163, 0.0, 0.149451349150580593145776339657697,
    0.0, 0.066671344308688137593568809893332, 0.0
]


cdef enum:
    MAX_BLS_PANELS = 256
    MAX_PTP_PANELS = 512


cdef inline double _pow_(
    const double x,
    const double a
) noexcept nogil:
    if   a == 2.0:  return x * x
    elif a == 1.0:  return x
    elif a == 0.0:  return 1.0
    elif a == 0.5:  return sqrt(x)
    else:           return pow(x, a)


cdef inline double _pdf_(
    const double x,
    const double mu,
    const double sd
) noexcept nogil:
    return exp(-0.5 * _pow_((x - mu) / sd, 2)) / (sd * sqrt(2 * M_PI))


cdef inline double _noise_sd_(
    const double mu,
    const double w,
    const double a
) noexcept nogil:
    return w * _pow_(mu, a)


cdef inline double _likelihood_(
    const double x,
    const double mu,
    const double w,
    const double a
) noexcept nogil:
    cdef double sd = _noise_sd_(mu, w, a)
    return _pdf_(x, mu, sd)


cdef inline double _pts_(
    const double x,
    const double m,
    const double c
) noexcept nogil:
    return m * x + c


cdef inline double _ptmts_(
    const double tm,
    const double ts,
    const double wm,
    const double am
) noexcept nogil:
    return _likelihood_(tm, ts, wm, am)


cdef inline double _ptpte_(
    const double tp,
    const double te,
    const double wp,
    const double ap
) noexcept nogil:
    return _likelihood_(tp, te, wp, ap)


cdef struct BLSResult:
    double[MAX_BLS_PANELS] LO
    double[MAX_BLS_PANELS] HI
    double[MAX_BLS_PANELS][4] INT  # [Num K, Den K, Num G, Den G]
    double[MAX_BLS_PANELS][2] ERR  # [Num, Den]
    double INT_T[2]
    double ERR_T[2]
    double rtol, te, te_err
    Py_ssize_t n, max_panels


@cython.final
cdef class BLSModel:
    # experiment parameters
    cdef readonly double ts_lo, ts_hi       # range of the ts prior
    cdef readonly double tm_lo, tm_hi       # range of the tm integral
    cdef readonly double prior_m, prior_c   # prior: p(ts) = prior_m * ts + prior_c

    # fBLS workspace
    cdef readonly BLSResult bls_res

    # Ptp workspace
    cdef double[MAX_PTP_PANELS] LO
    cdef double[MAX_PTP_PANELS] HI
    cdef double[:, ::1] K  # K[p, i]: integral of trial i on panel p
    cdef double[:, ::1] E  # E[p, i]: its error estimate
    cdef double[::1] I     # I[i]: p(y_i | ts_i) = sum of K[p, i] over panels
    cdef double[::1] ERR   # ERR[i]: sum of E[p, i] over panels
    cdef const double[::1] y        # data of the current nll_fast call
    cdef const double[::1] ts
    cdef double[::1] ts_u           # the unique ts values (one per group)
    cdef Py_ssize_t[::1] grp        # grp[i]: group of trial i, so ts[i] == ts_u[grp[i]]
    cdef double[:, ::1] PM          # PM[k, g] = p(tm_k | ts_u[g]) at the 21 nodes of a panel

    # what happened in the last nll_fast call (to look at from Python)
    cdef readonly Py_ssize_t n_panels   # number of shared tm panels
    cdef readonly Py_ssize_t n_fbls     # number of fbls_one calls

    def __cinit__(self):
        # Experiment parameters
        self.ts_lo = 0.65
        self.ts_hi = 3.25
        self.tm_lo = 0.0
        self.tm_hi = 6.5
        self.prior_m = -0.1026
        self.prior_c = 0.5846

    cdef void bls_panel(
        self,
        const Py_ssize_t idx,
        const double a,
        const double b,
        const double tm,
        const double wm,
        const double am
    ) noexcept nogil:
        """GK21 on the ts panel [a, b]; the result goes into row j of P."""
        cdef Py_ssize_t i
        cdef double c = 0.5 * (b + a)
        cdef double h = 0.5 * (b - a)
        cdef double ts_i, fs_i
        cdef double num_k = 0.0, num_g = 0.0
        cdef double den_k = 0.0, den_g = 0.0

        for i in range(21):
            ts_i = c + h * GK21_X[i]
            fs_i = _pts_(ts_i, self.prior_m, self.prior_c) * _ptmts_(tm, ts_i, wm, am)
            num_k += fs_i * GK21_WK[i] * ts_i
            num_g += fs_i * GK21_WG[i] * ts_i
            den_k += fs_i * GK21_WK[i]
            den_g += fs_i * GK21_WG[i]

        self.bls_res.LO[idx] = a
        self.bls_res.HI[idx] = b
        self.bls_res.INT[idx] = [num_k * h, den_k * h, num_g * h, den_g * h]
        self.bls_res.ERR[idx] = [fabs(num_k - num_g) * h, fabs(den_k - den_g) * h]

    cpdef (double, double) fbls_one(
        self,
        const double tm,
        const double wm,
        const double am,
        double rtol=1e-10
    ) noexcept nogil:
        cdef double a, b
        cdef double mid, score, worst_score, te
        cdef Py_ssize_t worst_idx

        self.bls_res.n = 0
        self.bls_res.max_panels = MAX_BLS_PANELS
        self.bls_res.rtol = rtol

        self.bls_panel(self.bls_res.n, self.ts_lo, self.ts_hi, tm, wm, am)
        self.bls_res.n += 1

        while True:
            self.bls_res.INT_T[0] = 0.0  # Numer
            self.bls_res.INT_T[1] = 0.0  # Denom
            self.bls_res.ERR_T[0] = 0.0  # Numer
            self.bls_res.ERR_T[1] = 0.0  # Denom

            for i in range(self.bls_res.n):
                self.bls_res.INT_T[0] += self.bls_res.INT[i][0]  # Num K
                self.bls_res.INT_T[1] += self.bls_res.INT[i][1]  # Den K
                self.bls_res.ERR_T[0] += self.bls_res.ERR[i][0]  # Num err
                self.bls_res.ERR_T[1] += self.bls_res.ERR[i][1]  # Den err

            # exp() gave 0 at every node (tm very far from the prior range)
            if self.bls_res.INT_T[1] <= 0.0:  # Denom
                break

            # 3) accurate enough? (relative error of a ratio ~ that of NUM + that of DEN)
            score = (self.bls_res.ERR_T[0] / self.bls_res.INT_T[0]) + (self.bls_res.ERR_T[1] / self.bls_res.INT_T[1])
            if score <= rtol:
                break

            if self.bls_res.n >= MAX_BLS_PANELS:
                break

            worst_idx = 0
            worst_score = (self.bls_res.ERR[0][0] / self.bls_res.INT_T[0]) + (self.bls_res.ERR[0][1] / self.bls_res.INT_T[1])
            for i in range(1, self.bls_res.n):
                score = (self.bls_res.ERR[i][0] / self.bls_res.INT_T[0]) + (self.bls_res.ERR[i][1] / self.bls_res.INT_T[1])
                if score > worst_score:
                    worst_score = score
                    worst_idx = i

            a = self.bls_res.LO[worst_idx]
            b = self.bls_res.HI[worst_idx]
            if not ((b - a) > (1e-12 * (self.ts_hi - self.ts_lo))):
                break  # too small to cut again

            mid = 0.5 * (a + b)
            self.bls_panel(worst_idx, a, mid, tm, wm, am)
            self.bls_panel(self.bls_res.n, mid, b, tm, wm, am)
            self.bls_res.n += 1

        # if self.bls_res.INT_T[1] <= 0.0:
        #     # The posterior is squeezed against the nearest end of the prior range.
        #     # (The "shift" trick will remove this case later.)
        #     return min(max(tm, self.ts_lo), self.ts_hi), 0.0

        self.bls_res.te = self.bls_res.INT_T[0] / self.bls_res.INT_T[1]
        self.bls_res.te_err = (
            (self.bls_res.ERR_T[0] / self.bls_res.INT_T[0])
            + (self.bls_res.ERR_T[1] / self.bls_res.INT_T[1])
        ) * self.bls_res.te

        return self.bls_res.te, self.bls_res.te_err

    cdef void ptp_panel(
        self,
        const Py_ssize_t p,
        const double a,
        const double b,
        const double wm,
        const double wp,
        const double am,
        const double ap
    ) noexcept nogil:
        cdef Py_ssize_t i, k, g
        cdef double c = 0.5 * (b + a)
        cdef double h = 0.5 * (b - a)
        cdef double tm_k[21]
        cdef double te_k[21]
        cdef double te_err, fm, res_k, res_g

        # 1) the table: te and ptmts at the 21 nodes of this panel, computed ONCE
        for k in range(21):
            tm_k[k] = c + h * GK21_X[k]
            te_k[k], te_err = self.fbls_one(tm_k[k], wm, am)
            for g in range(self.ts_u.shape[0]):
                self.PM[k, g] = _ptmts_(tm_k[k], self.ts_u[g], wm, am)
        self.n_fbls += 21
        
        # 2) every trial reads the same 21 (tm, te, ptmts) pairs
        for i in range(self.y.shape[0]):
            res_k = 0.0
            res_g = 0.0

            for k in range(21):
                fm = _ptpte_(self.y[i], te_k[k], wp, ap) * self.PM[k, self.grp[i]]
                res_k += GK21_WK[k] * fm
                res_g += GK21_WG[k] * fm
            self.K[p, i] = res_k * h
            self.E[p, i] = fabs(res_k - res_g) * h

        self.LO[p] = a
        self.HI[p] = b

    cdef void ptp_all(
        self,
        const double wm,
        const double wp,
        const double am,
        const double ap,
        double rtol=1e-8
    ) noexcept nogil:
        """Adaptive tm integral with panels SHARED by all trials.
            At the end I[i] = p(y_i | ts_i) and ERR[i] = its error."""
        cdef Py_ssize_t n = self.y.shape[0]
        cdef Py_ssize_t i, p, worst_idx
        cdef double a, b, mid, score, worst_score
        cdef bint done

        self.n_fbls = 0
        self.ptp_panel(0, self.tm_lo, self.tm_hi, wm, wp, am, ap)
        self.n_panels = 1

        while True:
            # 1) totals of every trial over all panels
            for i in range(n):
                self.I[i] = 0.0
                self.ERR[i] = 0.0
            for p in range(self.n_panels):
                for i in range(n):
                    self.I[i] += self.K[p, i]
                    self.ERR[i] += self.E[p, i]

            # 2) done? EVERY trial must be accurate enough
            done = True
            for i in range(n):
                if self.ERR[i] > rtol * self.I[i]:
                    done = False
                    break
            if done:
                break
            
            if self.n_panels >= MAX_PTP_PANELS:
                break

            # 3) worst panel = the panel with the largest relative error of any trial
            worst_idx = 0
            worst_score = -1.0
            for p in range(self.n_panels):
                for i in range(n):
                    if self.I[i] > 0.0:
                        score = self.E[p, i] / self.I[i]
                        if score > worst_score:
                            worst_score = score
                            worst_idx = p

            # 4) cut it in half: left half -> row worst_idx, right half -> a new row
            a = self.LO[worst_idx]
            b = self.HI[worst_idx]
            if not ((b - a) > (1e-12 * (self.tm_hi - self.tm_lo))):
                break
            mid = 0.5 * (a + b)
            self.ptp_panel(worst_idx, a, mid, wm, wp, am, ap)
            self.ptp_panel(self.n_panels, mid, b, wm, wp, am, ap)
            self.n_panels += 1

    def nll_fast(
        self,
        const double[::1] y,  # tp - offset
        const double[::1] ts,
        const double wm,
        const double wp,
        const double am,
        const double ap,
        double rtol=1e-8
    ):
        if ts.shape[0] != y.shape[0]:
            raise ValueError("tp and ts must have the same shape")

        if not (wm > 0 and wp > 0):
            return 1.0e30, 0.0

        cdef Py_ssize_t i, n = ts.shape[0]
        cdef double res = 0.0, err = 0.0

         # work space of this call: one row per possible panel, one column per trial
        self.y = y
        self.ts = ts
        self.K = np.empty((MAX_PTP_PANELS, n))
        self.E = np.empty((MAX_PTP_PANELS, n))
        self.I = np.empty(n)
        self.ERR = np.empty(n)
        ts_u, grp = np.unique(ts, return_inverse=True)
        self.ts_u = ts_u
        self.grp = grp.astype(np.intp)
        self.PM = np.empty((21, ts_u.shape[0]))
        # self.tm_lo = min(self.ts_lo - 10.0 * wm * pow(self.ts_lo, am),
        #                  self.ts_hi - 10.0 * wm * pow(self.ts_hi, am))
        # self.tm_hi = self.ts_hi + 10.0 * wm * pow(self.ts_hi, am)

        with nogil:
            self.ptp_all(wm, wp, am, ap, rtol)
            for i in range(n):
                res += log(self.I[i])           # I = 0 -> log = -inf -> nll = inf
                if self.I[i] > 0.0:
                    err += self.ERR[i] / self.I[i]

        return -res, err