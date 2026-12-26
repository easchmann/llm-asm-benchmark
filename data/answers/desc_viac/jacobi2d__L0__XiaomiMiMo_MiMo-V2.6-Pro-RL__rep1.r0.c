/*
 * jacobi2d.c -- two 5-point Jacobi sweeps per time step.
 *
 * Memory layout: A and B are n x n row-major matrices, element (i,j) lives at
 * index i*n + j.  Both arrays are input and output; only the interior points
 * (1 <= i,j <= n-2) are written, the border rows and columns hold fixed
 * boundary values and are never modified.  A and B never overlap, n >= 3.
 *
 * Per time step the algorithm performs
 *
 *   B(i,j) = 0.2 * ( A(i,j) + A(i,j-1) + A(i,j+1) + A(i+1,j) + A(i-1,j) )
 *   A(i,j) = 0.2 * ( B(i,j) + B(i,j-1) + B(i,j+1) + B(i+1,j) + B(i-1,j) )
 *
 * The stencil of a row only touches the rows i-1, i and i+1 of its source
 * matrix.  Hence the second sweep of row i is ready to run as soon as the
 * first sweep has produced the rows i-1, i and i+1 of B, i.e. at most two rows
 * after that row of the first sweep.  The two sweeps of a time step are fused
 * with exactly this distance of two rows:
 *
 *     fwd(1) fwd(2) | bwd(1) fwd(3) | bwd(2) fwd(4) | ... | bwd(last-1) bwd(last)
 *
 * Resulting order of writes is identical to the plain two-loop form, so the
 * produced values are exactly the same, but B is reused from cache by the
 * second sweep instead of being re-read from main memory.
 */

/* One sweep of the 5-point stencil: writes rows of "out" from rows rm1, r0,
 * rp1 of another matrix.  Only columns 1..n-2 of the row are touched. */
static inline void
jacobi_sweep(const double * restrict rm1,
             const double * restrict r0,
             const double * restrict rp1,
             double       * restrict out,
             long n)
{
    long j;

    /* Same operand order as the reference:
     * out[j] = 0.2 * (r0[j] + r0[j-1] + r0[j+1] + rp1[j] + rm1[j]) */
    for (j = 1; j < n - 1; ++j)
        out[j] = 0.2 * (r0[j] + r0[j-1] + r0[j+1] + rp1[j] + rm1[j]);
}

void
jacobi2d(long tsteps, long n, double *A, double *B)
{
    double * restrict a = A;
    double * restrict b = B;
    const long row  = n;      /* one matrix row, in elements */
    const long last = n - 2;  /* index of the last interior row */
    long t, i;

    if (tsteps < 1 || n < 3)
        return;

    for (t = 0; t < tsteps; ++t) {

        /* ---- pipeline warm-up: forward rows 1 and 2 (rows 0..i+1 are the
         *      rows the backward sweep of row 1 will need)          ---- */
        jacobi_sweep(a, a + row, a + 2 * row, b + row, n);              /* fwd(1) */
        if (last >= 2)
            jacobi_sweep(a + row, a + 2 * row, a + 3 * row,
                         b + 2 * row, n);                               /* fwd(2) */

        /* ---- steady state: backward row i and forward row i+2 ----
         * backward(i) reads B(i-1,i,i+1)  -> all already produced
         * forward(i+2) reads A(i+1,i+2,i+3), while backward(i) only writes
         * A(i), so no live data is clobbered.                        */
        for (i = 1; i + 2 <= last; ++i) {
            jacobi_sweep(b + (i - 1) * row, b + i * row, b + (i + 1) * row,
                         a + i * row, n);
            jacobi_sweep(a + (i + 1) * row, a + (i + 2) * row, a + (i + 3) * row,
                         b + (i + 2) * row, n);
        }

        /* ---- pipeline drain: the two trailing backward rows ---- */
        for (; i <= last; ++i)
            jacobi_sweep(b + (i - 1) * row, b + i * row, b + (i + 1) * row,
                         a + i * row, n);
    }
}
