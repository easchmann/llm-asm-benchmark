/*
 * heat3d.c -- 3D heat-equation stencil (7-point Laplacian with factor 0.125).
 *
 * A and B are n x n x n arrays with the last index fastest:
 *     element (i, j, k) is at index ((i * n) + j) * n + k.
 *
 * Boundary elements (any index equal to 0 or n-1) are never written.
 * Each of the tsteps time steps first derives the interior of B from A,
 * then the interior of A from B.
 *
 * Implementation notes:
 *   - "restrict" expresses the guaranteed non-overlap of A and B, which
 *     lets the compiler auto-vectorize the innermost loops.
 *   - The two half steps of a time step are fused plane by plane:
 *     B plane p depends only on the *old* A planes p-1, p and p+1, so
 *     once B planes 1 .. i+1 exist, A plane i may be overwritten.  We
 *     keep a two-plane lead -- at iteration i we first produce B plane
 *     i+2 (A plane i is still old at that point), then update A plane i.
 *     The freshly written B planes are still cache resident when the A
 *     update consumes them, avoiding a second full sweep over memory.
 *   - The floating-point expression in each stencil is written exactly
 *     as specified, so the results are bit-identical to the reference
 *     loop nest when compiled without fast-math reassociation.
 */

#define AT(X, i, j, k) ((X)[(((i) * n + (j)) * n + (k))])

void heat3d(long tsteps, long n, double *A, double *B)
{
    double *restrict a = A;   /* A and B are specified not to overlap */
    double *restrict b = B;

    const long lo = 1;        /* first interior index along any axis  */
    const long hi = n - 2;    /* last interior index along any axis   */

    for (long t = 0; t < tsteps; t++) {
        /* Prologue: produce B planes 1 and 2 (as far as they are interior). */
        for (long i = lo; i <= hi && i <= 2; i++)
            for (long j = lo; j <= hi; j++)
                for (long k = lo; k <= hi; k++)
                    AT(b, i, j, k) =
                          0.125 * (AT(a, i + 1, j, k) - 2.0 * AT(a, i, j, k) + AT(a, i - 1, j, k))
                        + 0.125 * (AT(a, i, j + 1, k) - 2.0 * AT(a, i, j, k) + AT(a, i, j - 1, k))
                        + 0.125 * (AT(a, i, j, k + 1) - 2.0 * AT(a, i, j, k) + AT(a, i, j, k - 1))
                        + AT(a, i, j, k);

        /* Steady state: B runs two planes ahead of A. */
        for (long i = lo; i <= hi; i++) {
            const long i2 = i + 2;

            /* B plane i2 reads only A planes i2-1 .. i2+1, none of which
               has been overwritten yet in this time step. */
            if (i2 <= hi)
                for (long j = lo; j <= hi; j++)
                    for (long k = lo; k <= hi; k++)
                        AT(b, i2, j, k) =
                              0.125 * (AT(a, i2 + 1, j, k) - 2.0 * AT(a, i2, j, k) + AT(a, i2 - 1, j, k))
                            + 0.125 * (AT(a, i2, j + 1, k) - 2.0 * AT(a, i2, j, k) + AT(a, i2, j - 1, k))
                            + 0.125 * (AT(a, i2, j, k + 1) - 2.0 * AT(a, i2, j, k) + AT(a, i2, j, k - 1))
                            + AT(a, i2, j, k);

            /* B planes i-1, i and i+1 are all complete, so A plane i
               (plus the fixed boundaries read through j-1/j+1/k-1/k+1)
               can now be updated; it will not be needed again this step. */
            for (long j = lo; j <= hi; j++)
                for (long k = lo; k <= hi; k++)
                    AT(a, i, j, k) =
                          0.125 * (AT(b, i + 1, j, k) - 2.0 * AT(b, i, j, k) + AT(b, i - 1, j, k))
                        + 0.125 * (AT(b, i, j + 1, k) - 2.0 * AT(b, i, j, k) + AT(b, i, j - 1, k))
                        + 0.125 * (AT(b, i, j, k + 1) - 2.0 * AT(b, i, j, k) + AT(b, i, j, k - 1))
                        + AT(b, i, j, k);
        }
    }
}

#undef AT
