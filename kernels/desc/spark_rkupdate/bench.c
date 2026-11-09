#include "hydro_bench.h"

void spark_rkupdate(long n, const double *s0, double *s, const double *flux, double dt, double dx, double c1,
                    double c2, double c3, double smalldens, double smalle);
void ref_spark_rkupdate(long n, const double *s0, double *s, const double *flux, double dt, double dx, double c1,
                        double c2, double c3, double smalldens, double smalle);

static long n;
static double *s0, *s, *flux;

static void setup(int large)
{
    n = bench_cells(large);
    double *q = bench_state("q", n);
    s0 = darr("s0", 6 * n, IN);
    s = darr("s", 6 * n, INOUT);
    for (long i = 0; i < n; i++) {
        const double *c = q + 7 * i;
        double e = c[RHOE] / c[DENS];
        double v[6] = {c[DENS], c[VELX], c[VELY], c[VELZ],
                       e + 0.5 * (c[VELX] * c[VELX] + c[VELY] * c[VELY] + c[VELZ] * c[VELZ]), e};
        memcpy(s0 + 6 * i, v, sizeof v);
        for (int k = 0; k < 6; k++)   /* the intermediate stage state differs from s0 by up to 1% */
            s[6 * i + k] = v[k] * (1 + 0.01 * ((i + k) % 7 - 3) / 3);
    }
    flux = darr("flux", 5 * (n + 1), IN);
    for (long i = 0; i < 5 * (n + 1); i++)   /* changes of about 1% per step, rarely reaching the floors */
        flux[i] *= 0.01;
    batchable = 0;   /* s is updated in place */
}

static void call(int ref)
{
    double dx = 1.0 / n, dt = 0.1 * dx;
    if (ref)
        ref_spark_rkupdate(n, s0, s, flux, dt, dx, 0.75, 0.25, 0.25, 1e-12, 1e-10);   /* SSP-RK3 stage 2 */
    else
        CALL(spark_rkupdate, n, s0, s, flux, dt, dx, 0.75, 0.25, 0.25, 1e-12, 1e-10);
}
