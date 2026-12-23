/*
 * trmm:  in-place triangular matrix/matrix product on B.
 *
 *   A : m x m, row-major.  Only its strictly lower part is used:
 *       A[k][i] with k > i is the element at index k*m + i.
 *       The diagonal is taken to be 1 and is never read; the rest of A is
 *       ignored.
 *   B : m x n, row-major, overwritten with
 *
 *       B[i][j] = alpha * ( B[i][j] + sum_{k=i+1}^{m-1} A[k][i] * B[k][j] )
 *
 * The rows of B are processed from top to bottom.  Row i only reads rows
 * k > i, which have not been touched yet, so they still hold their input
 * values; therefore the update can be done in place.
 *
 * The work is split into column panels of B so that the panel being updated
 * has a small cache footprint while its rows are reused for every i.
 */

void trmm(long m, long n, double alpha, const double *A, double *B)
{
    double * restrict Bx = B;
    const double * restrict Ax = A;
    const long PANEL = 64;          /* columns handled per outer pass */
    long j0;

    if (m <= 0 || n <= 0) {
        return;
    }

    for (j0 = 0; j0 < n; j0 += PANEL) {
        long width = n - j0;
        long i;
        long j;

        if (width > PANEL) {
            width = PANEL;
        }

        for (i = 0; i < m; ++i) {
            double * restrict bi = Bx + i * n + j0;
            long k;

            /* bi[j] <- bi[j] + sum_{k=i+1}^{m-1} A[k][i] * bk[j],
               k increasing, bk still holds its input values */
            for (k = i + 1; k < m; ++k) {
                const double a = Ax[k * m + i];
                const double * restrict bk = Bx + k * n + j0;

                for (j = 0; j < width; ++j) {
                    bi[j] += a * bk[j];
                }
            }

            /* scale the finished part of the row by alpha */
            if (alpha != 1.0) {
                for (j = 0; j < width; ++j) {
                    bi[j] *= alpha;
                }
            }
        }
    }
}
