/*
 * jacobi2d.c
 *
 * void jacobi2d(long tsteps, long n, double *A, double *B);
 *
 * A and B hold n x n matrices in row-major order; element (i,j) lives at
 * index i*n + j.  Both arrays are in/out, but only the interior
 * (1 <= i, j <= n-2) is written: the border rows and columns are fixed
 * boundary values and are read only.  A and B never overlap.
 *
 * One timestep consists of two complete sweeps, B <- f(A) and A <- f(B), with
 *
 *   f(X)[i][j] = 0.2 * ( X[i][j]   + X[i][j-1] + X[i][j+1]
 *                        + X[i+1][j] + X[i-1][j] ).
 *
 * A sweep only reads its source buffer and only writes its destination buffer,
 * so each sweep is a dependency-free streaming loop over a 5-point stencil.
 * The evaluation order of the reference (left-to-right accumulation of the five
 * terms followed by a single multiplication by 0.2) is kept verbatim, so the
 * floating point results are bit-identical to the naive implementation.
 *
 * Inner loops use plain indexed loads through pre-computed row-window pointers
 * (no index arithmetic inside the loop), which lets GCC auto-vectorise the
 * stencil; locality is guaranteed by the row-major sliding window.
 */

static void jacobi_sweep(const double * restrict src,
                         double * restrict dst,
                         long n)
{
    const long jmax = n - 1;          /* first index past the interior columns */

    const double *up    = src;        /* row i-1                               */
    const double *row   = src + n;    /* row i     (centre of the stencil)     */
    const double *left  = row - 1;    /* row i,    column j-1                  */
    const double *right = row + 1;    /* row i,    column j+1                  */
    const double *down  = row + n;    /* row i+1                               */
    double *out = dst + n;            /* row i of the destination              */

    for (long i = 1; i < jmax; ++i) {
        for (long j = 1; j < jmax; ++j)
            out[j] = 0.2 * (row[j] + left[j] + right[j] + down[j] + up[j]);

        /* slide the five-row window down by one row */
        up    += n;
        row   += n;
        left  += n;
        right += n;
        down  += n;
        out   += n;
    }
}

void jacobi2d(long tsteps, long n, double *A, double *B)
{
    for (long t = 0; t < tsteps; ++t) {
        jacobi_sweep(A, B, n);       /* B <- f(A) */
        jacobi_sweep(B, A, n);       /* A <- f(B) */
    }
}
