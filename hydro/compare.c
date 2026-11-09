/* Compare the C ports of the Spark and NewImpl hydro kernels with their Fortran oracles
 * and with each other.  Link with one oracle variant (build/O2 or build/O0).
 * Output: one tab-separated line per (kernel, comparison) with
 *   max scaled error (|a-b| / max|b| of that output variable over the pencil),
 *   max element-wise relative error (|a-b|/|b|, b != 0), elements not bitwise equal,
 *   elements compared, elements with scaled error > 1e-13, NewImpl status failures,
 *   elements outside the benchmark tolerance (check.h: |a-b| <= 1e-9|b| + 1e-12), worst case. */
#include <float.h>
#include <math.h>
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>

void spark_flattening(long, const double *, double *);
void spark_weno(long, const double *, const double *, double, double, double *, double *);
void spark_riemann(long, const double *, const double *, const long *, long, double, double *);
void spark_faceflux(long, const double *, const long *, long, double, double, double, double,
                    double *);
void spark_shockdetect(long, const double *, double, long *);
double spark_cfldt(long, const double *, double, double);
void spark_rkupdate(long, const double *, double *, const double *, double, double, double,
                    double, double, double, double);
void ni_flattening(long, const double *, double *);
void ni_weno(long, const double *, const double *, double, double, double *, double *);
void ni_riemann(long, const double *, const double *, const long *, long, double, double *);
void ni_faceflux(long, const double *, const long *, long, double, double, double, double,
                 double *);
void ni_shockdetect(long, const double *, double, long *);
double ni_cfldt(long, const double *, double, double);
void ni_rkupdate(long, const double *, double *, const double *, double, double, double,
                 double, double, double, double);

void fo_spark_flattening(long, const double *, double *);
void fo_spark_weno(long, const double *, const double *, const double *, double, double,
                   double *, double *);
void fo_spark_riemann(long, const double *, const double *, const long *, long, double,
                      double *);
void fo_spark_faceflux(long, const double *, const double *, const long *, long, double, double,
                       double, double, double *);
void fo_spark_shockdetect(long, const double *, double, long *);
double fo_spark_cfldt(long, const double *, double, double);
void fo_spark_rkupdate(long, const double *, double *, const double *, double, double, double,
                       double, double, double, double);
void fo_ni_flattening(long, const double *, double *);
void fo_ni_weno(long, const double *, const double *, const double *, double, double, double *,
                double *);
void fo_ni_riemann(long, const double *, const double *, const long *, long, double, double *);
void fo_ni_faceflux(long, const double *, const double *, const long *, long, double, double,
                    double, double, double *);
void fo_ni_shockdetect(long, const double *, double, long *);
double fo_ni_cfldt(long, const double *, double, double);
void fo_ni_rkupdate(long, const double *, double *, const double *, double, double, double,
                    double, double, double, double);
extern int fo_ni_status;

enum { DENS, VELX, VELY, VELZ, PRES, GAMC, RHOE };
#define GM 4                /* guard cells of the generated pencil */
#define NSCEN 6
static const char *scen_name[NSCEN] = { "smooth", "piecewise", "strong-shock", "supersonic",
                                        "low-density", "noise" };

/* ---- random numbers ---- */
static uint64_t rs;
static uint64_t rnext(void)
{
    uint64_t z = (rs += 0x9e3779b97f4a7c15ULL);
    z = (z ^ (z >> 30)) * 0xbf58476d1ce4e5b9ULL;
    z = (z ^ (z >> 27)) * 0x94d049bb133111ebULL;
    return z ^ (z >> 31);
}
static double U(double a, double b) { return a + (b - a) * ((rnext() >> 11) * 0x1p-53); }
static double LU(double a, double b) { return exp(U(log(a), log(b))); }
static long R(long k) { return (long)(rnext() % (uint64_t)k); }

/* ---- statistics ---- */
typedef struct {
    double maxs, maxe;
    long ndiff, ntot, nbig, nfail, ntol;
    char worst[256];
} stat;

static char ctx[96];

static void acc(stat *s, const double *a, const double *b, long ne, int nv)
{
    for (int v = 0; v < nv; v++) {
        double scale = 0;
        for (long e = 0; e < ne; e++) scale = fmax(scale, fabs(b[e * nv + v]));
        for (long e = 0; e < ne; e++) {
            double x = a[e * nv + v], y = b[e * nv + v], d = fabs(x - y);
            double sc = scale > 0 ? d / scale : d;
            s->ntot++;
            if (memcmp(&x, &y, sizeof x) && !(x == 0 && y == 0)) s->ndiff++;
            if (!(sc <= 1e-13)) s->nbig++;
            if (!(d <= 1e-9 * fabs(y) + 1e-12)) s->ntol++;
            if (y != 0 && d / fabs(y) > s->maxe) s->maxe = d / fabs(y);
            if (!(sc <= s->maxs)) {
                s->maxs = isnan(sc) ? INFINITY : sc;
                snprintf(s->worst, sizeof s->worst, "%s elem %ld var %d", ctx, e, v);
            }
        }
    }
}

static void acci(stat *s, const long *a, const long *b, long ne)
{
    for (long e = 0; e < ne; e++) {
        s->ntot++;
        if (a[e] != b[e]) {
            s->ndiff++;
            s->nbig++;
            s->ntol++;
            s->maxs = 1;
            snprintf(s->worst, sizeof s->worst, "%s cell %ld", ctx, e);
        }
    }
}

static void nistatus(stat *s)
{
    if (fo_ni_status != 0) {
        s->nfail++;
        snprintf(s->worst, sizeof s->worst, "%s: NewImpl status %d", ctx, fo_ni_status);
    }
}

/* ---- conditioning: does a 1e-10 relative input perturbation move the Spark port's
 * output outside the benchmark tolerance (check.h: |a-b| <= 1e-9|b| + 1e-12)? ---- */
static uint64_t ps = 12345;
static double *pert(const double *x, long cnt)
{
    double *p = malloc(cnt * sizeof *p);
    if (!p) abort();
    uint64_t save = rs;
    rs = ps;
    for (long i = 0; i < cnt; i++) p[i] = x[i] * (1 + 1e-10 * U(-1, 1));
    ps = rs;
    rs = save;
    return p;
}

static int close_all(const double *a, const double *b, long cnt)
{
    for (long i = 0; i < cnt; i++)
        if (!(fabs(a[i] - b[i]) <= 1e-9 * fabs(b[i]) + 1e-12)) return 0;
    return 1;
}

/* ---- inputs ---- */
typedef struct {
    double r, u, v, w, p, g;
} prim;

static prim rand_prim(int scen)
{
    prim s;
    double lo = scen == 4 ? 1e-6 : 0.1;
    s.r = LU(lo, scen == 4 ? 1.0 : 10.0);
    s.p = LU(lo, scen == 4 ? 1.0 : 10.0);
    s.u = U(-2, 2);
    s.v = U(-1, 1);
    s.w = U(-1, 1);
    s.g = U(1.2, 5.0 / 3.0);
    return s;
}

/* Cells -GM..n-1+GM: q (7 primitives, RHOE = DENS*EINT) and eint. */
static void gen_state(int scen, long n, double *q, double *eint)
{
    long m = n + 2 * GM;
    prim a = rand_prim(scen), piece[8];
    long cut[8];
    int k = 1 + (int)R(5);
    double sup = scen == 3 ? (R(2) ? 1 : -1) * U(3, 6) : 0;
    for (int j = 0; j < k; j++) {
        piece[j] = rand_prim(scen);
        cut[j] = R(m);
    }
    if (scen == 2) /* converging flow with large pressure jumps */
        for (int j = 0; j < k; j++) {
            piece[j].u = 3 - 6.0 * j / k + U(-0.3, 0.3);
            piece[j].p = (j & 1) ? LU(0.01, 0.1) : LU(1, 10);
        }
    double ph[6], kk[6];
    for (int j = 0; j < 6; j++) {
        ph[j] = U(0, 6.283);
        kk[j] = 1 + R(4);
    }
    for (long c = 0; c < m; c++) {
        double x = (double)c / m;
        prim s;
        if (scen == 0) {
            s.r = a.r * (1 + 0.3 * sin(6.283 * kk[0] * x + ph[0]));
            s.p = a.p * (1 + 0.3 * sin(6.283 * kk[1] * x + ph[1]));
            s.u = a.u + 0.5 * sin(6.283 * kk[2] * x + ph[2]);
            s.v = a.v * sin(6.283 * kk[3] * x + ph[3]);
            s.w = a.w * sin(6.283 * kk[4] * x + ph[4]);
            s.g = a.g + 0.05 * sin(6.283 * kk[5] * x + ph[5]);
        } else if (scen == 5) {
            s = rand_prim(scen);
        } else {
            int j = 0;
            for (int t = 0; t < k; t++)
                if (c >= cut[t]) j = t;
            s = piece[j];
            s.r *= 1 + U(-1e-3, 1e-3);
            s.p *= 1 + U(-1e-3, 1e-3);
            s.u += U(-1e-3, 1e-3);
        }
        s.u += sup;
        double e = s.p / ((s.g - 1) * s.r) * (1 + U(-0.1, 0.1));
        double *c7 = q + 7 * c;
        c7[DENS] = s.r;  c7[VELX] = s.u;  c7[VELY] = s.v;  c7[VELZ] = s.w;
        c7[PRES] = s.p;  c7[GAMC] = s.g;
        eint[c] = e;
        c7[RHOE] = s.r * e;
    }
}

static double minvar(const double *q, long m, int v)
{
    double x = INFINITY;
    for (long c = 0; c < m; c++) x = fmin(x, q[7 * c + v]);
    return x;
}

static double pick_floor(const double *q, long m, int v)
{
    switch (R(3)) {
    case 0: return 1e-12;
    case 1: return 0.5 * minvar(q, m, v);
    default: return 2.0 * minvar(q, m, v);
    }
}

/* ---- the comparisons ---- */
/* spark port/oracle, ni port/oracle, port-port, oracle-oracle, port-port on well-conditioned cases */
enum { SO, NO, PP, OO, PPW, NCMP };
static const char *cmp_name[NCMP] = { "spark port vs spark oracle", "ni port vs ni oracle",
                                      "spark port vs ni port", "spark oracle vs ni oracle",
                                      "spark port vs ni port, well-conditioned cases" };
enum { FLAT, WENO, RIEM, SHOCK, CFL, RK, FACE, NK };
static const char *kname[NK] = { "flattening", "weno", "riemann", "shockdetect", "cfldt",
                                 "rkupdate", "faceflux" };
static stat st[NK][NCMP];
static long nill[NK];             /* ill-conditioned cases per kernel */
static stat stp[NK][NCMP][NSCEN];  /* the same per input profile */
static int cur_scen;
#define ACC(k, c, ...) (acc(&st[k][c], __VA_ARGS__), acc(&stp[k][c][cur_scen], __VA_ARGS__))
#define ACCI(k, c, ...) (acci(&st[k][c], __VA_ARGS__), acci(&stp[k][c][cur_scen], __VA_ARGS__))

static void *xmalloc(size_t n) { void *p = malloc(n); if (!p) abort(); return p; }

static void run_case(long n, int scen, uint64_t seed)
{
    long m = n + 2 * GM;
    double *q = xmalloc(7 * m * sizeof *q), *eint = xmalloc(m * sizeof *eint);
    rs = seed;
    cur_scen = scen;
    gen_state(scen, n, q, eint);
    snprintf(ctx, sizeof ctx, "n=%ld %s seed=%llu", n, scen_name[scen], (unsigned long long)seed);
#define AT(g) (q + 7 * (GM - (g)))   /* pencil pointer at cell -g */
#define EAT(g) (eint + (GM - (g)))

    /* flattening */
    double *f[4];
    for (int i = 0; i < 4; i++) f[i] = xmalloc((n + 2) * sizeof(double));
    spark_flattening(n, AT(3), f[0]);  fo_spark_flattening(n, AT(3), f[1]);
    ni_flattening(n, AT(2), f[2]);     fo_ni_flattening(n, AT(2), f[3]);
    nistatus(&st[FLAT][NO]);
    ACC(FLAT, SO, f[0], f[1], n, 1);  ACC(FLAT, NO, f[2], f[3], n, 1);
    ACC(FLAT, PP, f[2], f[0], n, 1);  ACC(FLAT, OO, f[3], f[1], n, 1);
    double *qx = pert(q, 7 * m), *tmp = xmalloc(7 * (m + 2) * sizeof(double));
#define PAT(g) (qx + 7 * (GM - (g)))
    spark_flattening(n, PAT(3), tmp);
    if (close_all(tmp, f[0], n)) ACC(FLAT, PPW, f[2], f[0], n, 1); else nill[FLAT]++;

    /* weno: flat from Spark flattening, random, or 1 */
    double *flat = xmalloc(n * sizeof *flat);
    long mode = R(3);
    for (long i = 0; i < n; i++) flat[i] = mode == 0 ? f[0][i] : mode == 1 ? U(0, 1) : 1.0;
    double sd = pick_floor(q, m, DENS), sp = pick_floor(q, m, PRES);
    double *w[8];
    for (int i = 0; i < 8; i++) w[i] = xmalloc(7 * (n + 2) * sizeof(double));
    spark_weno(n, AT(2), flat, sd, sp, w[0], w[1]);
    fo_spark_weno(n, AT(2), EAT(2), flat, sd, sp, w[2], w[3]);
    ni_weno(n, AT(2), flat, sd, sp, w[4], w[5]);
    fo_ni_weno(n, AT(2), EAT(2), flat, sd, sp, w[6], w[7]);
    nistatus(&st[WENO][NO]);
    for (int s = 0; s < 2; s++) {
        ACC(WENO, SO, w[s], w[2 + s], n, 7);  ACC(WENO, NO, w[4 + s], w[6 + s], n, 7);
        ACC(WENO, PP, w[4 + s], w[s], n, 7);  ACC(WENO, OO, w[6 + s], w[2 + s], n, 7);
    }
    {
        double *fp = pert(flat, n), *t2 = xmalloc(7 * (n + 2) * sizeof(double));
        spark_weno(n, PAT(2), fp, sd, sp, tmp, t2);
        if (close_all(tmp, w[0], 7 * n) && close_all(t2, w[1], 7 * n))
            for (int s = 0; s < 2; s++) ACC(WENO, PPW, w[4 + s], w[s], n, 7);
        else
            nill[WENO]++;
        free(fp); free(t2);
    }

    /* shockdetect */
    double tiny = R(4) ? 1e-30 : U(0.1, 2);
    long *sh[4];
    for (int i = 0; i < 4; i++) sh[i] = xmalloc((n + 2) * sizeof(long));
    spark_shockdetect(n, AT(1), tiny, sh[0]);  fo_spark_shockdetect(n, AT(1), tiny, sh[1]);
    ni_shockdetect(n, AT(1), tiny, sh[2]);     fo_ni_shockdetect(n, AT(1), tiny, sh[3]);
    nistatus(&st[SHOCK][NO]);
    ACCI(SHOCK, SO, sh[0], sh[1], n);  ACCI(SHOCK, NO, sh[2], sh[3], n);
    ACCI(SHOCK, PP, sh[2], sh[0], n);  ACCI(SHOCK, OO, sh[3], sh[1], n);
    {
        long *t = xmalloc((n + 2) * sizeof *t), same = 1;
        spark_shockdetect(n, PAT(1), tiny, t);
        for (long i = 0; i < n; i++) same &= t[i] == sh[0][i];
        if (same) ACCI(SHOCK, PPW, sh[2], sh[0], n); else nill[SHOCK]++;
        free(t);
    }

    /* shock flags of cells -1..n for riemann/faceflux: detected (padded) or random */
    long *flags = xmalloc((n + 2) * sizeof *flags);
    long *det = xmalloc((n + 2) * sizeof *det);
    spark_shockdetect(n + 2, AT(2), 1e-30, det);
    mode = R(2);
    for (long i = 0; i < n + 2; i++) flags[i] = mode ? det[i] : R(10) < 3;
    long hybrid = R(2);
    double tinyr = R(4) ? 1e-30 : sqrt(minvar(q, m, DENS) * minvar(q, m, PRES)) * U(0.5, 5);

    /* riemann: face states of cells -1..n from Spark WENO, first order, or random */
    double *qm = xmalloc(7 * (n + 2) * sizeof *qm), *qp = xmalloc(7 * (n + 2) * sizeof *qp);
    mode = R(3);
    if (mode == 0) {
        double *fl2 = xmalloc((n + 2) * sizeof *fl2);
        spark_flattening(n + 2, AT(4), fl2);
        spark_weno(n + 2, AT(3), fl2, 1e-12, 1e-12, qm, qp);
        free(fl2);
    } else {
        memcpy(qm, AT(1), 7 * (n + 2) * sizeof *qm);
        memcpy(qp, AT(1), 7 * (n + 2) * sizeof *qp);
        if (mode == 2)
            for (long c = 0; c < n + 2; c++) {
                prim a = rand_prim(scen), b = rand_prim(scen);
                double sa[7] = { a.r, a.u, a.v, a.w, a.p, a.g, a.p / (a.g - 1) };
                double sb[7] = { b.r, b.u, b.v, b.w, b.p, b.g, b.p / (b.g - 1) };
                memcpy(qm + 7 * c, sa, sizeof sa);
                memcpy(qp + 7 * c, sb, sizeof sb);
            }
    }
    double *fx[4];
    for (int i = 0; i < 4; i++) fx[i] = xmalloc(5 * (n + 1) * sizeof(double));
    spark_riemann(n, qm, qp, flags, hybrid, tinyr, fx[0]);
    fo_spark_riemann(n, qm, qp, flags, hybrid, tinyr, fx[1]);
    ni_riemann(n, qm, qp, flags, hybrid, tinyr, fx[2]);
    fo_ni_riemann(n, qm, qp, flags, hybrid, tinyr, fx[3]);
    nistatus(&st[RIEM][NO]);
    ACC(RIEM, SO, fx[0], fx[1], n + 1, 5);  ACC(RIEM, NO, fx[2], fx[3], n + 1, 5);
    ACC(RIEM, PP, fx[2], fx[0], n + 1, 5);  ACC(RIEM, OO, fx[3], fx[1], n + 1, 5);
    {
        double *a = pert(qm, 7 * (n + 2)), *b = pert(qp, 7 * (n + 2));
        spark_riemann(n, a, b, flags, hybrid, tinyr, tmp);
        if (close_all(tmp, fx[0], 5 * (n + 1))) ACC(RIEM, PPW, fx[2], fx[0], n + 1, 5);
        else nill[RIEM]++;
        free(a); free(b);
    }

    /* faceflux */
    double cvisc = R(3) ? U(0, 0.2) : 0.0;
    sd = pick_floor(q, m, DENS);
    sp = pick_floor(q, m, PRES);
    spark_faceflux(n, AT(4), flags, hybrid, tinyr, sd, sp, cvisc, fx[0]);
    fo_spark_faceflux(n, AT(4), EAT(4), flags, hybrid, tinyr, sd, sp, cvisc, fx[1]);
    ni_faceflux(n, AT(3), flags, hybrid, tinyr, sd, sp, cvisc, fx[2]);
    fo_ni_faceflux(n, AT(3), EAT(3), flags, hybrid, tinyr, sd, sp, cvisc, fx[3]);
    nistatus(&st[FACE][NO]);
    ACC(FACE, SO, fx[0], fx[1], n + 1, 5);  ACC(FACE, NO, fx[2], fx[3], n + 1, 5);
    ACC(FACE, PP, fx[2], fx[0], n + 1, 5);  ACC(FACE, OO, fx[3], fx[1], n + 1, 5);
    spark_faceflux(n, PAT(4), flags, hybrid, tinyr, sd, sp, cvisc, tmp);
    if (close_all(tmp, fx[0], 5 * (n + 1))) ACC(FACE, PPW, fx[2], fx[0], n + 1, 5);
    else nill[FACE]++;

    /* cfldt (sometimes all at rest with zero pressure: no signal, huge timestep) */
    double dx = LU(1e-3, 1), cfl = U(0.1, 0.9), dt[4];
    double *qc = xmalloc(7 * n * sizeof *qc);
    memcpy(qc, AT(0), 7 * n * sizeof *qc);
    if (R(20) == 0)
        for (long c = 0; c < n; c++) qc[7 * c + VELX] = qc[7 * c + PRES] = 0;
    dt[0] = spark_cfldt(n, qc, dx, cfl);  dt[1] = fo_spark_cfldt(n, qc, dx, cfl);
    dt[2] = ni_cfldt(n, qc, dx, cfl);     dt[3] = fo_ni_cfldt(n, qc, dx, cfl);
    nistatus(&st[CFL][NO]);
    ACC(CFL, SO, &dt[0], &dt[1], 1, 1);  ACC(CFL, NO, &dt[2], &dt[3], 1, 1);
    ACC(CFL, PP, &dt[2], &dt[0], 1, 1);  ACC(CFL, OO, &dt[3], &dt[1], 1, 1);
    {
        double *a = pert(qc, 7 * n), d = spark_cfldt(n, a, dx, cfl);
        if (close_all(&d, &dt[0], 1)) ACC(CFL, PPW, &dt[2], &dt[0], 1, 1); else nill[CFL]++;
        free(a);
    }

    /* rkupdate: s0 and s from two states, random fluxes; large steps hit the floors */
    double *s0 = xmalloc(6 * n * sizeof *s0), *s[4], *fl = xmalloc(5 * (n + 1) * sizeof *fl);
    for (int i = 0; i < 4; i++) s[i] = xmalloc(6 * n * sizeof(double));
    for (long c = 0; c < n; c++) {
        double *a = q + 7 * (GM + c);
        for (int t = 0; t < 2; t++) {
            double *o = t ? s[0] + 6 * c : s0 + 6 * c;
            double vx = a[VELX] + (t ? U(-0.1, 0.1) : 0), ei = eint[GM + c] * (t ? U(0.9, 1.1) : 1);
            o[0] = a[DENS] * (t ? U(0.9, 1.1) : 1);
            o[1] = vx;  o[2] = a[VELY];  o[3] = a[VELZ];
            o[4] = ei + 0.5 * (vx * vx + a[VELY] * a[VELY] + a[VELZ] * a[VELZ]);
            o[5] = ei;
        }
    }
    double amp = R(3) ? 1 : 30;
    for (long i = 0; i < 5 * (n + 1); i++) fl[i] = amp * U(-1, 1) * (i % 5 == 4 ? 5 : 1);
    static const double coef[5][3] = { { 1, 0, 1 }, { 0.5, 0.5, 0.5 }, { 0.75, 0.25, 0.25 },
                                       { 1.0 / 3, 2.0 / 3, 2.0 / 3 }, { 0, 0, 0 } };
    long ci = R(5);
    double c1 = ci < 4 ? coef[ci][0] : U(0, 1), c2 = ci < 4 ? coef[ci][1] : U(0, 1);
    double c3 = ci < 4 ? coef[ci][2] : U(0, 1), dtr = U(0.01, 1) * dx, smalle = R(3) ? 1e-10 : 0.5;
    double sdr = R(3) ? 1e-12 : 0.5;
    for (int i = 1; i < 4; i++) memcpy(s[i], s[0], 6 * n * sizeof(double));
    double *s0x = pert(s0, 6 * n), *sx = pert(s[0], 6 * n), *flx = pert(fl, 5 * (n + 1));
    spark_rkupdate(n, s0, s[0], fl, dtr, dx, c1, c2, c3, sdr, smalle);
    fo_spark_rkupdate(n, s0, s[1], fl, dtr, dx, c1, c2, c3, sdr, smalle);
    ni_rkupdate(n, s0, s[2], fl, dtr, dx, c1, c2, c3, sdr, smalle);
    fo_ni_rkupdate(n, s0, s[3], fl, dtr, dx, c1, c2, c3, sdr, smalle);
    nistatus(&st[RK][NO]);
    ACC(RK, SO, s[0], s[1], n, 6);  ACC(RK, NO, s[2], s[3], n, 6);
    ACC(RK, PP, s[2], s[0], n, 6);  ACC(RK, OO, s[3], s[1], n, 6);
    spark_rkupdate(n, s0x, sx, flx, dtr, dx, c1, c2, c3, sdr, smalle);
    if (close_all(sx, s[0], 6 * n)) ACC(RK, PPW, s[2], s[0], n, 6); else nill[RK]++;
    free(s0x); free(sx); free(flx);

    for (int i = 0; i < 4; i++) { free(f[i]); free(sh[i]); free(fx[i]); free(s[i]); }
    for (int i = 0; i < 8; i++) free(w[i]);
    free(q); free(eint); free(flat); free(flags); free(det); free(qm); free(qp); free(qc);
    free(s0); free(fl); free(qx); free(tmp);
}

int main(int argc, char **argv)
{
    static const long sizes[] = { 1, 2, 3, 5, 8, 17, 64, 257, 1000 };
    int seeds = argc > 1 ? atoi(argv[1]) : 20;
    long ncase = 0;
    for (unsigned z = 0; z < sizeof sizes / sizeof *sizes; z++)
        for (int sc = 0; sc < NSCEN; sc++)
            for (int sd = 0; sd < seeds; sd++, ncase++)
                run_case(sizes[z], sc, 1000003ULL * (z + 1) + 7919ULL * sc + sd);
    printf("cases\t%ld\n", ncase);
    for (int k = 0; k < NK; k++) printf("ill-conditioned\t%s\t%ld\n", kname[k], nill[k]);
    for (int k = 0; k < NK; k++)
        for (int c = 0; c < NCMP; c++) {
            stat *s = &st[k][c];
            printf("%s\t%s\t%.3g\t%.3g\t%ld\t%ld\t%ld\t%ld\t%ld\t%s\n", kname[k], cmp_name[c],
                   s->maxs, s->maxe, s->ndiff, s->ntot, s->nbig, s->nfail, s->ntol, s->worst);
        }
    for (int k = 0; k < NK; k++)
        for (int c = 0; c < NCMP; c++)
            for (int sc = 0; sc < NSCEN; sc++) {
                stat *s = &stp[k][c][sc];
                printf("profile\t%s\t%s\t%s\t%.3g\t%.3g\t%ld\t%ld\t%ld\n", kname[k], cmp_name[c], scen_name[sc],
                       s->maxs, s->maxe, s->ndiff, s->ntot, s->nbig);
            }
    return 0;
}
