/* The Fortran baselines of the performance runs: an entry point with the kernel's C signature that
 * calls the original Flash-X routine (Spark, or NewImpl with -DNI) through a bind(C) wrapper that
 * copies the pencil into Flash-X arrays.  Select the kernel with -DK_<kernel>; link with
 * hydro/build/O2/liboracle.a -lgfortran.
 *   default  the timing wrappers fp_* (hydro/oracle/spark_perf.F90, ni_perf.F90-mc): Flash-X
 *            arrays allocated once, read-only inputs copied in only when n or an input pointer
 *            changes (bench.h never writes IN arrays and restores INOUT ones before each call),
 *            in/out state on every call
 *   -DASIS   the oracle wrappers fo_* as used for verification: allocate and copy on every call
 * The wrappers also take the specific internal energy RHOE/DENS (unused by the outputs); it is
 * computed here into a buffer kept between calls, again only for a new pencil. */
#include <stdlib.h>

#ifdef NI
#define IMPL(k) ni_##k
#else
#define IMPL(k) spark_##k
#endif
#ifdef ASIS
#define FO_(k, ...) fo_##k(__VA_ARGS__)
#define DECL_(ret, k, ...) ret fo_##k(__VA_ARGS__)
#else
#define FO_(k, ...) fp_##k(__VA_ARGS__, fresh)
#define DECL_(ret, k, ...) ret fp_##k(__VA_ARGS__, long)
#endif
#define FO(k, ...) FO_(k, __VA_ARGS__)   /* expands IMPL(k) before pasting */
#define DECL(ret, k, ...) DECL_(ret, k, __VA_ARGS__)

enum { DENS, VELX, VELY, VELZ, PRES, GAMC, RHOE };

/* 1 if this call's pencil (n and the input pointers) differs from the previous call's */
static long changed(long n, const void *a, const void *b, const void *c)
{
    static long last_n = -1;
    static const void *last[3];
    long fresh = n != last_n || a != last[0] || b != last[1] || c != last[2];
    last_n = n;
    last[0] = a, last[1] = b, last[2] = c;
    return fresh;
}

static inline const double *eint(const double *q, long m, long fresh)
{
    static double *e;
    static long size;
    if (!fresh && e)
        return e;
    if (m > size) {
        free(e);
        e = malloc(m * sizeof *e);
        size = m;
    }
    for (long c = 0; c < m; c++)
        e[c] = q[7 * c + RHOE] / q[7 * c + DENS];
    return e;
}

#if defined(K_spark_flattening) || defined(K_ni_flattening)
DECL(void, IMPL(flattening), long, const double *, double *);
void IMPL(flattening)(long n, const double *q, double *flat)
{
    long fresh = changed(n, q, 0, 0);
    (void)fresh;
    FO(IMPL(flattening), n, q, flat);
}
#endif

#ifdef K_spark_weno
DECL(void, IMPL(weno), long, const double *, const double *, const double *, double, double, double *, double *);
void spark_weno(long n, const double *q, const double *flat, double smalldens, double smallpres,
                double *qm, double *qp)
{
    long fresh = changed(n, q, flat, 0);
    FO(IMPL(weno), n, q, eint(q, n + 4, fresh), flat, smalldens, smallpres, qm, qp);
}
#endif

#ifdef K_spark_riemann
DECL(void, IMPL(riemann), long, const double *, const double *, const long *, long, double, double *);
void spark_riemann(long n, const double *qm, const double *qp, const long *shock, long hybrid, double tiny,
                   double *flux)
{
    long fresh = changed(n, qm, qp, shock);
    (void)fresh;
    FO(IMPL(riemann), n, qm, qp, shock, hybrid, tiny, flux);
}
#endif

#if defined(K_spark_faceflux) || defined(K_ni_faceflux)
DECL(void, IMPL(faceflux), long, const double *, const double *, const long *, long, double, double, double,
     double, double *);
#ifdef NI
#define G 3
#else
#define G 4
#endif
void IMPL(faceflux)(long n, const double *q, const long *shock, long hybrid, double tiny, double smalldens,
                    double smallpres, double cvisc, double *flux)
{
    long fresh = changed(n, q, shock, 0);
    FO(IMPL(faceflux), n, q, eint(q, n + 2 * G, fresh), shock, hybrid, tiny, smalldens, smallpres, cvisc, flux);
}
#endif

#ifdef K_spark_shockdetect
DECL(void, IMPL(shockdetect), long, const double *, double, long *);
void spark_shockdetect(long n, const double *q, double tiny, long *shock)
{
    long fresh = changed(n, q, 0, 0);
    (void)fresh;
    FO(IMPL(shockdetect), n, q, tiny, shock);
}
#endif

#ifdef K_spark_cfldt
DECL(double, IMPL(cfldt), long, const double *, double, double);
double spark_cfldt(long n, const double *q, double dx, double cfl)
{
    long fresh = changed(n, q, 0, 0);
    (void)fresh;
    return FO(IMPL(cfldt), n, q, dx, cfl);
}
#endif

#ifdef K_spark_rkupdate
DECL(void, IMPL(rkupdate), long, const double *, double *, const double *, double, double, double, double,
     double, double, double);
void spark_rkupdate(long n, const double *s0, double *s, const double *flux, double dt, double dx, double c1,
                    double c2, double c3, double smalldens, double smalle)
{
    long fresh = changed(n, s0, flux, 0);
    (void)fresh;
    FO(IMPL(rkupdate), n, s0, s, flux, dt, dx, c1, c2, c3, smalldens, smalle);
}
#endif
