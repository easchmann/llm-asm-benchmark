/*
 * heat3d -- explicit 3-D heat equation stencil.
 *
 * Memory layout: element (i, j, k) of an n x n x n array sits at
 * index (i * n + j) * n + k  (k is the fastest varying index).
 *
 * One time step consists of two half steps:
 *      B_ij  = A_ij + 0.125 * (D_i A + D_j A + D_k A)   (from A into B)
 *      A_ij  = B_ij + 0.125 * (D_i B + D_j B + D_k B)   (from B into A)
 * where (for the i direction)
 *      D_i A = A[i+1][j][k] - 2 A[i][j][k] + A[i-1][j][k],
 * and analogously for the j and k directions.
 *
 * Only interior points 1 <= i, j, k <= n-2 are stored; every boundary
 * element of both arrays keeps its incoming value throughout.
 */

void heat3d(long tsteps, long n, double *A, double *B)
{
    const double one_eighth = 0.125;
    const long plane = n * n;   /* distance between consecutive i-planes */
    const long row   = n;       /* distance between consecutive j-rows   */
    const long last  = n - 1;   /* interior region is 1 .. n-2           */

    /* Every time step is two half steps, so run 2 * tsteps passes,
     * alternating the roles of A and B: A -> B, B -> A, A -> B, ...
     * With an even number of passes the final result ends up in A. */
    double *src = A;
    double *dst = B;

    for (long p = 0; p < 2L * tsteps; ++p) {
        double * restrict s = src;
        double * restrict d = dst;

        for (long i = 1; i < last; ++i) {
            const long ib = i * plane;

            for (long j = 1; j < last; ++j) {
                const long base = ib + j * row;

                /* Points needed by the stencil centred on this row. */
                const double *c0 = s + base;      /* (i  , j  , *) */
                const double *cm = c0 - plane;    /* (i-1, j  , *) */
                const double *cp = c0 + plane;    /* (i+1, j  , *) */
                const double *jm = c0 - row;      /* (i  , j-1, *) */
                const double *jp = c0 + row;      /* (i  , j+1, *) */
                double *d0 = d + base;

                /* Keep the k neighbours in registers: at iteration k we
                 * have c0[k-1] in a_prev, c0[k] in a_cur and load
                 * c0[k+1].  Both neighbours are boundary values at the
                 * ends of the row, which exist because n >= 3. */
                double a_prev = c0[0];
                double a_cur  = c0[1];

                for (long k = 1; k < last; ++k) {
                    const double a_next = c0[k + 1];
                    const double center = a_cur;
                    const double twice  = 2.0 * center;

                    const double di = (cp[k] - twice) + cm[k];
                    const double dj = (jp[k] - twice) + jm[k];
                    const double dk = (a_next  - twice) + a_prev;

                    d0[k] = center + one_eighth * ((di + dj) + dk);

                    a_prev = center;
                    a_cur  = a_next;
                }
            }
        }

        /* Swap the two grids for the next half step. */
        double *tmp = src;
        src = dst;
        dst = tmp;
    }
}
