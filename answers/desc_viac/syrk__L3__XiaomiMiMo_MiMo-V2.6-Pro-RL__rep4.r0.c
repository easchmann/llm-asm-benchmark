/*
 * syrk:  C := alpha * A * A^T + beta * C   (lower triangle of C, incl. diagonal)
 *
 *   C : n x n, row-major, element (i,j) at C[i*n + j]
 *   A : n x m, row-major, element (i,k) at A[i*m + k]
 *
 * Only entries with j <= i are written; entries above the diagonal are left
 * untouched.  C and A do not overlap.  n, m >= 1.
 */

void syrk(long n, long m, double alpha, double beta, double *C, const double *A)
{
    long i, j, k;
    const int beta_is_zero = (beta == 0.0);

    /* alpha == 0:  C := beta * C on the lower triangle (A is not referenced). */
    if (alpha == 0.0) {
        if (beta_is_zero) {
            for (i = 0; i < n; ++i) {
                double *ci = C + i * n;
                for (j = 0; j <= i; ++j) {
                    ci[j] = 0.0;
                }
            }
        } else {
            for (i = 0; i < n; ++i) {
                double *ci = C + i * n;
                for (j = 0; j <= i; ++j) {
                    ci[j] *= beta;
                }
            }
        }
        return;
    }

    for (i = 0; i < n; ++i) {
        const double *ai = A + i * m;
        double *ci = C + i * n;

        for (j = 0; j <= i; ++j) {
            const double *aj = A + j * m;
            double s0 = 0.0, s1 = 0.0, s2 = 0.0, s3 = 0.0, s = 0.0;

            /* dot(ai, aj) over the m columns, four independent accumulators */
            for (k = 0; k + 3 < m; k += 4) {
                s0 += ai[k]     * aj[k];
                s1 += ai[k + 1] * aj[k + 1];
                s2 += ai[k + 2] * aj[k + 2];
                s3 += ai[k + 3] * aj[k + 3];
            }
            for (; k < m; ++k) {
                s += ai[k] * aj[k];
            }
            s += (s0 + s1) + (s2 + s3);

            s *= alpha;
            if (!beta_is_zero) {
                s += beta * ci[j];
            }
            ci[j] = s;
        }
    }
}
