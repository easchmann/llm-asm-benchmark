#include "bench.h"

double cg(long nx, long ny, long nz, long iters, const double *b, double *x, double *work);
double ref_cg(long nx, long ny, long nz, long iters, const double *b, double *x, double *work);

static long nx, ny, nz;
static double *b, *x, *work, *result;

static void setup(int large)
{
    nx = ny = nz = large ? 128 : 16;
    b = darr("b", nx * ny * nz, IN);
    x = darr("x", nx * ny * nz, INOUT);
    work = darr("work", 3 * nx * ny * nz, SCRATCH);
    result = darr("result", 1, OUT);
    batchable = 0;   /* x is updated in place */
}

static void call(int ref)
{
    result[0] = ref ? ref_cg(nx, ny, nz, 25, b, x, work) : CALL(cg, nx, ny, nz, 25, b, x, work);
}
