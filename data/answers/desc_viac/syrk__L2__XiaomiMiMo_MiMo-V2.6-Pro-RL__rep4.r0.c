/*
 * syrk:  C := alpha * A * A^T + beta * C, lower triangle of C (j <= i).
 *
 * Memory layout (all row-major):
 *     C is n x n : C(i, j) is at C[i*n + j]
 *     A is n x m : A(i, k) is at A[i*m + k]
 *
 * Only entries with j <= i are written; everything above the diagonal is
 * left untouched.  C and A are assumed not to overlap.
 */

void syrk(long n, long m, double alpha, double beta, double *C, const double *A)
{
    if (n <= 0) {
        return;
    }

    /*
     * alpha == 0 (or an empty inner dimension) makes A irrelevant:
     * the operation degenerates to C := beta * C on the lower triangle.
     * (BLAS convention: with beta == 0 the old contents of C are ignored,
     * so that C never has to be read and stale/NaN data cannot be spread.)
     */
    if (alpha == 0.0 || m <= 0) {
        for (long i = 0; i < n; ++i) {
            double *Ci = C + i * n;
            if (beta == 0.0) {
                for (long j = 0; j <= i; ++j) {
                    Ci[j] = 0.0;
                }
            } else {
                for (long j = 0; j <= i; ++j) {
                    Ci[j] *= beta;
                }
            }
        }
        return;
    }

    const int beta_is_zero = (beta == 0.0);

    /*
     * Tiled traversal of the lower triangle.  For a fixed pair (i, j) the
     * work is a plain dot product of rows i and j of A, so both operand
     * streams are contiguous in memory.  The accumulator is updated with
     * increasing k and the update is written exactly as
     *     C(i, j) = alpha * s + beta * C(i, j),
     * which reproduces the straightforward triple loop bit for bit.
     *
     * Each entry with j <= i is visited exactly once: the j-tiles with
     * j0 >= i1 are skipped entirely, and inside a tile j runs from j0 up
     * to min(j1, i + 1).
     */
    const long nb = 64;

    for (long i0 = 0; i0 < n; i0 += nb) {
        long i1 = i0 + nb;
        if (i1 > n) {
            i1 = n;
        }

        for (long j0 = 0; j0 < i1; j0 += nb) {
            long j1 = j0 + nb;
            if (j1 > n) {
                j1 = n;
            }

            for (long i = i0; i < i1; ++i) {
                const double *Ai = A + i * m;
                double *Ci = C + i * n;

                long jend = j1;
                if (jend > i + 1) {
                    jend = i + 1;
                }

                for (long j = j0; j < jend; ++j) {
                    const double *Aj = A + j * m;
                    double s = 0.0;

                    for (long k = 0; k < m; ++k) {
                        s += Ai[k] * Aj[k];
                    }

                    if (beta_is_zero) {
                        Ci[j] = alpha * s;          /* C is not referenced */
                    } else {
                        Ci[j] = alpha * s + beta * Ci[j];
                    }
                }
            }
        }
    }
}
