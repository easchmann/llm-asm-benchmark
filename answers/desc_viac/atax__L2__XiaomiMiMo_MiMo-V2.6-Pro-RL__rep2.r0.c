/*
 * atax.c --  y = A^T (A x)
 *
 *   A   : m x n matrix, row-major  (A[i][j] == A[i*n + j])
 *   x   : n elements (input)
 *   y   : n elements (output only, initial contents undefined)
 *   tmp : m elements (scratch: holds the intermediate vector A*x)
 *
 * The four arrays are guaranteed not to overlap; m, n >= 1.
 *
 * Suggested build: gcc -O3 -march=native -std=c11 -c atax.c
 */

#define ATAX_ACC 8     /* partial sums used while building A*x          */
#define ATAX_BLK 256   /* columns of A handled per pass over y          */

void atax(long m, long n, const double *A, const double *x, double *y, double *tmp)
{
    /* The caller guarantees disjoint arrays; restricted local aliases let the
     * compiler drop its runtime alias checks on these accesses. */
    const double * restrict a  = A;
    const double * restrict xv = x;
          double * restrict yv = y;
          double * restrict tv = tmp;

    long i, j, k;

    /* ---------------------------------------------------------------------
     * 1)  tmp = A * x
     *
     * A row of A is contiguous, so this streams A and x linearly.  Several
     * independent partial sums break up the accumulation dependency chain
     * (and give the auto-vectoriser independent work streams if the build
     * permits reassociation).  They are combined with a balanced tree sum,
     * which is at least as accurate as a plain sequential sum.
     * ------------------------------------------------------------------- */
    for (i = 0; i < m; ++i) {
        const double * restrict ar = a + i * n;

        double s0 = 0.0, s1 = 0.0, s2 = 0.0, s3 = 0.0;
        double s4 = 0.0, s5 = 0.0, s6 = 0.0, s7 = 0.0;

        for (j = 0; j + ATAX_ACC - 1 < n; j += ATAX_ACC) {
            s0 += ar[j + 0] * xv[j + 0];
            s1 += ar[j + 1] * xv[j + 1];
            s2 += ar[j + 2] * xv[j + 2];
            s3 += ar[j + 3] * xv[j + 3];
            s4 += ar[j + 4] * xv[j + 4];
            s5 += ar[j + 5] * xv[j + 5];
            s6 += ar[j + 6] * xv[j + 6];
            s7 += ar[j + 7] * xv[j + 7];
        }

        double s = ((s0 + s1) + (s2 + s3)) + ((s4 + s5) + (s6 + s7));
        for (; j < n; ++j)                 /* trailing columns */
            s += ar[j] * xv[j];

        tv[i] = s;
    }

    /* ---------------------------------------------------------------------
     * 2)  y = A^T * tmp
     *
     * Expressed as rank-1 updates over the rows of A, so A is read
     * contiguously (instead of striding down a column of the row-major
     * matrix).  Columns of A (= rows of A^T) are processed in blocks: for a
     * block, y and the matching slice of A stay in cache while all m rows
     * contribute to it, which keeps the y traffic at O(n) instead of O(m*n)
     * for large n.  Every y[j] accumulates the terms i = 0..m-1 in order,
     * exactly like a straightforward implementation.
     *
     * The inner loop updates independent elements of y with a scaled add of
     * contiguous vectors, which vectorises without any reassociation.
     * ------------------------------------------------------------------- */
    for (j = 0; j < n; j += ATAX_BLK) {
        long len = n - j;
        if (len > ATAX_BLK) len = ATAX_BLK;

        double * restrict yb = yv + j;

        for (k = 0; k < len; ++k)          /* y starts from 0 */
            yb[k] = 0.0;

        for (i = 0; i < m; ++i) {
            const double * restrict ab = a + i * n + j;
            const double ti = tv[i];
            double * restrict yp = yb;

            for (k = 0; k < len; ++k)
                yp[k] += ti * ab[k];
        }
    }
}
