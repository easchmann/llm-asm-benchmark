#include <math.h>

/*
 * jacobi2d: performs tsteps iterations of the 5-point Jacobi stencil on
 * an n x n grid. Interior elements only (1 <= i, j <= n-2); the border
 * rows and columns of both A and B are fixed boundary values.
 *
 * Each time step does two sweeps, exactly as the reference code:
 *   1) B <- average of A's 5-point stencil (using current A)
 *   2) A <- average of B's 5-point stencil (using the new B)
 *
 * A and B are n x n row-major matrices; element (i, j) is at i*n + j.
 * n >= 3 and tsteps >= 1 are guaranteed at call time.
 */

void jacobi2d(long tsteps, long n, double *A, double *B)
{
    const double c = 0.2;

    for (long t = 0; t < tsteps; t++) {
        /* Sweep 1: B[i][j] = avg of A at (i,j) and its 4 neighbours. */
        for (long i = 1; i < n - 1; i++) {
            const double *ap = A + (long)i * n;
            double *bp = B + (long)i * n;
            for (long j = 1; j < n - 1; j++) {
                bp[j] = c * (ap[j] + ap[j - 1] + ap[j + 1]
                            + ap[j + n] + ap[j - n]);
            }
        }

        /* Sweep 2: A[i][j] = avg of B (just updated) and its 4 neighbours. */
        for (long i = 1; i < n - 1; i++) {
            const double *bp = B + (long)i * n;
            double *ap = A + (long)i * n;
            for (long j = 1; j < n - 1; j++) {
                ap[j] = c * (bp[j] + bp[j - 1] + bp[j + 1]
                            + bp[j + n] + bp[j - n]);
            }
        }
    }
}
