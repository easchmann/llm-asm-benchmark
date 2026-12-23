/* gesummv:  y = alpha * (A x) + beta * (B x)
 *
 * A and B are n x n matrices in row-major order: A(i,j) = A[i*n + j].
 * tmp, x, y have n elements.  tmp is scratch; y is output only.
 * No two arrays overlap.
 */

void gesummv(long n, double alpha, double beta,
             const double *A, const double *B,
             double *tmp, const double *x, double *y)
{
    if (n <= 0) {
        return;
    }

    /* unsigned indexing to keep all arithmetic well defined for large n */
    const unsigned long N = (unsigned long)n;

    double *restrict tmp_r = tmp;
    double *restrict y_r   = y;
    const double *restrict x_r = x;

    unsigned long i;

    for (i = 0; i < N; ++i) {
        const double *restrict a_row = A + i * N;
        const double *restrict b_row = B + i * N;

        double s_a = 0.0;
        double s_b = 0.0;
        unsigned long j;

        /* Unrolled by 4 to cut loop overhead while keeping the
         * accumulation order exactly j = 0, 1, 2, ...                */
        for (j = 0; j + 3 < N; j += 4) {
            const double x0 = x_r[j];
            const double x1 = x_r[j + 1];
            const double x2 = x_r[j + 2];
            const double x3 = x_r[j + 3];

            s_a += a_row[j]     * x0;
            s_a += a_row[j + 1] * x1;
            s_a += a_row[j + 2] * x2;
            s_a += a_row[j + 3] * x3;

            s_b += b_row[j]     * x0;
            s_b += b_row[j + 1] * x1;
            s_b += b_row[j + 2] * x2;
            s_b += b_row[j + 3] * x3;
        }

        /* remainder (N not a multiple of 4) and N < 4 case */
        for (; j < N; ++j) {
            const double xv = x_r[j];
            s_a += a_row[j] * xv;
            s_b += b_row[j] * xv;
        }

        tmp_r[i] = s_a;
        y_r[i]   = alpha * s_a + beta * s_b;
    }
}
