/*
 * heat3d -- explicit 3D heat-equation relaxation on an n x n x n grid.
 *
 * Memory layout: element (i, j, k) of array X is at X[(i * n + j) * n + k],
 * i.e. the k index runs fastest (contiguous rows).
 *
 * One time step is two sweeps:
 *      A -> B  : interior of B written from the current contents of A
 *      B -> A  : interior of A written from the current contents of B
 * Boundary elements (i, j, k = 0 or = n-1 in any direction) are never written,
 * so both arrays keep their initial boundary values throughout.
 *
 * The floating-point expression is written in exactly the same order as the
 * reference formulation, so the produced values are bitwise identical to it
 * with a normal (non-reassociating) compilation.
 *
 * Constants:
 *   0.125 * (X[i+1] - 2*X[i] + X[i-1]) + ... + X[i]     (three directions)
 *
 * Implementation notes:
 *   - the innermost loop runs over k, the contiguous dimension, so every
 *     contiguous row is streamed once and each processor operates on 5 rows
 *     (i-1, i, i+1, j-1, j+1) with excellent cache reuse;
 *   - all index arithmetic is hoisted out of the inner loops by using
 *     precomputed row/plane pointers;
 *   - the source and destination buffers are disjoint, which is reported to
 *     the compiler with "restrict" so the inner loop can be vectorised.
 */

static void heat3d_sweep(const double *restrict src,
                         double *restrict dst,
                         long n)
{
    const long plane = n * n;   /* stride between two i-planes            */
    const long klim  = n - 1;   /* loops run for index = 1 .. n-2         */
    const double one_eighth = 0.125;
    const double two = 2.0;

    for (long i = 1; i < klim; i++) {
        double       *drow = dst + i * plane;
        const double *crow = src + i * plane;
        const double *ihi  = crow + plane;      /* (i + 1, j, k)          */
        const double *ilo  = crow - plane;      /* (i - 1, j, k)          */

        for (long j = 1; j < klim; j++) {
            double       *d   = drow + j * n;
            const double *c   = crow + j * n;
            const double *djp = c + n;          /* (i, j + 1, k)          */
            const double *djm = c - n;          /* (i, j - 1, k)          */
            const double *hip = ihi + j * n;
            const double *lop = ilo + j * n;

            for (long k = 1; k < klim; k++) {
                const double a = c[k];
                d[k] = one_eighth * (hip[k] - two * a + lop[k])
                     + one_eighth * (djp[k] - two * a + djm[k])
                     + one_eighth * (c[k + 1] - two * a + c[k - 1])
                     + a;
            }
        }
    }
}

void heat3d(long tsteps, long n, double *A, double *B)
{
    for (long t = 0; t < tsteps; t++) {
        heat3d_sweep(A, B, n);          /* A -> B */
        heat3d_sweep(B, A, n);          /* B -> A */
    }
}
