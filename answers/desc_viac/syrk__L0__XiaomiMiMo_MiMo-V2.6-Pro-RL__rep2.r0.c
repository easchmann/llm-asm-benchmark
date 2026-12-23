/*
 * syrk(long n, long m, double alpha, double beta, double *C, const double *A)
 *
 * C := alpha * A * A^T + beta * C, with A an n x m matrix (row-major) and
 * C an n x n matrix (row-major).  Only the lower triangle of C (j <= i) is
 * read / written; the entries above the diagonal are left untouched.
 *
 * For every element (i, j), j <= i, the operations are applied in exactly the
 * order given by the reference code:
 *
 *      c = beta * C[i,j];
 *      for (k = 0; k < m; k++) c += alpha * A[i,k] * A[j,k];
 *
 * The only transformations are (a) the scale-by-beta pass is done first for
 * the whole matrix (independent per element), (b) the k-loop is split into
 * consecutive panels of columns of A so that one panel is kept in cache while
 * several rows of C are updated, and (c) four columns of C are accumulated
 * concurrently to give the CPU several independent accumulators.  None of
 * this changes the sequence of floating point operations per element.
 */
void syrk(long n, long m, double alpha, double beta, double *C, const double *A)
{
    double * restrict c = C;
    const double * restrict a = A;

    /* ---- 1) scale the lower triangle of C by beta ---- */
    for (long i = 0; i < n; i++) {
        double *ci = c + i * n;
        for (long j = 0; j <= i; j++)
            ci[j] *= beta;
    }

    /* ---- 2) C(0:n,0:n) += alpha * A * A^T on the lower triangle ---- */
    const long KB = 256;                 /* width of one column panel of A */

    for (long kk = 0; kk < m; kk += KB) {
        const long kend = (kk + KB < m) ? (kk + KB) : m;

        for (long i = 0; i < n; i++) {
            double * restrict ci = c + i * n;
            const double * restrict ai = a + i * m;

            long j = 0;

            /* four independent columns of C at a time */
            for (; j + 3 <= i; j += 4) {
                const double * restrict a0 = a + (j + 0) * m;
                const double * restrict a1 = a + (j + 1) * m;
                const double * restrict a2 = a + (j + 2) * m;
                const double * restrict a3 = a + (j + 3) * m;

                double s0 = ci[j    ];
                double s1 = ci[j + 1];
                double s2 = ci[j + 2];
                double s3 = ci[j + 3];

                for (long k = kk; k < kend; k++) {
                    const double t = alpha * ai[k];
                    s0 += t * a0[k];
                    s1 += t * a1[k];
                    s2 += t * a2[k];
                    s3 += t * a3[k];
                }

                ci[j    ] = s0;
                ci[j + 1] = s1;
                ci[j + 2] = s2;
                ci[j + 3] = s3;
            }

            /* remaining columns of the row */
            for (; j <= i; j++) {
                const double * restrict aj = a + j * m;
                double s = ci[j];

                for (long k = kk; k < kend; k++)
                    s += alpha * ai[k] * aj[k];

                ci[j] = s;
            }
        }
    }
}
