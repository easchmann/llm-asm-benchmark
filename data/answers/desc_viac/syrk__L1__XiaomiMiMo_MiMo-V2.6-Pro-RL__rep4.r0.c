/*
 * syrk -- symmetric rank-k update (lower triangle only)
 *
 *   for each i in [0, n):
 *     for each j in [0, i]:
 *       C[i][j] <- beta * C[i][j] + alpha * sum_k A[i][k] * A[j][k]
 *
 * Row-major storage: C is n x n (element (i,j) at C[i*n + j]),
 * A is n x m (element (i,k) at A[i*m + k]).
 *
 * Only the entries with j <= i of C are written; everything above the
 * diagonal is left untouched.  C and A must not overlap.  Summation over k
 * is performed in ascending k order, matching the defining formula.
 */

void syrk(long n, long m, double alpha, double beta, double *C, const double *A)
{
    long i, j, k;

    for (i = 0; i < n; ++i) {
        double *Ci = C + i * n;
        const double *Ai = A + i * m;

        for (j = 0; j <= i; ++j) {
            const double *Aj = A + j * m;
            double s = 0.0;

            /* Sequential sum in k; the manual unrolling does not change the
             * order of the additions. */
            for (k = 0; k + 3 < m; k += 4) {
                s += Ai[k    ] * Aj[k    ];
                s += Ai[k + 1] * Aj[k + 1];
                s += Ai[k + 2] * Aj[k + 2];
                s += Ai[k + 3] * Aj[k + 3];
            }
            for (; k < m; ++k) {
                s += Ai[k] * Aj[k];
            }

            /* Only the lower triangle, including the diagonal, is updated. */
            Ci[j] = beta * Ci[j] + alpha * s;
        }
    }
}
