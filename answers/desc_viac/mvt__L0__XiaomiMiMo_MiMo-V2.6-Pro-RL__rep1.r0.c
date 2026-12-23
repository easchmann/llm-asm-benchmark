/*
 * mvt - two matrix-vector products sharing the same matrix A.
 *
 *   x1[i] += sum_j A[i*n + j] * y_1[j]     (row-wise dot products)
 *   x2[i] += sum_j A[j*n + i] * y_2[j]     (accumulated row-wise as an AXPY)
 *
 * A is row-major, n x n.  None of the arrays overlap, n >= 1.
 */

void mvt(long n, double *x1, double *x2, const double *y_1, const double *y_2, const double *A)
{
    /* The caller guarantees no overlap between the arrays, so these
     * locals may legally be marked restrict. */
    double * restrict x1p = x1;
    double * restrict x2p = x2;
    const double * restrict y1p = y_1;
    const double * restrict y2p = y_2;
    const double * restrict ap = A;

    long i, j;

    /* ------------------------------------------------------------------
     * Part 1: x1[i] += dot(A[i, :], y_1)
     *
     * Row i of A is contiguous, so this is a plain dot product.  Four
     * independent accumulators remove the loop-carried dependency chain
     * (and let the compiler vectorise the reduction when reassociation is
     * enabled).  The tail (< 4 elements) is folded in afterwards.
     * ------------------------------------------------------------------ */
    for (i = 0; i < n; ++i) {
        const double * restrict arow = ap + (i * n);
        double s0 = 0.0, s1 = 0.0, s2 = 0.0, s3 = 0.0;
        double s;
        long lim = n & ~3L;

        for (j = 0; j < lim; j += 4) {
            s0 += arow[j]     * y1p[j];
            s1 += arow[j + 1] * y1p[j + 1];
            s2 += arow[j + 2] * y1p[j + 2];
            s3 += arow[j + 3] * y1p[j + 3];
        }

        s = (s0 + s1) + (s2 + s3);
        for (; j < n; ++j) {
            s += arow[j] * y1p[j];
        }

        x1p[i] += s;
    }

    /* ------------------------------------------------------------------
     * Part 2: x2[i] += sum_j A[j, i] * y_2[j]
     *
     * Viewed as written this walks A by columns (stride n), which is
     * pathological for the memory hierarchy.  Instead we sweep j over the
     * rows of A (always contiguous) and treat the update as an AXPY into
     * x2 with scalar multiplier y_2[j].  Each x2[i] is still updated for
     * increasing j, exactly as in the reference computation.
     * ------------------------------------------------------------------ */
    for (j = 0; j < n; ++j) {
        const double * restrict arow = ap + (j * n);
        const double y = y2p[j];
        double * restrict xp = x2p;
        long lim = n & ~3L;
        long k;

        for (k = 0; k < lim; k += 4) {
            xp[k]     += arow[k]     * y;
            xp[k + 1] += arow[k + 1] * y;
            xp[k + 2] += arow[k + 2] * y;
            xp[k + 3] += arow[k + 3] * y;
        }
        for (; k < n; ++k) {
            xp[k] += arow[k] * y;
        }
    }
}
