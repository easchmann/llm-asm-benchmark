#ifndef DESC_NUMLIB_H
#define DESC_NUMLIB_H

/* Driver helpers for the numerical-library kernels (fft, cholesky, lu, cg): a norm-wise comparison
 * (max |got - want| / max |want| over the array, the measure of bench.h, with the test tolerance
 * RTOL), test inputs and a perturbation for the pivot-stability check of lu. */
#include "check_int.h"

static void expect_normwise(const char *name, const double *got, const double *want, long n)
{
    double err = 0, scale = 0;
    for (long i = 0; i < n; i++)
        if (fabs(want[i]) > scale)
            scale = fabs(want[i]);
    long wrong = 0, first = -1;
    for (long i = 0; i < n; i++) {
        double e = fabs(got[i] - want[i]);
        if (!(e <= err))
            err = e;
        if (!(e <= RTOL * scale + ATOL)) {
            wrong++;
            if (first < 0)
                first = i;
        }
    }
    if (wrong)
        fail("%s: %ld/%ld wrong (error above %g times the largest |expected| value %g), max abs err %g, "
             "first wrong element %s[%ld]", name, wrong, n, RTOL, scale, err, name, first);
}

/* exp(-2 pi i k / n) for k < n/2, interleaved (re, im) */
static void twiddles(double *tw, long n)
{
    const double pi = 3.14159265358979323846;
    for (long k = 0; k < n / 2; k++) {
        tw[2 * k] = cos(2 * pi * k / n);
        tw[2 * k + 1] = -sin(2 * pi * k / n);
    }
}

/* symmetric positive definite: M M^T / n + I with M from fill (entries in [-10, 10]) */
static void spd(double *A, long n, unsigned *seed)
{
    double *M = vec(n * n);
    fill(M, n * n, seed);
    for (long i = 0; i < n; i++)
        for (long j = 0; j <= i; j++) {
            double s = 0;
            for (long k = 0; k < n; k++)
                s += M[i * n + k] * M[j * n + k];
            A[i * n + j] = A[j * n + i] = s / n + (i == j);
        }
    vec_free(M);
}

/* copy of x with every value scaled by 1 + 1e-10 u, u uniform in [-1, 1] */
static double *perturbed(const double *x, long n, unsigned *seed)
{
    double *p = vec(n);
    for (long i = 0; i < n; i++)
        p[i] = x[i] * (1 + 1e-10 * (rand_r(seed) / (double)RAND_MAX * 2 - 1));
    return p;
}

#define MAX_REGEN 100

#endif
