#include <math.h>

/*
 * jacobi2d: performs tsteps iterations of a 5-point Jacobi stencil on an
 * n x n grid. Interior elements only; borders of A and B stay fixed.
 *
 * The reference code alternates two sweeps per time step:
 *   B <- avg(A), then A <- avg(B).
 * This is exactly a ping-pong update: each sweep reads the array whose
 * data is one step older and writes the other array. Instead of doing
 * two full sweeps per time step, we do one sweep per time step and swap
 * the roles of the two pointers afterwards.
 *
 * Invariant: after k sweeps (and k pointer swaps), the array originally
 * named A holds the state after (k mod 2 == 0 ? k : k-1) steps and the
 * array originally named B holds the state after
 * (k mod 2 == 1 ? k : k-1) steps — identical to the reference code's
 * result for both arrays. Since the borders are never written, the
 * fixed boundary values remain in their original arrays throughout.
 *
 * Note that we never need math.h here; the include is harmless.
 */

void jacobi2d(long tsteps, long n, double *A, double *B)
{
    const double c = 0.2;
    double *p = A; /* holds the older state (source of the sweep)  */
    double *q = B; /* holds the older-1 state (destination)        */

    for (long t = 0; t < tsteps; t++) {
        /* One sweep: q[i][j] = avg of p[i][j] and its 4 neighbours.
         * Only interior points 1 <= i, j <= n-2 are written.       */
        for (long i = 1; i < n - 1; i++) {
            const double *pr = p + (long)i * n;
            double *qr = q + (long)i * n;
            for (long j = 1; j < n - 1; j++) {
                qr[j] = c * (pr[j] + pr[j - 1] + pr[j + 1]
                            + pr[j + n] + pr[j - n]);
            }
        }

        /* Ping-pong: swap roles so the freshly written array becomes
         * the source for the next sweep.                           */
        double *tmp = p;
        p = q;
        q = tmp;
    }
}
