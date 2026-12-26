#ifndef DESC_HYDRO_BENCH_H
#define DESC_HYDRO_BENCH_H

/* Benchmark inputs for the hydro kernels, n = 4096 cells (small) or 2^20 cells (large): a pencil
 * of 256-cell blocks, each one of the smooth, tube, shock, supersonic, vortex, contact and sod
 * scenarios of hydro.h in turn, so that every block holds smooth flow, jumps or both and the
 * shock, sonic and contact branches of the kernels run throughout the pencil. */

#include "bench.h"
#include "hydro.h"

static long bench_cells(int large)
{
    return large ? 1L << 20 : 4096;
}

#define BLOCK 256
static const int BENCH_SCENARIO[] = {SMOOTH, TUBE, STRONG, SUPERSONIC, VORTEX, CONTACT, SOD};

/* m cells of 7 primitives in array "name" */
static double *bench_state(const char *name, long m)
{
    unsigned seed = 4242;
    double *q = darr(name, 7 * m, IN);
    for (long c = 0, b = 0; c < m; c += BLOCK, b++)
        hydro_state(q + 7 * c, m - c < BLOCK ? m - c : BLOCK, BENCH_SCENARIO[b % 7], &seed);
    return q;
}

/* shock flags of m cells in array "name": compression with a pressure jump of half the smaller
 * neighbouring pressure (the shock detector's rule), cells 0 and m-1 unflagged */
static long *bench_shocks(const char *name, const double *q, long m)
{
    long *s = larr(name, m, IN);
    for (long i = 0; i < m; i++) {
        const double *l = q + 7 * (i - 1), *r = q + 7 * (i + 1);
        double p = i > 0 && i < m - 1 ? (l[PRES] < r[PRES] ? l[PRES] : r[PRES]) : 0;
        s[i] = i > 0 && i < m - 1 && fabs(r[PRES] - l[PRES]) >= 0.5 * p && r[VELX] < l[VELX];
    }
    return s;
}

#endif
