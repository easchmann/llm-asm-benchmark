/* ------------------------------------------------------------------ *
 *  trmm
 *
 *      void trmm(long m, long n, double alpha, const double *A, double *B);
 *
 *  Computes the operation   B := alpha * A^T * B   in place.
 *
 *  A : m x m, row-major, unit lower triangular.
 *      Only entries with row index k > column index i (A[k*m + i]) are
 *      read.  The diagonal is implicitly 1 and every other entry is
 *      ignored (its value is irrelevant, it may even be a NaN/Inf trap).
 *  B : m x n, row-major, overwritten with the result.
 *
 *  Row i of the product is
 *
 *      (A^T B)[i][j] = B[i][j] + sum_{k>i} A[k][i] * B[k][j],
 *
 *  so processing the rows of B from top to bottom is safe in place: a
 *  row is only read while it is still untouched, and the results of the
 *  rows already written are never used again.
 * ------------------------------------------------------------------ */

void trmm(long m, long n, double alpha, const double *A, double *B)
{
    if (m <= 0 || n <= 0) return;

    const double * restrict Ar = A;
    double * restrict Br = B;

    const int alpha_is_one = (alpha == 1.0);

    /* Column blocking: process jblk columns at a time so that the strip
     * of B (m rows x jblk columns) stays in cache while the whole
     * triangular transformation is applied to it.  */
    long jblk = 65536L / m;          /* ~512 KiB worth of B per strip */
    if (jblk > 64) jblk = 64;
    if (jblk <  8) jblk =  8;
    if (jblk > n)  jblk = n;

    for (long jb = 0; jb < n; jb += jblk) {
        long jend = (n - jb < jblk) ? n : jb + jblk;
        const long jlen = jend - jb;

        for (long i = 0; i < m; ++i) {
            double *bi = Br + i * n + jb;

            /* Eight columns at a time, accumulators kept in registers. */
            long j = 0;
            for (; j + 8 <= jlen; j += 8) {
                double s0 = bi[j     ], s1 = bi[j + 1],
                       s2 = bi[j + 2 ], s3 = bi[j + 3],
                       s4 = bi[j + 4 ], s5 = bi[j + 5],
                       s6 = bi[j + 6 ], s7 = bi[j + 7];

                for (long k = i + 1; k < m; ++k) {
                    const double a  = Ar[k * m + i];
                    const double *bk = Br + k * n + jb + j;

                    s0 += a * bk[0];
                    s1 += a * bk[1];
                    s2 += a * bk[2];
                    s3 += a * bk[3];
                    s4 += a * bk[4];
                    s5 += a * bk[5];
                    s6 += a * bk[6];
                    s7 += a * bk[7];
                }

                if (!alpha_is_one) {
                    s0 = alpha * s0;  s1 = alpha * s1;
                    s2 = alpha * s2;  s3 = alpha * s3;
                    s4 = alpha * s4;  s5 = alpha * s5;
                    s6 = alpha * s6;  s7 = alpha * s7;
                }

                bi[j     ] = s0;  bi[j + 1] = s1;
                bi[j + 2 ] = s2;  bi[j + 3] = s3;
                bi[j + 4 ] = s4;  bi[j + 5] = s5;
                bi[j + 6 ] = s6;  bi[j + 7] = s7;
            }

            /* Remaining 1..7 columns of the strip. */
            for (; j < jlen; ++j) {
                double s = bi[j];
                for (long k = i + 1; k < m; ++k)
                    s += Ar[k * m + i] * Br[k * n + jb + j];
                bi[j] = alpha_is_one ? s : alpha * s;
            }
        }
    }
}
