/*  syrk.c
 *
 *  void syrk(long n, long m, double alpha, double beta,
 *            double *C, const double *A);
 *
 *  C <- beta * C + alpha * A * A^T      (lower triangle of C, j <= i)
 *
 *  C : n x n, row-major  (element (i,j) at C[i*n + j])
 *  A : n x m, row-major  (element (i,k) at A[i*m + k])
 *
 *  Implementation note: the i, j and k dimensions are tiled with small
 *  blocks so that the working set stays in cache; each block of A(i) and
 *  A(j) is streamed once and reused for every dot product of the tile.
 *  The i and j tiles use the same block size, which guarantees that the
 *  nested loops see every pair (i, j) with j <= i exactly once.
 *  The final update of C is done with a single expression, so the result
 *  is  beta * C[i][j] + alpha * sum_k A[i][k] * A[j][k].
 */

#define IB  16    /* tile size in the i and j directions (equal is required) */
#define KB 256    /* tile size in the k direction */

void syrk(long n, long m, double alpha, double beta,
          double *C, const double *A)
{
    long i0, i1, j0, j1, k0, k1, len, jlim, i, j, k;
    double acc[IB * IB];

    if (n <= 0)
        return;

    /* Nothing to accumulate: C <- beta * C on the lower triangle. */
    if (alpha == 0.0) {
        for (i = 0; i < n; ++i) {
            double *Ci = C + i * n;
            for (j = 0; j <= i; ++j)
                Ci[j] = beta * Ci[j];
        }
        return;
    }

    for (i0 = 0; i0 < n; i0 += IB) {
        i1 = (n - i0 < IB) ? n : i0 + IB;

        /* j-tiles that can contain a column j <= i0 */
        for (j0 = 0; j0 <= i0; j0 += IB) {
            j1 = (n - j0 < IB) ? n : j0 + IB;

            /* acc <- 0 on the used part of the tile */
            for (i = 0; i < i1 - i0; ++i) {
                double *ac = acc + i * IB;
                for (j = 0; j < j1 - j0; ++j)
                    ac[j] = 0.0;
            }

            for (k0 = 0; k0 < m; k0 += KB) {
                k1 = (m - k0 < KB) ? m : k0 + KB;
                len = k1 - k0;

                for (i = i0; i < i1; ++i) {
                    const double *Ai = A + i * m + k0;
                    double *ac = acc + (i - i0) * IB;

                    /* only columns j <= i of the lower triangle */
                    jlim = i + 1;
                    if (jlim > j1)
                        jlim = j1;

                    for (j = j0; j < jlim; ++j) {
                        const double *Aj = A + j * m + k0;
                        double s0 = 0.0, s1 = 0.0, s2 = 0.0, s3 = 0.0;
                        double s;

                        for (k = 0; k + 3 < len; k += 4) {
                            s0 += Ai[k]     * Aj[k];
                            s1 += Ai[k + 1] * Aj[k + 1];
                            s2 += Ai[k + 2] * Aj[k + 2];
                            s3 += Ai[k + 3] * Aj[k + 3];
                        }
                        s = (s0 + s1) + (s2 + s3);
                        for (; k < len; ++k)
                            s += Ai[k] * Aj[k];

                        ac[j - j0] += s;
                    }
                }
            }

            /* C[i,j] <- beta * C[i,j] + alpha * acc[i,j] */
            for (i = i0; i < i1; ++i) {
                double *Ci = C + i * n;
                const double *ac = acc + (i - i0) * IB;

                jlim = i + 1;
                if (jlim > j1)
                    jlim = j1;

                for (j = j0; j < jlim; ++j)
                    Ci[j] = beta * Ci[j] + alpha * ac[j - j0];
            }
        }
    }
}
