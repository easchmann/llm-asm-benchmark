#include <stddef.h>

/* Compute one Jacobi sweep: dst[i][j] = 0.2 * (src[i][j] + src[i][j-1]
   + src[i][j+1] + src[i-1][j] + src[i+1][j]) for interior points.
   src and dst must not overlap. Border elements of dst are untouched. */
static void jacobi_sweep(long n, const double *restrict src, double *restrict dst)
{
    for (long i = 1; i < n - 1; i++) {
        const double *restrict up    = src + (i - 1) * n;
        const double *restrict mid   = src + i * n;
        const double *restrict down  = src + (i + 1) * n;
        double *restrict out         = dst + i * n;

        for (long j = 1; j < n - 1; j++) {
            out[j] = 0.2 * (mid[j] + mid[j - 1] + mid[j + 1]
                            + down[j] + up[j]);
        }
    }
}

void jacobi2d(long tsteps, long n, double *A, double *B)
{
    /* Both sweeps run every timestep exactly as in the reference kernel:
       B is updated from A, then A is updated from B. */
    for (long t = 0; t < tsteps; t++) {
        jacobi_sweep(n, A, B);
        jacobi_sweep(n, B, A);
    }
}
